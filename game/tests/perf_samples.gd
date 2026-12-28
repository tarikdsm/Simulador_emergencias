extends SceneTree

const Samples := preload("res://bench/samples.gd")


func _init() -> void:
	var a := Samples.new()
	var b := Samples.new()
	for i in range(100, 0, -1):
		(a if i > 50 else b).frames.append(i)
	a.physics.append(0.1)
	b.physics.append(0.5)
	b.peak_video_bytes = 2 * 1048576
	a.combine(b)
	var result := a.summary(true)
	for duration in [42, 44, 43, 46, 41, 45, 47, 48, 49, 50, 40]:
		a.record_stall(duration, 1.0, 0.0, 2.0)
	var checks := [
		result.frame_ms.count == 100, result.frame_ms.p50 == 50,
		result.frame_ms.p95 == 95, result.frame_ms.p99 == 99,
		result.frame_ms.max == 100, is_equal_approx(result.fps, 1000.0 / 50.5),
		result.over_16_67_ms == 84, result.over_33_33_ms == 67, result.over_50_ms == 50,
		result.physics_step_ms.p95 == 0.5, result.peak_video_mib == 2.0,
		result.render_gpu_ms.is_empty(), not a.summary(false).has("fps"),
		a.frames[0] == 100, b.frames.size() == 50, Samples.stats(PackedFloat64Array()).is_empty(),
		a.stalls.size() == 8, a.stalls[0].frame_ms == 50, a.stalls[-1].frame_ms == 43,
		a.stalls[0].latest_cpu_ms == null, a.stalls[0].latest_gpu_ms == 2.0,
	]
	print("SAMPLES checks=%d failures=%d" % [checks.size(), checks.count(false)])
	quit(1 if checks.has(false) else 0)
