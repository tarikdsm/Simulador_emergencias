# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Isolate the first physics and presentation calls after a scene change.
## Compare main-thread CPU with --test and --test --silent. The dummy audio
## driver and headless display cannot measure actual playback or GPU latency.
## --large-seeks visits identical timestamps either in order or alternating
## between points several kilometres apart. Compare the camera update cost.
## --no-review-cache disables reuse in this test only, keeping the same route.
## --events checks the first meteor and hail sounds and the gust response.

const Main = preload("res://main.gd")
const Sortie = preload("res://play/sortie.gd")
const Samples = preload("res://bench/samples.gd")
const Pad = preload("res://tests/gameplay_routes.gd").Pad
const HZ := 120
const DT := 1. / HZ
const ROUTES := {&"apron": 7, &"grass": 9, &"external": 8, &"cockpit": 8,
		&"fire": 9, &"impact": 12, &"lake": 38}
const EVENT_ROUTES := {&"meteor": 8, &"hail": 21, &"microburst": 32}

class TimerProbe extends "res://bench/benchmark.gd":
	var step_us := 0
	func record_physics_step(duration_us: int, _events: Array = []) -> void:
		step_us = duration_us

class WingProbe extends "res://audio/wing_sound.gd":
	var frame_us := 0

	func sync(f: Flight, stone: Meteor, camera: Camera3D, inside: bool, dt: float,
			live: bool, rate: float, lag := 0.) -> void:
		var t := Time.get_ticks_usec()
		super(f, stone, camera, inside, dt, live, rate, lag)
		frame_us = Time.get_ticks_usec() - t

	func weather(f: Flight, h: Hazards, inside: bool, dt: float, live: bool, rate: float) -> void:
		var t := Time.get_ticks_usec()
		super(f, h, inside, dt, live, rate)
		frame_us += Time.get_ticks_usec() - t

class AudioProbe extends "res://audio/flight_sound.gd":
	var frame_us := 0
	var hit_us := 0
	var starts := 0
	var cues := {}

	func update(f: Flight, dt: float, cockpit: bool, storm: bool, flying: bool, menu: bool,
			wet := 0., gust := 0.) -> void:
		var t := Time.get_ticks_usec()
		super(f, dt, cockpit, storm, flying, menu, wet, gust)
		frame_us = Time.get_ticks_usec() - t

	func _cue(player: AudioStreamPlayer, gain: float, pitch: float) -> void:
		super(player, gain, pitch)
		if volume > 0.:
			starts += 1
			var name := player.stream.resource_path.get_file()
			cues[name] = int(cues.get(name, 0)) + 1

	func cue_count(player: AudioStreamPlayer) -> int:
		return int(cues.get(player.stream.resource_path.get_file(), 0))

	func contact(event: Dictionary,rate := 1.) -> void:
		var t := Time.get_ticks_usec()
		super(event,rate)
		hit_us += Time.get_ticks_usec() - t

class ForestProbe extends "res://world/forest.gd":
	var frame_us := 0
	var disable_reuse := false

	func update_view(eye: Vector3, quality: int = 1) -> void:
		var review_mode := reviewing
		if disable_reuse: reviewing = false
		var t := Time.get_ticks_usec()
		super(eye, quality)
		frame_us = Time.get_ticks_usec() - t
		reviewing = review_mode

	func visible_signature() -> int:
		var bits := 0
		for key in _live:
			bits ^= hash([key, _live[key].visible, _live[key].get_child_count()])
		return hash([bits, _live.size()])


var game: Main
var timer: TimerProbe
var sound: AudioProbe
var wing := WingProbe.new()
var forest: ForestProbe
var pilot := Pad.new()
var failures := 0
var silent := false


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--test" not in OS.get_cmdline_user_args():
		printerr("Use --headless --script res://tests/perf_transitions.gd -- --test")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		failures += 1


func _run() -> void:
	silent = "--silent" in OS.get_cmdline_user_args()
	game = Main.new()
	timer = TimerProbe.new()
	sound = AudioProbe.new()
	sound.wing = wing
	forest = ForestProbe.new()
	game.sound.free()
	game.sound = sound
	game.forest.free()
	game.forest = forest
	game.pilot = pilot
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game._bench = timer
	pilot.pad = -1
	sound.volume = 0. if silent else .72
	await process_frame
	for i in 6:
		game._process(2. * DT)
		await process_frame
	var report := {"silent": silent, "quality": game.cfg.quality, "routes": {}}
	if "--large-seeks" in OS.get_cmdline_user_args():
		forest.disable_reuse = "--no-review-cache" in OS.get_cmdline_user_args()
		report.reuse = not forest.disable_reuse
		report.seeks = await _large_seeks()
	else:
		var routes := EVENT_ROUTES if "--events" in OS.get_cmdline_user_args() else ROUTES
		if "--events" in OS.get_cmdline_user_args(): _check_streams()
		for route in routes:
			report.routes[route] = await _run_route(route, routes[route] * HZ)
	timer.free()
	game._bench = null
	game.queue_free()
	await create_timer(.2).timeout
	report.failures = failures
	print("AUDIT_TRANSITIONS ", JSON.stringify(report))
	quit(mini(1, failures))


func _check_streams() -> void:
	# The default WAV importer can apply lossy compression and disable loops.
	var loops := [wing.buffet, wing.edge, wing.hail, sound.skid, sound.engine, sound.piston.idle, sound.piston.prop]
	for player: AudioStreamPlayer in loops + [wing.flyby, wing.shear, wing.jolt, wing.glass, wing.shell, sound.snap, sound.crumple]:
		var wav := player.stream as AudioStreamWAV
		var path := player.stream.resource_path
		_check(wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS, "PCM " + path)
		if wav == null: continue
		_check(wav.mix_rate == 48000 and not wav.stereo and wav.get_length() > .4, "source " + path)
		if player in loops:
			_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0
					and wav.loop_end >= roundi(wav.mix_rate * wav.get_length()) - 1, "loop " + path)
		else:
			_check(wav.loop_mode == AudioStreamWAV.LOOP_DISABLED, "one-shot " + path)


func _start(route: StringName) -> void:
	pilot.analog = Vector2.ZERO
	pilot.trigger = 0
	pilot.braking = false
	game.sortie.sky = 0
	sound.starts = 0
	sound.cues = {}
	match route:
		&"apron":
			game.sortie.origin = 6
			game.sortie.sky = 5
			game.depart(0)
		&"grass":
			game.sortie.origin = 5
			game.depart(0)
		&"lake": game.depart(Sortie.LAKE)
		&"fire": game.depart(6)
		&"meteor", &"hail", &"microburst":
			var missions := {&"meteor": Sortie.METEOR, &"hail": Sortie.HAIL, &"microburst": Sortie.MICROBURST}
			game.depart(missions[route])
			game.camera.reset(true)
			game.camera.follow(game.sortie.f, game.plane, game.region, 0.)
		_: game.benchmark_phase(route)


func _command(route: StringName, i: int) -> void:
	var f := game.sortie.f
	match route:
		&"apron":
			pilot.command.starter = i < 2 * HZ
			pilot.command.throttle = .15 if i >= HZ else 0.
		&"grass":
			pilot.command.throttle = 1. if i < 6 * HZ else 0.
			pilot.command.brake = 1. if i >= 6 * HZ else 0.
		&"lake":
			if i % 12 == 0:
				pilot.analog = Vector2.ZERO
				pilot.trigger = 0
				if f.agl_m < 7.:
					pilot.trigger = -1 if pilot.command.throttle > .021 else 0
					pilot.analog.y = roundf(.58 * 127.) / 127.
				if f.touchdowns:
					pilot.analog.y = 0.
					pilot.braking = true
			pilot.sample(DT)


func _run_route(route: StringName, steps: int) -> Dictionary:
	var f := game.sortie.f
	var first := Time.get_ticks_usec()
	_start(route)
	var start_us := Time.get_ticks_usec() - first
	var physics := PackedFloat64Array()
	var physics_all := PackedFloat64Array()
	var visible := PackedFloat64Array()
	var trees := PackedFloat64Array()
	var audio := PackedFloat64Array()
	var wing_audio := PackedFloat64Array()
	var mix_audio := PackedFloat64Array()
	var cues := PackedFloat64Array()
	var combined := PackedFloat64Array()
	var water := PackedFloat64Array()
	var event_tick := -1
	var frame_us := 0
	var peak := 0
	var peak_index := -1
	for i in steps:
		_command(route, i)
		sound.hit_us = 0
		var t := Time.get_ticks_usec()
		game._physics_process(DT)
		var tick := Time.get_ticks_usec() - t
		frame_us += tick
		physics.append(timer.step_us)
		physics_all.append(tick)
		if f.in_water: water.append(timer.step_us)
		if event_tick < 0 and (f.crashed or f.in_water or f.fire > .01 or game.sortie.meteor.collision_s >= 0.
				or game.region.hazards.hail_hits > 0 or game.region.hazards.microburst_wind.y < -.1):
			event_tick = i
		if sound.hit_us > 0: cues.append(sound.hit_us)
		if i % 2 == 0: continue
		wing.frame_us = 0
		t = Time.get_ticks_usec()
		game._process(2. * DT)
		var frame := Time.get_ticks_usec() - t
		visible.append(frame)
		trees.append(forest.frame_us)
		audio.append(sound.frame_us)
		wing_audio.append(wing.frame_us)
		mix_audio.append(sound.frame_us + wing.frame_us)
		frame_us += frame
		if frame_us > peak:
			peak = frame_us
			peak_index = combined.size()
		combined.append(frame_us)
		frame_us = 0
		# Queue frees, command state and the dummy audio backend progress
		# between presentation calls as in a running SceneTree.
		await process_frame
	_check(physics.size() == steps and f.position.is_finite(), "route incomplete " + route)
	match route:
		&"apron": _check(f.engine_running and not f.crashed, "engine start")
		&"grass": _check(f.surface == &"grass" and f.on_ground, "grass roll")
		&"cockpit": _check(game.camera.cockpit and game.region.weather == 2, "storm cockpit")
		&"fire": _check(f.fire > .01, "fire")
		&"impact": _check(f.crashed and f.fragments.size() > 0, "impact")
		&"lake": _check(f.in_water and f.touchdowns == 1 and f.worst_fpm <= Sortie.LAKE_FPM, "lake")
		&"meteor":
			_check(game.sortie.meteor.collision_s >= 0. and f.perforation.w > 0., "meteor impact")
			if not silent:
				for clip: AudioStreamPlayer in [wing.flyby, wing.shear, wing.jolt]:
					_check(sound.cue_count(clip) == 1, "meteor sound " + clip.stream.resource_path)
		&"hail":
			_check(game.region.hazards.hail_hits > 0, "hail impact")
			if not silent:
				for clip: AudioStreamPlayer in [wing.glass, wing.shell]:
					_check(sound.cue_count(clip) > 0, "hail sound " + clip.stream.resource_path)
		&"microburst": _check(event_tick >= 0, "downdraft")
	if not silent and route == &"lake": _check(sound.cues.get("splash.ogg") == 1, "water sound")
	if not silent and route == &"apron": _check(sound.cues.get("starter.ogg") == 1, "starter sound")
	if silent: _check(sound.starts == 0, "silent route played a cue")
	var output := {
		"depart_us": start_us, "step_us": Samples.stats(physics), "full_step_us": Samples.stats(physics_all),
		"presentation_us": Samples.stats(visible), "forest_us": Samples.stats(trees),
		"sound_us": Samples.stats(audio), "hit_us": Samples.stats(cues), "cue_counts": sound.cues,
		"wing_us": Samples.stats(wing_audio), "mix_us": Samples.stats(mix_audio),
		"pair_us": Samples.stats(combined), "wet_us": Samples.stats(water),
		"first_pair_us": combined[0], "first_forest_us": trees[0], "first_sound_us": audio[0],
		"peak_frame": peak_index, "peak_forest_us": trees[peak_index], "peak_sound_us": audio[peak_index],
		"event_tick": event_tick + 1,
		"signature": hash([f.position, f.velocity, f.omega, f.basis, f.damage, f.fragments, f.touchdowns])
	}
	if event_tick >= 0:
		output.event_window_us = Samples.stats(physics_all.slice(maxi(0, event_tick - 12), event_tick + 60))
		output.event_pair_us = combined[event_tick >> 1]
		output.event_sound_us = audio[event_tick >> 1]
		output.event_mix_us = mix_audio[event_tick >> 1]
	if route in [&"impact", &"lake"]: output.review = await _review(event_tick)
	return output


func _review(event_tick: int) -> Dictionary:
	var f := game.sortie.f
	var original := var_to_bytes([f.position, f.velocity, f.fragments, f.ditch_entry, f.ditch_time])
	game.pause_game()
	game.review.open(game)
	var search := PackedFloat64Array()
	var present := PackedFloat64Array()
	var stride := game.recorder.SNAPSHOT_STRIDE
	var start := maxi(0, event_tick - 4 * stride)
	for tick in range(start - start % stride + stride - 1, game.recorder.end, stride):
		var t := Time.get_ticks_usec()
		game.review._jump(game, tick)
		search.append(Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
		game._process(2. * DT)
		present.append(Time.get_ticks_usec() - t)
		_check(game.recorder.tick == tick, "review position")
		await process_frame
	game.review._action(game, 7)
	_check(original == var_to_bytes([f.position, f.velocity, f.fragments, f.ditch_entry, f.ditch_time]),
			"review changed flight")
	game.resume()
	return {"jump_us": Samples.stats(search), "show_us": Samples.stats(present)}


func _large_seeks() -> Dictionary:
	# Sea-level origin for the region is local. Fly above the wooded ridge
	# toward the southern valley, keeping every target in the same recording.
	_start(&"external")
	var f := game.sortie.f
	f.reset(Vector3(1728., 420., -1200.), 93., 180.)
	pilot.reset(f)
	game.recorder.begin(game.sortie, pilot.command)
	for i in 120 * HZ: game._physics_process(DT)
	_check(not f.crashed and game.recorder.end == 120 * HZ, "short long-distance record")
	var early := PackedInt32Array()
	var late := PackedInt32Array()
	var distant := PackedInt32Array()
	var stride := game.recorder.SNAPSHOT_STRIDE
	for i in 20:
		var local_tick := (i + 1) * stride - 1
		early.append(4 * HZ + local_tick)
		late.append(68 * HZ + local_tick)
		distant.append(early[-1])
		distant.append(late[-1])
	game.pause_game()
	game.review.open(game)
	var ordered := await _seek_series(early + late)
	var alternating := await _seek_series(distant)
	_check(ordered.hashes == alternating.hashes, "timeline order changed flight state")
	ordered.erase("hashes")
	alternating.erase("hashes")
	game.review._action(game, 7)
	game.resume()
	var after := PackedFloat64Array()
	for i in 42:
		game._process(2. * DT)
		after.append(forest.frame_us)
		await process_frame
	_check(forest._recent.is_empty() and not forest.reviewing, "review cache was not drained")
	return {"ordered": ordered, "alternating": alternating, "exit_us": Samples.stats(after)}


func _seek_series(times: PackedInt32Array) -> Dictionary:
	game.review._jump(game, times[0])
	game._process(2. * DT)
	await process_frame
	var search := PackedFloat64Array()
	var trees := PackedFloat64Array()
	var show := PackedFloat64Array()
	var total := PackedFloat64Array()
	var loop := PackedFloat64Array()
	var distance := PackedFloat64Array()
	var hashes := {}
	var visibility := PackedInt64Array()
	var peak_kib := 0.
	var peak_hidden := 0
	var previous := game.camera.position
	for tick in times:
		var start := Time.get_ticks_usec()
		game.review._jump(game, tick)
		var jumped := Time.get_ticks_usec()
		game._process(2. * DT)
		var finish := Time.get_ticks_usec()
		await process_frame
		loop.append(Time.get_ticks_usec() - start)
		search.append(jumped - start)
		trees.append(forest.frame_us)
		show.append(finish - jumped)
		total.append(finish - start)
		distance.append(previous.distance_to(game.camera.position))
		previous = game.camera.position
		visibility.append(forest.visible_signature())
		peak_hidden = maxi(peak_hidden, forest._recent.size())
		_check(forest._recent.size() <= forest.REVIEW_LAYERS[game.cfg.quality], "hidden layer cap")
		for key in forest._recent:
			_check(not forest._live.has(key) and not forest._recent[key].visible, "duplicate layer")
		peak_kib = maxf(peak_kib, OS.get_static_memory_usage() / 1024.)
		var f := game.sortie.f
		hashes[tick] = hash([f.position, f.velocity, f.basis, f.omega, f.fragments])
	return {"jump_us": Samples.stats(search), "forest_us": Samples.stats(trees),
		"present_us": Samples.stats(show), "direct_us": Samples.stats(total),
		"loop_us": Samples.stats(loop), "distance_m": Samples.stats(distance), "hashes": hashes,
		"visible_signature": hash(visibility), "peak_mib": peak_kib / 1024.,
		"hidden_layers": peak_hidden}
