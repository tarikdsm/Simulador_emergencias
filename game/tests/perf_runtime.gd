extends SceneTree
## Profile the actual command, simulation, recording, seek and HUD paths without a GPU.
## --sparse-seek compares the previous rehearsal interval of one second.

const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Recorder = preload("res://play/recorder.gd")
const Samples = preload("res://bench/samples.gd")
const Settings = preload("res://play/settings.gd")
# Two extra seconds after the memory samples for byte-for-byte reference states.
const TICKS := 182 * Recorder.HZ
const OFFSETS := [0, 15, 29, 30, 59, 60, 89, 119]

class SparseRecorder extends "res://play/recorder.gd":
	func _save_frame() -> void:
		if end % HZ == 0: super()

	func seek(target: int) -> void:
		_advance = 0.
		var wanted := clampi(target, start, end)
		tick = wanted - wanted % HZ
		_frame.restore(_checkpoints[tick])
		current = _read(tick - 1)
		while tick < wanted: _step()

class HudProbe extends "res://ui/hud.gd":
	var draws := PackedFloat64Array()

	func _draw() -> void:
		var t := Time.get_ticks_usec()
		super()
		draws.append(Time.get_ticks_usec() - t)


var session := Sortie.new(Sortie.Region.new())
var pilot := Pilot.new()
var box: Recorder
var sparse := false
var result := {}
var failures := 0
var references := {}


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--test" not in OS.get_cmdline_user_args():
		printerr("Use --headless --script res://tests/perf_runtime.gd -- --test")
		quit(2)
		return
	sparse = "--sparse-seek" in OS.get_cmdline_user_args()
	box = SparseRecorder.new() if sparse else Recorder.new()
	_run.call_deferred()


func _run() -> void:
	session.origin = 1
	session.custom_height = 2100.
	session.begin(0)
	pilot.reset(session.f)
	_flight()
	if failures == 0:
		_seek()
		await _hud()
	result.failures = failures
	print("AUDIT_RUNTIME ", JSON.stringify(result))
	quit(mini(failures, 1))


func _flight() -> void:
	var input := PackedFloat64Array()
	var model := PackedFloat64Array()
	var record := PackedFloat64Array()
	var snapshots := PackedFloat64Array()
	input.resize(TICKS)
	model.resize(TICKS)
	var stride := Recorder.HZ if sparse else Recorder.SNAPSHOT_STRIDE
	snapshots.resize(TICKS / stride)
	record.resize(TICKS - snapshots.size())
	var n := 0
	var mem := OS.get_static_memory_usage()
	var before := Time.get_ticks_usec()
	box.begin(session, pilot.command)
	result.begin_us = Time.get_ticks_usec() - before
	for field in [&"ditch_entry", &"ditch_time", &"ditch_speed"]:
		if field not in box._frame._fields[4]: failures += 1
	result.command_bytes = box._samples.size() * 8
	var plateau := {}
	for i in TICKS:
		before = Time.get_ticks_usec()
		var cmd := pilot.sample(Recorder.DT)
		var read := Time.get_ticks_usec()
		session.step(Recorder.DT, cmd)
		var physics := Time.get_ticks_usec()
		box.record(cmd)
		var finish := Time.get_ticks_usec()
		input[i] = read - before
		model[i] = physics - read
		if (i + 1) % stride == 0:
			snapshots[n] = finish - physics
			n += 1
		else:
			record[i - n] = finish - physics
		if (i + 1) % (60 * Recorder.HZ) == 0:
			plateau[(i + 1) / Recorder.HZ] = (OS.get_static_memory_usage() - mem) / 1048576.0
		if i >= TICKS - 2 * Recorder.HZ and (i + 1) % Recorder.HZ in OFFSETS:
			references[i + 1] = var_to_bytes(box._frame.capture())
	result.merge({
		"stride": stride, "start": box.start, "end": box.end, "marks": box.marks.size(),
		"checkpoints": box._checkpoints.size(), "growth_mib": plateau,
		"input_us": Samples.stats(input), "model_us": Samples.stats(model),
		"record_us": Samples.stats(record), "snapshot_us": Samples.stats(snapshots)
	})
	if session.f.crashed or box.end != TICKS or box.end - box.start != Recorder.CAPACITY \
			or box.marks.size() != 121 or box._checkpoints.size() != Recorder.CAPACITY / stride + 1:
		failures += 1


func _seek() -> void:
	var live := var_to_bytes(box._frame.capture())
	box.open()
	var offsets := {}
	for delta in OFFSETS:
		var times := PackedFloat64Array()
		for i in 32:
			var target: int = box.end - (i + 1) * Recorder.HZ + delta
			var before := Time.get_ticks_usec()
			box.seek(target)
			times.append(Time.get_ticks_usec() - before)
			if box.tick != target: failures += 1
			if references.has(target) and var_to_bytes(box._frame.capture()) != references[target]:
				failures += 1
		offsets[delta] = Samples.stats(times)
	result.seek_us = offsets
	box.exit()
	if var_to_bytes(box._frame.capture()) != live: failures += 1


func _hud() -> void:
	var cfg := Settings.new()
	cfg.hud = true
	var hud := HudProbe.new()
	root.add_child(hud)
	hud.size = Vector2(1920, 1080)
	var ui := {}
	for panel in [&"", &"help", &"map", &"systems", &"faults"]:
		hud.refresh(session, pilot, cfg, false, panel, 0, "")
		await process_frame
		hud.draws.clear()
		var calls := PackedFloat64Array()
		for i in 150:
			var before := Time.get_ticks_usec()
			hud.refresh(session, pilot, cfg, false, panel, 0, "")
			calls.append(Time.get_ticks_usec() - before)
			await process_frame
		ui[panel if panel else &"steady"] = {
			"refresh_us": Samples.stats(calls), "draw_us": Samples.stats(hud.draws)
		}
	result.hud = ui
