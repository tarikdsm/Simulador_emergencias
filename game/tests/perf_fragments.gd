# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Hypothesis: moving debris is the costly part of the impact. Once the pieces
## sleep, per-tick work and retained memory should settle. Target p95 < 1 ms
## for Sortie.step + Recorder.record at 120 Hz in the flight and impact routes.
## --paired freezes already released pieces in a second run of each crash.
## Aircraft trajectories, damage and events must agree on every paired tick.
## --endurance tracks a full recording ring with four nonfatal separations.

const Main = preload("res://main.gd")
const Samples = preload("res://bench/samples.gd")
const Recorder = preload("res://play/recorder.gd")
const Fragment = preload("res://sim/fragment.gd")
const HZ := Recorder.HZ
const DT := Recorder.DT
const BUDGET_US := 1000

var game: Main
var failures := 0
var aircraft_trace := PackedInt64Array()
var active_ticks := PackedByteArray()


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--test" not in OS.get_cmdline_user_args():
		printerr("Use --headless --script res://tests/perf_fragments.gd -- --test")
		quit(2)
		return
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		if failures <= 5: printerr("FAIL ", label)


func _run() -> void:
	game = Main.new()
	root.add_child(game)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	var paired := "--paired" in OS.get_cmdline_user_args()
	var result := {}
	for route in [&"external", &"impact", &"forest", &"river"]:
		var steps := HZ * (12 if route == &"external" else 20)
		aircraft_trace.resize(steps)
		active_ticks.resize(steps)
		result[route] = _route(route, steps, false)
		if paired and route != &"external":
			result[str(route) + "_frozen"] = _route(route, steps, true)
	if "--endurance" in OS.get_cmdline_user_args():
		result.memory = {"intact": _endurance(false), "detached": _endurance(true)}
	result.failures = failures
	print("AUDIT_FRAGMENTS ", JSON.stringify(result))
	quit(mini(failures, 1))


func _start(route: StringName) -> void:
	game.benchmark_phase(route if route in [&"impact", &"external"] else &"external")
	if route not in [&"forest", &"river"]: return
	# The stress routes start with all eight detachable components released
	# together. The unmodified pole route measures the actual separation work.
	var f := game.sortie.f
	var start := Vector3(1728, 0, -480) if route == &"forest" else Vector3(-1280, 0, 1024)
	start.y = game.region.ground(start.x, start.z) + 7.
	f.reset(start, 74., 0., 1500.)
	for part in Fragment.PIVOTS:
		f.impact_external(part, f.position + f.basis * Fragment.PIVOTS[part], 1., &"stress")
	game.pilot.reset(f)
	game.recorder.begin(game.sortie, game.pilot.command)


func _route(route: StringName, steps: int, frozen: bool) -> Dictionary:
	_start(route)
	var f := game.sortie.f
	var rec := game.recorder
	var costs := PackedFloat64Array()
	var records := PackedFloat64Array()
	var references := PackedInt64Array()
	costs.resize(steps)
	records.resize(steps)
	references.resize(steps)
	var separated := PackedFloat64Array()
	var copies := PackedFloat64Array()
	var first_crash := 0 if f.crashed else -1
	var pole := false
	var resting := -1
	var checked := 0
	var after_12 := 0
	var copies_over := 0
	var base := OS.get_static_memory_usage()
	for i in steps:
		if frozen:
			for id in f.fragments: f.fragments[id].sleeping = true
		var before := f.fragments.size()
		var previous_end := rec.end
		var t := Time.get_ticks_usec()
		game.sortie.step(DT, game.pilot.command)
		var model_done := Time.get_ticks_usec()
		rec.record(game.pilot.command)
		var finish := Time.get_ticks_usec()
		costs[i] = finish - t
		records[i] = finish - model_done
		if rec.end > previous_end and rec.end % Recorder.SNAPSHOT_STRIDE == 0:
			copies.append(records[i])
			if costs[i] >= BUDGET_US: copies_over += 1
		if before != f.fragments.size(): separated.append(costs[i])
		if f.crashed and first_crash < 0: first_crash = i
		for event in f.events:
			if event.part == &"wing_l" and event.kind == &"pole": pole = true
		var active := 0
		for id in f.fragments:
			var piece: Dictionary = f.fragments[id]
			if not piece.sleeping: active += 1
		if not frozen: active_ticks[i] = int(active > 0)
		if active > 0:
			resting = -1
		elif not f.fragments.is_empty() and resting < 0:
			resting = i
		# Flight-control state and outcome are independent of fragment motion.
		var signature := hash([f.position, f.velocity, f.basis, f.omega, f.damage, f.detached,
				f.flex, f.events, f.crashed, game.sortie.final_state])
		if frozen:
			_check(signature == aircraft_trace[i], "airframe drift %s at %d" % [route, i])
		else:
			aircraft_trace[i] = signature
			if (i + 2) % Recorder.SNAPSHOT_STRIDE == 0:
				references[i] = hash(f.fragments)
		if i + 1 == 12 * HZ: after_12 = OS.get_static_memory_usage()
		if i % HZ == 0:
			for id in f.fragments:
				var piece: Dictionary = f.fragments[id]
				var pose := Fragment.pose(piece)
				_check(pose.is_finite() and absf(pose.basis.determinant() - 1.) < .001,
						"invalid fragment transform %s" % id)
				checked += 1
	var after := OS.get_static_memory_usage()
	_check(f.position.is_finite(), "invalid aircraft state")
	if route == &"external":
		_check(not f.crashed and f.fragments.is_empty(), "unexpected separation")
	elif route == &"impact":
		_check(pole and first_crash >= 0 and not separated.is_empty(), "missing pole strike")
	else:
		_check(f.fragments.size() == Fragment.PIVOTS.size(), "expected full separation")
	if route != &"external" and not frozen:
		_check(resting >= 0, "debris still active after 20 seconds: %s" % route)
	var stats := Samples.stats(costs)
	var in_motion := PackedFloat64Array()
	var stopped := PackedFloat64Array()
	var over := 0
	var summary := {}
	for i in steps:
		# Match the same interval of the free run even when the pieces are frozen.
		if active_ticks[i] > 0: in_motion.append(costs[i])
		elif resting >= 0 and i >= resting: stopped.append(costs[i])
		if costs[i] >= BUDGET_US: over += 1
	for id in f.fragments:
		var piece: Dictionary = f.fragments[id]
		summary[id] = [piece.sleeping, piece.impacts, piece.last_kind, piece.wet]
	var impact := Samples.stats(costs.slice(maxi(0, first_crash - 12), first_crash + 60)) \
			if first_crash >= 0 else {}
	return {
		"step_us": stats, "over_1ms": over, "target_met": stats.p95 < BUDGET_US,
		"over_1ms_with_capture": copies_over,
		"impact_us": impact, "moving_us": Samples.stats(in_motion), "sleep_us": Samples.stats(stopped),
		"separation_us": Samples.stats(separated), "record_us": Samples.stats(records),
		"capture_us": Samples.stats(copies), "checkpoints": rec._checkpoints.size(),
		"crash_tick": first_crash + 1, "stopped_tick": resting + 1, "parts": summary,
		"growth_kib": (after - base) / 1024., "after_12s_kib": (after - after_12) / 1024.,
		"pose_checks": checked,
		"seek_us": {} if frozen else _seek(references, maxi(0, first_crash))
	}


func _seek(references: PackedInt64Array, start: int) -> Dictionary:
	var rec := game.recorder
	var f := game.sortie.f
	var live := var_to_bytes(f.fragments)
	var elapsed := PackedFloat64Array()
	rec.open()
	var stride := Recorder.SNAPSHOT_STRIDE
	for at in range(start - start % stride + stride - 1, rec.end + 1, stride):
		var t := Time.get_ticks_usec()
		rec.seek(at)
		elapsed.append(Time.get_ticks_usec() - t)
		_check(hash(f.fragments) == references[at - 1], "seek mismatch at %d" % at)
	rec.exit()
	_check(var_to_bytes(f.fragments) == live, "lost live debris state after seeking")
	return Samples.stats(elapsed)


func _endurance(detach: bool) -> Dictionary:
	# Gear and propeller losses keep the recording alive for the full two minutes.
	game.benchmark_phase(&"external")
	var f := game.sortie.f
	f.reset(Vector3(0., 3200., 3700.), 83., 0.)
	if detach:
		for id in [&"gear_l", &"gear_r", &"gear_n", &"prop"]:
			f.impact_external(id, f.position + f.basis * Fragment.PIVOTS[id], 1., &"stress")
	game.pilot.reset(f)
	var rec := Recorder.new()
	var steps := 180 * HZ
	var timings := PackedFloat64Array()
	var copies := PackedFloat64Array()
	timings.resize(steps)
	copies.resize(steps / Recorder.SNAPSHOT_STRIDE)
	var retained := {}
	var base := OS.get_static_memory_usage()
	rec.begin(game.sortie, game.pilot.command)
	var n := 0
	for i in steps:
		var start := Time.get_ticks_usec()
		game.sortie.step(DT, game.pilot.command)
		var record := Time.get_ticks_usec()
		rec.record(game.pilot.command)
		var end := Time.get_ticks_usec()
		timings[i] = end - start
		if (i + 1) % Recorder.SNAPSHOT_STRIDE == 0:
			copies[n] = end - record
			n += 1
		if (i + 1) % (60 * HZ) == 0:
			retained[(i + 1) / (60 * HZ) * 60] = (OS.get_static_memory_usage() - base) / 1048576.
	_check(not f.crashed and rec.end == steps and rec.start == 60 * HZ, "incomplete ring")
	_check(f.fragments.size() == (4 if detach else 0), "unexpected endurance debris count")
	_check(rec._checkpoints.size() == 481, "unexpected checkpoint count")
	return {
		"step_us": Samples.stats(timings), "capture_us": Samples.stats(copies),
		"retained_mib": retained, "parts": f.fragments.size(), "checkpoints": rec._checkpoints.size()
	}
