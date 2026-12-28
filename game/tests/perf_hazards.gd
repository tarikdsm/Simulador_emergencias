# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Same starting aircraft as the GPU benchmark. Keep the real terrain and
## obstacles, but measure 55 simulated seconds without waiting for rendering.

const Main := preload("res://main.gd")
const Trace := preload("res://bench/hazard_trace.gd")
const Samples := preload("res://bench/samples.gd")
const Recorder := preload("res://play/recorder.gd")
const HZ := Recorder.HZ
const STEPS := HZ * 55
const PERIOD := Recorder.SNAPSHOT_STRIDE
var game: Main
var failures := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--test" not in OS.get_cmdline_user_args():
		printerr("Use --headless --script res://tests/perf_hazards.gd -- --test")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if ok: return
	if failures < 6: printerr("FAIL ", message)
	failures += 1


func _run() -> void:
	game = Main.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var report := {"ticks": STEPS, "routes": {}}
	var control: Trace
	var baseline: Samples
	var signatures := {}
	for label in Trace.PHASES:
		var trace := Trace.new()
		trace.begin(game, label, false, Callable())
		var samples := Samples.new()
		var stats := _measure(trace, samples)
		if trace._control:
			control = trace
			baseline = samples
		stats.weather = trace.summary(samples, control, baseline)
		_check(stats.weather.valid, "unexpected route " + label)
		var key := String(label).replace("_cockpit", "")
		var last := var_to_bytes(game.recorder._frame.capture())
		if signatures.has(key):
			_check(signatures[key] == last, "different flight after camera change " + label)
		else: signatures[key] = last
		report.routes[label] = stats
	report.failures = failures
	print("AUDIT_HAZARDS ", JSON.stringify(report))
	quit(1 if failures else 0)


func _measure(trace: Trace, samples: Samples) -> Dictionary:
	var session := game.sortie
	var weather := session.env.hazards
	var recorder := game.recorder
	var command := game.pilot.command
	var model := PackedFloat64Array()
	var snapshots := PackedFloat64Array()
	var hit_cost := PackedFloat64Array()
	var with_hits := 0
	var simultaneous := 0
	model.resize(STEPS)
	hit_cost.resize(STEPS)
	snapshots.resize(STEPS / PERIOD)
	samples.physics.resize(STEPS)
	var references := {}
	var first_hit := 0
	var first_glass := 0
	for tick in range(1, STEPS + 1):
		var previous := weather.hail_hits
		var start := Time.get_ticks_usec()
		session.step(Recorder.DT, command)
		var split := Time.get_ticks_usec()
		recorder.record(command)
		var end := Time.get_ticks_usec()
		model[tick - 1] = split - start
		samples.physics[tick - 1] = (end - start) * .001
		trace.physics(tick, end - start)
		if tick % PERIOD == 0: snapshots[tick / PERIOD - 1] = end - split
		var hits := weather.hail_hits - previous
		if hits > 0:
			hit_cost[with_hits] = end - start
			with_hits += 1
			simultaneous = maxi(simultaneous, hits)
			if first_hit == 0: first_hit = tick
			if first_glass == 0 and not weather.hail_glass.is_empty(): first_glass = tick
		if not trace._control and (tick == first_hit or tick == first_glass \
				or absi(tick - trace._reference) <= 1 or tick % (5 * HZ) == PERIOD - 1 or tick == STEPS):
			references[tick] = var_to_bytes(recorder._frame.capture())
	hit_cost.resize(with_hits)
	var stats := {
		"model_us": Samples.stats(model), "record_snapshot_us": Samples.stats(snapshots),
		"physics_with_recorder_ms": Samples.stats(samples.physics), "hit_tick_us": Samples.stats(hit_cost),
		"max_hits_per_tick": simultaneous,
		"snapshots": recorder._checkpoints.size(),
	}
	_check(recorder.end == STEPS, "short recording")
	if trace._control:
		_check(weather.hail_recent.is_empty() and weather.hail_dents_l.is_empty()
				and weather.hail_dents_r.is_empty() and weather.hail_glass.is_empty(), "marks survived reset")
	else:
		if trace._hail:
			_check(first_glass > 0 and first_hit > 0 and weather.hail_recent.size() == 6, "incomplete hail")
			_check(weather.hail_dents_l.size() <= 14 and weather.hail_dents_r.size() <= 14
					and weather.hail_glass.size() <= 5, "unbounded damage history")
		else: _check(trace._down > 0., "did not enter the downdraft")
		stats.seek_us = _check_recording(references, trace._reference)
	# Isolate retained checkpoints and marks by restarting the recorder
	# at exactly the same pose. Keep commands and reference buffers live.
	var memory := OS.get_static_memory_usage()
	recorder.begin(session, command)
	stats.retained_mib = (memory - OS.get_static_memory_usage()) / 1048576.
	return stats


func _check_recording(references: Dictionary, onset: int) -> Dictionary:
	var recorder := game.recorder
	var times := PackedFloat64Array()
	recorder.open()
	var ticks := references.keys()
	for pass_index in 4:
		ticks.reverse()
		for tick: int in ticks:
			var start := Time.get_ticks_usec()
			recorder.seek(tick)
			times.append(Time.get_ticks_usec() - start)
			_check(var_to_bytes(recorder._frame.capture()) == references[tick], "seek at tick %d" % tick)
	recorder.exit()
	_check(var_to_bytes(recorder._frame.capture()) == references[STEPS], "live state lost")
	recorder.open()
	recorder.seek(onset - 1)
	var command := recorder.take_over()
	for tick in range(onset, STEPS + 1):
		game.sortie.step(Recorder.DT, command)
		recorder.record(command)
		if references.has(tick):
			_check(var_to_bytes(recorder._frame.capture()) == references[tick], "takeover at tick %d" % tick)
	return Samples.stats(times)
