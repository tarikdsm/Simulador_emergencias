extends SceneTree
## Deterministic flight over actual terrain. --inspect saves a review set.

class Scene extends Node3D:
	const Runner := preload("res://bench/benchmark.gd")
	const Region := preload("res://world/region.gd")
	const Landscape := preload("res://world/landscape.gd")
	const Forest := preload("res://world/forest.gd")
	var env := Region.new()
	var terrain := Landscape.new()
	var forest: Forest
	var camera := Camera3D.new()
	var trees := true
	var shade := true
	var quality := 1
	var output := "user://"

	func _ready() -> void:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--out="):
				output = arg.trim_prefix("--out=")
			if arg.begins_with("--quality="):
				quality = clampi(arg.trim_prefix("--quality=").to_int(), 0, 2)
			if arg == "--without-trees":
				trees = false
			if arg == "--without-shade":
				shade = false
		add_child(terrain)
		terrain.build(env)
		if trees:
			forest = Forest.new()
			forest.ground_shade = shade
			add_child(forest)
			var started := Time.get_ticks_usec()
			var before := Performance.get_monitor(Performance.MEMORY_STATIC)
			forest.build(env)
			print("FOREST trees=%d build_ms=%.1f static_delta_mib=%.1f" % [forest.tree_count,
				(Time.get_ticks_usec() - started) * .001,
				(Performance.get_monitor(Performance.MEMORY_STATIC) - before) / 1048576.0])
		add_child(camera)
		camera.far = 23500
		camera.fov = 59
		camera.current = true
		if "--levels" in OS.get_cmdline_user_args():
			_review_levels()
		elif "--inspect" in OS.get_cmdline_user_args():
			_review()
		else:
			var runner := Runner.new()
			runner.output = "user://forest.json"
			runner.context = {"quality": quality, "trees": forest.tree_count if trees else 0,
				"ground_shade": trees and shade, "scene": "forest"}
			runner.warmup_seconds = 4.0
			runner.phase_seconds = 6.0
			runner.phases = [&"valley", &"woodland", &"overhead", &"ridge"]
			add_child(runner)

	func _view(eye: Vector3, target: Vector3) -> void:
		camera.look_at_from_position(eye, target)
		terrain.update_view(eye, quality)
		if trees:
			forest.update_view(eye, quality)

	func benchmark_frame(phase: StringName, progress: float) -> void:
		var z := -200.0 - progress * 600.0
		var ground := env.ground(1728, z)
		match phase:
			&"valley":
				_view(Vector3(65, 208 - 68 * progress, 2370 - 620 * progress), Vector3(0, 53, -920))
			&"woodland":
				var eye := Vector3(1728, ground + 24, z)
				_view(eye, eye + Vector3(-55, -18, -100))
			&"overhead":
				_view(Vector3(1728, ground + 345, z), Vector3(1728, ground, z - 44))
			&"ridge":
				_view(Vector3(1280, 660, -1160 + z), Vector3(-2200, -100, -3440))

	func _review() -> void:
		for phase in [&"valley", &"woodland", &"overhead", &"ridge"]:
			benchmark_frame(phase, .42)
			await _save(phase)
		for p in [Vector2(328.05, 223.53), Vector2(-321.5, -124.42),
				Vector2(-351.83, -103.78), Vector2(-161.72, 128.45)]:
			var focus := Vector3(p.x, env.ground(p.x, p.y) + 9, p.y)
			_view(focus + Vector3(6, -1, 22), focus)
			await _save("tree_%d" % int(p.x))
		get_tree().quit()

	func _review_levels() -> void:
		var focus := Vector3(-161.72, 9, 128.45)
		for distance in [118, 543]:
			for setting in [0, 2]:
				camera.fov = rad_to_deg(2.0 * atan(17.0 / distance))
				quality = setting
				_view(focus + Vector3(.9, .16, .40) * distance, focus)
				await _save("detail_%d_%d" % [distance, setting])
		get_tree().quit()

	func _save(label: String) -> void:
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var err := image.save_png(output.path_join(label + ".png"))
		print(label, " saved=", err, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				" primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))


func _init() -> void:
	root.add_child.call_deferred(Scene.new())
