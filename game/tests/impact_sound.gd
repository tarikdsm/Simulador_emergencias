# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Compare point events, scrape energy and actual sound triggers on all replay
## rates, including frames with several 120 Hz steps and frames with none.

const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Recorder = preload("res://play/recorder.gd")
const DT := Recorder.DT

class Meter extends "res://audio/flight_sound.gd":
	var cues: Array[String] = []
	func _cue(player: AudioStreamPlayer,gain: float,pitch: float) -> void:
		if volume>0.: cues.append(player.stream.resource_path.get_file())
		super(player,gain,pitch)

var env := Sortie.Region.new()
var s := Sortie.new(env)
var box := Recorder.new()
var pilot := Pilot.new()
var mix := Meter.new()
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool,label: String) -> void:
	checks += 1
	if ok: return
	if failures<18: printerr("FAIL ",label)
	failures += 1


func _run() -> void:
	var buses := AudioServer.bus_count
	root.add_child(mix)
	await process_frame
	var f := s.f
	s.begin(0)
	f.reset(Vector3(0.,4.1,412.),91.,0.,57.,0)
	f.basis = f.basis*Basis(Vector3.BACK,deg_to_rad(109.))
	f.velocity.y = -18.
	f._read_state()
	pilot.reset(f)
	box.begin(s,pilot.command)
	var sequence: Array[Dictionary] = []
	var ground_audio := false
	var previous := 0.
	for i in 540:
		s.step(DT,pilot.command)
		box.record(pilot.command)
		for event in f.events:
			sequence.append(event)
			mix.contact(event)
		if i%4==3:
			mix.update(f,4.*DT,false,false,true,false)
			ground_audio = ground_audio or mix.skid.playing
		check(f._contacts.scrape_j>=previous,"trabalho de atrito")
		previous = f._contacts.scrape_j
	check(f.crashed and f.fragments.size()>0,"rompimento da estrutura")
	check(previous>1000. and ground_audio,"atrito audível no solo")
	check(mix.cues.count("crumple.wav")==1,"amassamento único")
	check(mix.cues.count("snap.wav")>=1 and mix.cues.count("snap.wav")<=f.fragments.size(),"som de ruptura")
	check(mix.cues.count("impact.ogg")<=2,"sem pancada repetida")
	var cues := mix.cues.duplicate()
	var event_bytes := var_to_bytes(sequence)
	print("CONTACTS count=",sequence.size()," pieces=",f.fragments.size()," work_j=",previous," clips=",cues)
	box.open()
	for rate in Recorder.RATES.size():
		mix.reset()
		mix.cues.clear()
		sequence.clear()
		box.seek(0)
		box.rate = rate
		box.playing = true
		var i := 0
		var grouped := false
		var first := true
		while box.playing and i<6000:
			var frame: float = 1./[27.,60.,144.,32.,49.][i%5]
			box.advance(frame)
			grouped = grouped or box.advanced_events.size()>1
			for event in box.advanced_events:
				sequence.append(event)
				mix.contact(event,Recorder.RATES[rate])
			mix.update(f,frame,false,false,true,false)
			if first: check(not mix.skid.playing,"sem sinal antes do toque")
			first = false
			i += 1
		check(grouped and i<6000,"eventos simultâneos")
		check(var_to_bytes(sequence)==event_bytes,"mesmos impactos a %s x" % Recorder.RATES[rate])
		check(f._contacts.scrape_j==previous,"mesmo trabalho no replay")
		check(mix.cues==cues,"mesmas fontes de som no replay")
		box.advance(.1)
		check(box.advanced_events.is_empty(),"sem repetição em pausa")
		box.seek(box.end-2)
		check(box.advanced_events.is_empty(),"busca silenciosa")
	box.exit()
	mix.reset()
	check(not mix.skid.playing and not mix.snap.playing and not mix.crumple.playing,"parar fontes")
	s.begin(0)
	pilot.reset(f)
	pilot.command.throttle = 1.
	for i in 260: s.step(DT,pilot.command)
	mix.update(f,.6,false,false,true,false)
	var engine := mix.piston
	check(f._contacts.scrape_j==0. and not mix.skid.playing,"rodas independentes da fuselagem")
	check(engine.exhaust.playing and engine.prop.playing and not engine.idle.playing,"em potência")
	check(engine.exhaust.pitch_scale==engine.prop.pitch_scale and is_equal_approx(engine.prop.pitch_scale*60.,f.rpm/30.),"duas pás por volta")
	mix.update(f,.5,true,false,true,false)
	check(engine.lowpass.cutoff_hz<2000.,"filtro de cabine")
	f.engine_running = false
	f.rpm = 1600.
	mix.update(f,.5,false,false,true,false)
	check(not engine.exhaust.playing and engine.prop.playing,"hélice movida pelo ar")
	f.detached.prop = true
	mix.update(f,.5,false,false,true,false)
	check(not engine.prop.playing and not engine.idle.playing,"sem som de hélice ausente")
	mix.queue_free()
	await process_frame
	await create_timer(.2).timeout
	check(AudioServer.bus_count==buses,"remoção dos canais %d/%d" % [AudioServer.bus_count,buses])
	print("IMPACT_SOUND checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))
