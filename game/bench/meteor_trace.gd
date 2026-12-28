# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Optional benchmark only. Use the actual mission in all three phases and
## postpone the rock in the control pass. Retain raw samples until reporting.

const Samples := preload("res://bench/samples.gd")
const Sortie := preload("res://play/sortie.gd")
const PHASES: Array[StringName] = [&"control", &"meteor", &"meteor_cockpit"]
const WINDOWS := ["before", "impact", "after"]
var _hz := Engine.physics_ticks_per_second
var _label: StringName
var _marker := 0
var _event_us := 0
var _event_count := 0
var _rendered := false
var _sortie: Sortie
var _frame_ms: Array[PackedFloat64Array] = []
var _gpu_ms: Array[PackedFloat64Array] = []
var _report := {}
var _initial := {}
var _pipeline_counts: Callable


func begin(game, label: StringName, rendered: bool, pipeline_counts: Callable) -> void:
	_label = label
	_rendered = rendered
	_pipeline_counts = pipeline_counts
	_sortie = game.sortie
	game._test_phase = label
	game.depart(Sortie.METEOR)
	game.camera.reset(label == &"meteor_cockpit")
	game.camera.follow(_sortie.f, game.plane, _sortie.env, 0.)
	_marker = roundi((_sortie.scheduled + Sortie.Meteor.LEAD) * _hz) + 1
	if label == &"control":
		_sortie.scheduled = 1e6
		game.recorder.begin(_sortie, game.pilot.command)
	for window in WINDOWS:
		_frame_ms.append(PackedFloat64Array())
		_gpu_ms.append(PackedFloat64Array())
	_report = {"reference_tick": _marker, "window_s": .5, "cockpit": game.camera.cockpit}


func hit(tick: int, step_us: int) -> void:
	_event_count += 1
	if _event_count > 1: return
	_event_us = Time.get_ticks_usec()
	_report.event_tick = tick
	_report.event_step_ms = step_us * .001
	_report.lead_s = _sortie.meteor.collision_s - _sortie.meteor.started_s
	_report.diameter_m = _sortie.meteor.diameter
	if _rendered:
		RenderingServer.frame_post_draw.connect(_post_draw, CONNECT_ONE_SHOT)


func _post_draw() -> void:
	# Completion of Godot's drawing signal, not a display presentation fence.
	_report.event_to_post_draw_ms = (Time.get_ticks_usec() - _event_us) * .001


func _counters() -> Dictionary:
	var counters := {"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT))}
	if _rendered:
		counters.merge(_pipeline_counts.call())
		counters.video_bytes = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	if OS.is_debug_build(): counters.static_bytes = OS.get_static_memory_usage()
	return counters


func frame(samples: Samples, now: int, elapsed_ms: float) -> void:
	var ticks := samples.physics.size()
	if _event_us and not _report.has("following_frame_ms"):
		if not _report.has("event_frame_ms"):
			_report.event_frame_ms = elapsed_ms
			_report.event_to_update_ms = (now - _event_us) * .001
		else:
			_report.following_frame_ms = elapsed_ms
	# Centre the three half-second windows on the predicted collision tick.
	# Do not use wall time to align the healthy and damaged runs.
	var relative := ticks - _marker
	if relative < -3 * _hz / 4: return
	if relative >= -_hz / 4 and _initial.is_empty():
		_initial = _counters()
	if relative >= _hz / 4 and not _report.has("impact_deltas"):
		var delta := _counters()
		for key in delta: delta[key] -= _initial[key]
		_report.impact_deltas = delta
	if relative >= 3 * _hz / 4: return
	var index := floori(float(relative) * 2. / _hz + 1.5)
	_frame_ms[index].append(elapsed_ms)
	if _rendered and not samples.gpu.is_empty():
		_gpu_ms[index].append(samples.gpu[-1])


func summary(samples: Samples) -> Dictionary:
	_report.count = _event_count
	_report.valid = _report.has("impact_deltas") and samples.physics.size() >= _marker + 3 * _hz / 4
	if _label == &"control":
		_report.valid = _report.valid and _event_count == 0
	else:
		_report.valid = _report.valid and _event_count == 1 and _report.diameter_m >= .49 \
			and absi(_report.event_tick - _marker) <= 1 and _report.has("following_frame_ms") \
			and (not _rendered or _report.has("event_to_post_draw_ms"))
	for i in WINDOWS.size():
		var first := _marker - 1 + roundi((i * .5 - .75) * _hz)
		_report[WINDOWS[i]] = {
			"physics_step_ms": Samples.stats(samples.physics.slice(first, first + (_hz >> 1))),
			"frame_ms": Samples.stats(_frame_ms[i]) if _rendered else {},
			"latest_gpu_ms": Samples.stats(_gpu_ms[i])
		}
	return _report
