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
	sound.update(f,1.,false,true,true,false)
	var outside := sound.engine.volume_db
	check(sound.fire.playing and sound.rain.playing and not sound.roll.playing,"storm fire")
	await create_timer(.05).timeout
	sound.update(f,1.,true,true,true,false)
	check(sound.engine.volume_db<outside,"cockpit")
	sound.hit(.37,true,&"grass")
	check(sound.tire.playing and not sound.impact.playing,"soft contact")
	sound.hit(.55,true,&"water")
	check(sound.splash.playing and not sound.impact.playing,"splash")
	sound.hit(.87,false,&"tree")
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
	sound.hit(.72,false,&"pole")
	sound.update(f,.5,false,true,true,false)
	for player in sound.get_children(): check(not player.playing,"silence")
	# Allow the dummy audio thread to release queued playbacks before shutdown.
	sound.queue_free()
	await create_timer(.18).timeout
	print("SOUND checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))
