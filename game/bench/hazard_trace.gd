# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Measure sustained weather and first contact separately. Each route has
## an earlier control run with the same starting pose, controls and camera.

const Samples := preload("res://bench/samples.gd")
const Sortie := preload("res://play/sortie.gd")
const Hazards := preload("res://sim/hazards.gd")
const PHASES: Array[StringName] = [
	&"hail_control", &"hail", &"hail_cockpit_control", &"hail_cockpit",
	&"microburst_control", &"microburst", &"microburst_cockpit_control", &"microburst_cockpit",
]
const HZ := 120
var _control := false
var _hail := false
var _rendered := false
var _reference := 0
var _sortie: Sortie
var _cell: Hazards
var _peak := 0.
var _peak_tick := 0
var _down := 0.
var _down_tick := 0
var _frames := PackedInt32Array()
var _gpu := PackedFloat64Array()
var _counters: Callable
var _initial := {}
var _last := {}
var _pending: Array[Dictionary] = []
var _points := {}
var _report := {}


func begin(game, label: StringName, rendered: bool, counters: Callable) -> void:
	_control = String(label).ends_with("_control")
	_hail = String(label).begins_with("hail")
	_rendered = rendered
	_counters = counters
	_sortie = game.sortie
	_cell = _sortie.env.hazards
	game._test_phase = label
	game.depart(Sortie.HAIL if _hail else Sortie.MICROBURST)
	game.camera.reset(String(label).contains("cockpit"))
	game.camera.follow(_sortie.f, game.plane, _sortie.env, 0.)
	_reference = roundi(_sortie.scheduled * HZ) + 1
	if _control:
		_sortie.scheduled = 1e6
		game.recorder.begin(_sortie, game.pilot.command)
	_report = {"control": _control, "cockpit": game.camera.cockpit, "points": _points, "compilations": [],
		"hail_hits": 0, "glass_marks": 0, "wing_marks": 0, "reference_tick": _reference}


func _mark(key: String, tick: int, duration_us: int) -> void:
	var point := {"tick": tick, "step_ms": duration_us * .001}
	_points[key] = point
	if _rendered:
		point.start = Time.get_ticks_usec()
		if _pending.is_empty():
			RenderingServer.frame_post_draw.connect(_drawn, CONNECT_ONE_SHOT)
		_pending.append(point)


func _drawn() -> void:
	var stamp := Time.get_ticks_usec()
	for point in _pending:
		point.to_draw_ms = (stamp - point.start) * .001
		point.erase("start")
	_pending.clear()


func physics(tick: int, duration_us: int) -> void:
	# Hash the state before the scheduled launch. This also detects input
	# changes or a different starting weather in the matched control pass.
	if tick == _reference - 2:
		var f := _sortie.f
		_report.approach = hash([f.position, f.velocity, f.omega, f.basis, f.wind])
	var started := _cell.hail_started_s if _hail else _cell.microburst_started_s
	if started < 0.: return
	if not _points.has("onset"): _mark("onset", tick, duration_us)
	# A short run can reach the outer updraft without entering the core.
	var intensity := _cell.hail if _hail else _cell.microburst_wind.length()
	if not _hail and -_cell.microburst_wind.y > _down:
		_down = -_cell.microburst_wind.y
		_down_tick = tick
	if intensity > _peak:
		_peak = intensity
		_peak_tick = tick
	if _hail and _cell.hail_hits > _report.hail_hits:
		if _report.hail_hits == 0: _mark("first_hit", tick, duration_us)
		if _report.glass_marks == 0 and not _cell.hail_glass.is_empty():
			_mark("first_glass", tick, duration_us)
		_report.hail_hits = _cell.hail_hits
		_report.glass_marks = _cell.hail_glass.size()
		_report.wing_marks = _cell.hail_dents_l.size() + _cell.hail_dents_r.size()


func frame(samples: Samples) -> void:
	if not _rendered: return
	var tick := samples.physics.size()
	_frames.append(tick)
	_gpu.append(samples.gpu[-1] if not samples.gpu.is_empty() else 0.)
	if tick >= _reference - HZ / 4 and _initial.is_empty():
		_initial = _counters.call()
		_last = {"tick": tick, "counts": _initial}
	# One read each simulated second catches compilation of effects that
	# appear well after the cell starts, e.g. the first windshield mark.
	if not _initial.is_empty() and tick - _last.tick >= HZ:
		var current: Dictionary = _counters.call()
		if current != _last.counts:
			var changed := current.duplicate()
			for key in current: changed[key] -= _last.counts[key]
			_report.compilations.append({"from": _last.tick, "to": tick, "delta": changed})
		_last = {"tick": tick, "counts": current}


func close() -> void:
	if _rendered and not _initial.is_empty():
		var delta: Dictionary = _counters.call()
		for key in delta: delta[key] -= _initial[key]
		_report.active_compilations = delta


func window(samples: Samples, center: int) -> Dictionary:
	var a := maxi(1, center - HZ / 4)
	var b := mini(samples.physics.size() + 1, center + HZ / 4)
	if a >= b: return {}
	var result := {"tick": center, "physics_step_ms": Samples.stats(samples.physics.slice(a - 1, b - 1))}
	if _rendered:
		var start := _frames.bsearch(a)
		var end := _frames.bsearch(b)
		result.frame_ms = Samples.stats(samples.frames.slice(start, end))
		result.latest_gpu_ms = Samples.stats(_gpu.slice(start, end))
	return result


func summary(samples: Samples, control: RefCounted = null, baseline: Samples = null) -> Dictionary:
	var ok := samples.physics.size() >= _reference + HZ and _report.has("approach") and _pending.is_empty()
	_report.entry = window(samples, _reference)
	if _control:
		_report.valid = ok and _points.is_empty()
		return _report
	_report.peak_value = _peak
	_report.peak_unit = "hail" if _hail else "wind_m_s"
	_report.peak = window(samples, _peak_tick)
	if not _hail:
		_report.max_downdraft_m_s = _down
		if _down_tick > 0: _report.downdraft = window(samples, _down_tick)
	ok = ok and _points.has("onset") and absi(_points.onset.tick - _reference) <= 1
	ok = ok and _peak_tick > 0 and (not _hail or _report.hail_hits > 0)
	if control != null:
		_report.same_approach = _report.get("approach") == control._report.get("approach")
		_report.control_peak = control.window(baseline, _peak_tick)
		ok = ok and _report.same_approach
	_report.valid = ok
	return _report
