extends RefCounted
## In-memory samples for one phase. No console or disk I/O in the frame loop.

const MAX_STALLS := 8

var frames := PackedFloat64Array()
var physics := PackedFloat64Array()
var cpu := PackedFloat64Array()
var gpu := PackedFloat64Array()
var calls := PackedFloat64Array()
var primitives := PackedFloat64Array()
var peak_video_bytes := 0
var stalls: Array[Dictionary] = []


func sample_viewport(viewport: RID, frame_ms: float, elapsed_s: float) -> void:
	frames.append(frame_ms)
	var cpu_time := RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	var gpu_time := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	if cpu_time > 0.0:
		cpu_time += RenderingServer.get_frame_setup_time_cpu()
		cpu.append(cpu_time)
	if gpu_time > 0.0:
		gpu.append(gpu_time)
	calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	peak_video_bytes = maxi(peak_video_bytes, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
	if frame_ms > 1000.0 / 30.0:
		record_stall(frame_ms, elapsed_s, cpu_time, gpu_time)


## Renderer measurements may arrive a few frames late. Include the latest
## available values for diagnostics, without attributing a cause to the stall.
func record_stall(frame_ms: float, elapsed_s: float, cpu_ms: float, gpu_ms: float) -> void:
	var index := 0
	while index < stalls.size() and stalls[index].frame_ms >= frame_ms:
		index += 1
	if index >= MAX_STALLS:
		return
	stalls.insert(index, {
		"frame": frames.size(), "frame_ms": frame_ms,
		"end_s": elapsed_s, "simulation_s": float(physics.size()) / Engine.physics_ticks_per_second,
		"latest_cpu_ms": cpu_ms if cpu_ms > 0.0 else null,
		"latest_gpu_ms": gpu_ms if gpu_ms > 0.0 else null,
	})
	if stalls.size() > MAX_STALLS:
		stalls.pop_back()


func combine(other: RefCounted) -> void:
	frames.append_array(other.frames)
	physics.append_array(other.physics)
	cpu.append_array(other.cpu)
	gpu.append_array(other.gpu)
	calls.append_array(other.calls)
	primitives.append_array(other.primitives)
	peak_video_bytes = maxi(peak_video_bytes, other.peak_video_bytes)


## Nearest-rank percentiles, including the slowest frames. Empty means unavailable.
static func stats(values: PackedFloat64Array) -> Dictionary:
	var n := values.size()
	if n == 0:
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for v in sorted:
		total += v
	return {
		"count": n,
		"mean": total / n,
		"p50": sorted[ceili(n * 0.50) - 1],
		"p95": sorted[ceili(n * 0.95) - 1],
		"p99": sorted[ceili(n * 0.99) - 1],
		"max": sorted[-1],
	}


func summary(rendered: bool) -> Dictionary:
	var result := {"physics_step_ms": stats(physics)}
	if not rendered or frames.is_empty():
		return result
	var frame_stats := stats(frames)
	var over_60 := 0
	var over_30 := 0
	var over_50_ms := 0
	for v in frames:
		if v > 1000.0 / 60.0:
			over_60 += 1
		if v > 1000.0 / 30.0:
			over_30 += 1
		if v > 50.0:
			over_50_ms += 1
	result.merge({
		"frame_ms": frame_stats,
		"fps": 1000.0 / frame_stats.mean,
		"over_16_67_ms": over_60,
		"over_33_33_ms": over_30,
		"over_50_ms": over_50_ms,
		"render_cpu_ms": stats(cpu),
		"render_gpu_ms": stats(gpu),
		"draw_calls": stats(calls),
		"primitives": stats(primitives),
		"peak_video_mib": peak_video_bytes / 1048576.0,
	})
	return result
