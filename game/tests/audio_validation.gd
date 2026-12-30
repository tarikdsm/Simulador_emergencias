# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Verify which channels actually run, including a paused impact and cold start.
const Ambience = preload("res://audio/flight_sound.gd")
const Flight = preload("res://sim/flight.gd")
const Region = preload("res://tests/sim_env.gd")
var sound := Ambience.new()
var f := Flight.new(Region.new())
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, hint: String) -> void:
	checks += 1
	if ok: return
	printerr("FAIL ",hint)
	failures += 1


func run() -> void:
	root.add_child(sound)
	await process_frame
	var protected := false
	for n in AudioServer.get_bus_effect_count(0):
		var fx := AudioServer.get_bus_effect(0,n) as AudioEffectHardLimiter
		if fx and AudioServer.is_bus_effect_enabled(0,n) and fx.ceiling_db<=-1. and fx.pre_gain_db==0.:
			protected = true
	check(protected,"master limiter")
	for channel in sound.get_children():
		check(not channel.playing and channel.stream.get_length()>.41,"loaded")
	f.engine_running = false
	f.rpm = 0.
	sound.update(f,1.,false,false,true,false)
	check(not sound.wind.playing and not sound.engine.playing and not sound.roll.playing,"cold stand")
	for i in 20: f.step(1./120.,{"starter":true})
	sound.update(f,.1,true,false,true,false)
	await create_timer(.05).timeout
	check(sound.starter.playing and sound.engine.playing,"cranking")
	for i in 120: f.step(1./120.,{"starter":true})
	sound.update(f,1.,false,false,true,false)
	check(f.engine_running and not sound._starting,"starter released")
	f.gs_kt = 14.
	sound.update(f,1.,false,false,true,false)
	check(sound.roll.playing and not sound.rough.playing,"paved")
	await create_timer(.05).timeout
	var previous := sound.roll.pitch_scale
	f.gs_kt = 46.
	f.surface = &"grass"
	sound.update(f,1.,false,false,true,false)
	check(sound.roll.pitch_scale>previous and sound.rough.playing,"unsealed")
	await create_timer(.05).timeout
	f.reset(Vector3(0.,140.,0.),80.)
	f.fail(&"fire")
	sound.update(f,.1,false,true,true,false)
	check(not sound.fire.playing, "a leaking line is not a flame")
	for tick in 120: f.step(1./120.,{})
	sound.update(f,1.,false,true,true,false)
	var outside := sound.engine.volume_db
	check(sound.fire.playing and sound.rain.playing and not sound.roll.playing,"storm fire")
	await create_timer(.05).timeout
	sound.update(f,1.,true,true,true,false)
	check(sound.engine.volume_db<outside,"cockpit")
	sound.contact(f._event(&"touchdown",&"gear_l",f.position,.37,&"grass"))
	check(sound.tire.playing and not sound.impact.playing,"soft contact")
	sound.contact(f._event(&"touchdown",&"fuselage",f.position,.55,&"water"))
	check(sound.splash.playing and not sound.impact.playing,"splash")
	sound.contact(f._event(&"damage",&"wing_l",f.position,.87,&"tree"))
	check(sound.impact.playing,"collision")
	await create_timer(.05).timeout
	sound.update(f,.5,false,false,false,false)
	check(sound.impact.stream_paused and not sound.wind.playing,"pause")
	sound.update(f,.5,false,false,true,false)
	check(not sound.impact.stream_paused,"resume")
	await create_timer(.05).timeout
	sound.reset()
	for player in sound._oneshots: check(not player.playing,"cleared")
	sound.volume=0.
	sound.contact(f._event(&"damage",&"wing_r",f.position,.72,&"pole"))
	sound.update(f,.5,false,true,true,false)
	for player in sound.get_children(): check(not player.playing,"silence")
	# Allow the dummy audio thread to release queued playbacks before shutdown.
	sound.queue_free()
	await create_timer(.18).timeout
	print("SOUND checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))
