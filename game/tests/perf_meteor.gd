# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Measure the one-off strike separately from the average over the entire flight.
## Measure the same flight ticks in both series. Starting the recorder earlier
## aligns a 4 Hz checkpoint with the strike without moving the aircraft at launch.

const Sortie := preload("res://play/sortie.gd")
const Pilot := preload("res://play/pilot.gd")
const Recorder := preload("res://play/recorder.gd")
const Samples := preload("res://bench/samples.gd")
const DT := Recorder.DT
const HZ := Recorder.HZ
const STRIDE := Recorder.SNAPSHOT_STRIDE
const WARMUP := 4
const RUN := 2 * HZ
const PHASES := ["intact", "launch", "fall", "impact", "damaged"]
var session := Sortie.new(Sortie.Region.new())
var pilot := Pilot.new()
var box := Recorder.new()
var repetitions := 128
var failures := 0


class Series:
	var model := PackedFloat64Array()
	var record := PackedFloat64Array()
	var total := PackedFloat64Array()

	func push(start: int, split: int, end: int) -> void:
		model.append(split - start)
		record.append(end - split)
		total.append(end - start)

	func summarize() -> Dictionary:
		return {"model_us": Samples.stats(model), "record_us": Samples.stats(record),
			"total_us": Samples.stats(total)}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or "--test" not in args:
		printerr("Use --headless --script res://tests/perf_meteor.gd -- --test")
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--runs="):
			repetitions = clampi(arg.trim_prefix("--runs=").to_int(), 4, 1000)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if ok: return
	if failures < 6: printerr("FAIL ", what)
	failures += 1


func _run() -> void:
	session.begin(Sortie.METEOR)
	pilot.reset(session.f)
	box.begin(session, pilot.command)
	for i in WARMUP * HZ - STRIDE:
		session.step(DT, pilot.command)
		box.record(pilot.command)
	var before := box._frame.capture()
	for i in STRIDE: session.step(DT, pilot.command)
	var event_tick := 0
	for tick in RUN:
		session.step(DT, pilot.command)
		if session.meteor.collision_s >= 0.:
			event_tick = tick + 1
			break
	if event_tick == 0 or session.f.perforation.w <= 0.:
		printerr("Missing perforation in mission")
		quit(1)
		return
	var strike := var_to_bytes(box._frame.capture())
	var preroll := posmod(-event_tick, STRIDE)
	var timer := PackedFloat64Array()
	timer.resize(4096)
	for i in timer.size():
		var start := Time.get_ticks_usec()
		timer[i] = Time.get_ticks_usec() - start
	var result := {"runs": repetitions, "hz": HZ, "strike_tick": event_tick + WARMUP * HZ,
		"timer_us": Samples.stats(timer),
		"lead_s": session.meteor.collision_s - session.meteor.started_s,
		"record_preroll_ticks": preroll, "diameter_m": session.meteor.diameter}
	result.mission = _series(before, 0, event_tick, strike)
	result.aligned = _series(before, preroll, event_tick, strike)
	result.review = _review(event_tick + WARMUP * HZ)
	result.failures = failures
	print("AUDIT_METEOR ", JSON.stringify(result))
	quit(1 if failures else 0)


func _series(before: Array, preroll: int, impact: int, strike: PackedByteArray) -> Dictionary:
	var by_phase := {}
	for phase in PHASES: by_phase[phase] = Series.new()
	var snapshots := Series.new()
	var command := pilot.command
	# Start measuring at the same instant, with zero or more commands already recorded.
	box._frame.restore(before)
	for i in STRIDE - preroll: session.step(DT, command)
	var initial := box._frame.capture()
	var reference := PackedByteArray()
	for run in range(-2, repetitions):
		box._frame.restore(initial)
		box.begin(session, command)
		for i in preroll:
			session.step(DT, command)
			box.record(command)
		var hits := 0
		for tick in range(1, RUN + 1):
			var previous := session.meteor.phase
			var start := Time.get_ticks_usec()
			session.step(DT, command)
			var split := Time.get_ticks_usec()
			box.record(command)
			var stop := Time.get_ticks_usec()
			var phase := "intact"
			if previous == Sortie.Meteor.FALLING:
				phase = "fall"
			elif session.meteor.phase == Sortie.Meteor.FALLING:
				phase = "launch"
			elif session.f.perforation.w > 0.:
				phase = "damaged"
			for ev in session.f.events:
				if ev.kind == &"meteor" and ev.type == &"damage":
					hits += 1
					_check(tick == impact and session.f.perforation.w > 0., "late or missing strike")
					var snapshot := box._checkpoints.has(box.end)
					_check(box.end == impact + preroll and snapshot == (preroll > 0 or impact % STRIDE == 0),
							"incorrect checkpoint alignment at strike")
					var frame: Array = box._checkpoints[box.end] if snapshot else box._frame.capture()
					_check(var_to_bytes(frame) == strike, "different flight state at strike")
					phase = "impact"
			if run < 0: continue
			var series: Series = by_phase[phase]
			if box.end % STRIDE == 0 and phase != "impact":
				snapshots.push(start, split, stop)
			else:
				series.push(start, split, stop)
		_check(hits == 1, "expected one meteor event")
		var state := var_to_bytes(box._frame.capture())
		if run == -2: reference = state
		else: _check(reference == state, "unstable state after repeated simulation")
	var result := {"snapshots": snapshots.summarize()}
	for phase in PHASES:
		var series: Series = by_phase[phase]
		_check(not series.model.is_empty(), "no measured ticks for " + phase)
		result[phase] = series.summarize()
	return result


func _review(impact: int) -> Dictionary:
	session.begin(Sortie.METEOR)
	pilot.reset(session.f)
	box.begin(session, pilot.command)
	var targets := [impact - 60, impact - 1, impact, impact + 1, impact + 29,
		impact - impact % STRIDE + STRIDE - 1, impact + HZ, 12 * HZ]
	var states := {}
	var memory := OS.get_static_memory_usage()
	for tick in range(1, 12 * HZ + 1):
		session.step(DT, pilot.command)
		box.record(pilot.command)
		if tick in targets: states[tick] = var_to_bytes(box._frame.capture())
	var memory_bytes := OS.get_static_memory_usage() - memory
	for state in states.values(): memory_bytes -= state.size()
	var timings := PackedFloat64Array()
	var passes := mini(32, repetitions)
	timings.resize(passes * targets.size())
	box.open()
	var baseline := OS.get_static_memory_usage()
	for run in passes:
		for j in targets.size():
			var target: int = targets[(j * 5 + run) % targets.size()]
			var start := Time.get_ticks_usec()
			box.seek(target)
			timings[run * targets.size() + j] = Time.get_ticks_usec() - start
			_check(var_to_bytes(box._frame.capture()) == states[target], "seek at tick %d" % target)
		box.seek(impact)
		if run == 0: baseline = OS.get_static_memory_usage()
	var drift := OS.get_static_memory_usage() - baseline
	box.exit()
	_check(var_to_bytes(box._frame.capture()) == states[box.end], "live state lost on exit")
	box.open()
	box.seek(impact - 1)
	var command := box.take_over()
	for tick in range(impact, 12 * HZ + 1):
		session.step(DT, command)
		box.record(command)
		if states.has(tick):
			_check(var_to_bytes(box._frame.capture()) == states[tick], "takeover at tick %d" % tick)
	return {"seek_us": Samples.stats(timings), "seek_memory_delta_bytes": drift,
		"record_growth_bytes": memory_bytes, "checkpoints": box._checkpoints.size(),
		"command_bytes": box._samples.size() * 8}
