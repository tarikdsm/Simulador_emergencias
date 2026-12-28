extends Node
## Add only in benchmark mode, after creating the world. The parent optionally
## implements benchmark_phase(name) and benchmark_frame(name, progress).

const Samples := preload("res://bench/samples.gd")
const MeteorTrace := preload("res://bench/meteor_trace.gd")
const HazardTrace := preload("res://bench/hazard_trace.gd")
var phases: Array[StringName] = [&"external", &"cockpit", &"low", &"impact"]
var warmup_seconds := 10.0
var phase_seconds := 12.0
var output := "user://benchmark.json"
var context := {}

var _captures: Array[Samples] = []
var _events: Array[Dictionary] = []
var _pipelines: Array[Dictionary] = []
var _phase := -1
var _start_us := 0
var _last_us := 0
var _viewport: RID
var _rendered := false
var _phase_callback: Callable
var _frame_callback: Callable
var _meteor := false
var _traces: Array[MeteorTrace] = []
var _hazards := false
var _weather: Array[HazardTrace] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	var args := OS.get_cmdline_user_args()
	if "--bench-hazards" in args:
		_hazards = true
		phases.assign(HazardTrace.PHASES)
		phase_seconds = 32.
		context.scene = "hazards"
	for arg in args:
		if arg == "--bench-meteor":
			_meteor = true
			phases.assign(MeteorTrace.PHASES)
			context.scene = "meteor"
		elif arg.begins_with("--bench-warmup="):
			warmup_seconds = arg.trim_prefix("--bench-warmup=").to_float()
		elif arg.begins_with("--bench-seconds="):
			phase_seconds = arg.trim_prefix("--bench-seconds=").to_float()
		elif arg.begins_with("--bench-output="):
			output = arg.trim_prefix("--bench-output=")
	if (not is_finite(phase_seconds) or phase_seconds <= 0.0 or not is_finite(warmup_seconds)
			or warmup_seconds < 0.0 or output.get_extension().to_lower() != "json" or phases.is_empty()
			or (_meteor and _hazards) or (_meteor and phase_seconds < 7.) or (_hazards and phase_seconds < 8.)
			or ((_meteor or _hazards) and not get_parent().has_method("depart"))):
		printerr("Invalid benchmark duration, phases or JSON output path.")
		set_process(false)
		get_tree().quit(2)
		return
	if get_parent().has_method("benchmark_phase"):
		_phase_callback = Callable(get_parent(), "benchmark_phase")
	if get_parent().has_method("benchmark_frame"):
		_frame_callback = Callable(get_parent(), "benchmark_frame")
	_rendered = DisplayServer.get_name() != "headless" and not RenderingServer.get_video_adapter_name().is_empty()
	if _rendered:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		_viewport = get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_viewport, true)
	for phase in phases:
		_captures.append(Samples.new())
		_events.append({})


## The caller can time just the simulation, excluding graphics and control polling.
func record_physics_step(duration_us: int, events: Array = []) -> void:
	if _phase >= 0 and _phase < phases.size() and duration_us >= 0:
		var steps := _captures[_phase].physics
		steps.append(duration_us * 0.001)
		if _hazards: _weather[_phase].physics(steps.size(), duration_us)
		for event in events:
			if _meteor and event.type == &"damage" and event.kind == &"meteor":
				_traces[_phase].hit(steps.size(), duration_us)
			var by_type := _events[_phase]
			if not by_type.has(event.type):
				by_type[event.type] = {
					"count": 0, "first_s": float(steps.size()) / Engine.physics_ticks_per_second,
					"part": event.part, "kind": event.kind, "max_severity": 0.0,
				}
			var stats: Dictionary = by_type[event.type]
			stats.count += 1
			stats.max_severity = maxf(stats.max_severity, event.severity)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _start_us == 0:
		_begin(-1 if warmup_seconds > 0.0 else 0, now)
		return
	if _phase >= 0:
		var capture := _captures[_phase]
		if _rendered:
			capture.sample_viewport(_viewport, (now - _last_us) * 0.001, (now - _start_us) * 0.000001)
		if _meteor:
			_traces[_phase].frame(capture, now, (now - _last_us) * .001)
		if _hazards: _weather[_phase].frame(capture)
	_last_us = now
	var duration := warmup_seconds if _phase < 0 else phase_seconds
	var progress := (now - _start_us) / (duration * 1000000.0)
	if progress >= 1.0:
		if _hazards and _phase >= 0: _weather[_phase].close()
		if _phase + 1 == phases.size():
			set_process(false)
			_finish()
		else:
			_begin(_phase + 1, now)
	elif _frame_callback.is_valid():
		_frame_callback.call(phases[maxi(_phase, 0)], progress)


func _begin(index: int, now: int) -> void:
	_phase = index
	if _rendered and index >= 0:
		_pipelines.append(_pipeline_counts())
	_start_us = now
	_last_us = now
	var label := phases[maxi(index, 0)]
	if _meteor:
		var trace := MeteorTrace.new()
		trace.begin(get_parent(), label, _rendered, _pipeline_counts)
		if index >= 0: _traces.append(trace)
	elif _hazards:
		var cell := HazardTrace.new()
		cell.begin(get_parent(), label, _rendered, _pipeline_counts)
		if index >= 0: _weather.append(cell)
	elif _phase_callback.is_valid():
		_phase_callback.call(label)
	if _frame_callback.is_valid():
		_frame_callback.call(label, 0.0)


func _pipeline_counts() -> Dictionary:
	return {
		"canvas": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)),
		"mesh": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)),
		"surface": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)),
		"draw": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)),
		"specialization": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)),
	}


func _finish() -> void:
	if _rendered:
		_pipelines.append(_pipeline_counts())
	var total := Samples.new()
	var summaries := {}
	var valid := true
	for i in phases.size():
		total.combine(_captures[i])
		summaries[phases[i]] = _captures[i].summary(_rendered)
		summaries[phases[i]].events = _events[i]
		if _meteor:
			var result := _traces[i].summary(_captures[i])
			summaries[phases[i]].strike = result
			valid = valid and result.valid
		if _hazards:
			var control := i - i % 2
			var weather := _weather[i].summary(_captures[i], _weather[control], _captures[control])
			summaries[phases[i]].weather = weather
			valid = valid and weather.valid
		if _rendered:
			var counts := {}
			for key in _pipelines[i]:
				counts[key] = _pipelines[i + 1][key] - _pipelines[i][key]
			summaries[phases[i]].pipeline_compilations = counts
			summaries[phases[i]].slowest_over_33_ms = _captures[i].stalls
	var viewport := get_viewport()
	var report := {
		"version": 1,
		"game_version": ProjectSettings.get_setting("application/config/version", ""),
		"context": context,
		"godot": Engine.get_version_info().string,
		"build": "debug" if OS.is_debug_build() else "release",
		"cpu": OS.get_processor_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"rendered": _rendered,
		"display": DisplayServer.get_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"window_px": [get_window().size.x, get_window().size.y],
		"scale_3d": viewport.scaling_3d_scale,
		"msaa_3d": viewport.msaa_3d,
		"vsync_mode": DisplayServer.window_get_vsync_mode() if _rendered else null,
		"physics_hz": Engine.physics_ticks_per_second,
		"warmup_s": warmup_seconds,
		"phase_s": phase_seconds,
		"uptime_s": Time.get_ticks_usec() * 0.000001,
		"scripted": _phase_callback.is_valid() or _frame_callback.is_valid(),
		"phases": summaries,
		"total": total.summary(_rendered),
	}
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		printerr("Cannot open benchmark output ", output, " error=", FileAccess.get_open_error())
		get_tree().quit(2)
		return
	var written := file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	if not written:
		printerr("Cannot write benchmark output ", output)
		get_tree().quit(2)
		return
	if _rendered:
		print("BENCHMARK gpu=%s fps=%.2f p95_ms=%.3f p99_ms=%.3f" %
			[report.gpu, report.total.fps, report.total.frame_ms.p95, report.total.frame_ms.p99])
	else:
		print("BENCHMARK headless (simulation only)")
	if summaries.has(&"impact") and not summaries[&"impact"].events.has(&"damage"):
		push_warning("Impact phase finished without damage. Check its duration and trajectory.")
	print("BENCHMARK JSON ", ProjectSettings.globalize_path(output))
	if not valid: printerr("Incomplete event benchmark. Check strike.valid or weather.valid for each phase.")
	get_tree().quit(0 if valid else 1)
