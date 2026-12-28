extends SceneTree
## Usage: --script res://tests/landscape_preview.gd -- --out=absolute/output/directory

const Region = preload("res://world/region.gd")
const Landscape = preload("res://world/landscape.gd")
var env := Region.new()
var terrain := Landscape.new()
var camera := Camera3D.new()
var scenery
var forest
var out := "user://"
var world := Node3D.new()


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	root.add_child(world)
	world.add_child(terrain)
	terrain.build(env)
	if ResourceLoader.exists("res://world/scenery.gd"):
		scenery = load("res://world/scenery.gd").new()
		world.add_child(scenery)
		scenery.build(env)
	if ResourceLoader.exists("res://world/forest.gd") and "--trees" in OS.get_cmdline_user_args():
		forest = load("res://world/forest.gd").new()
		world.add_child(forest)
		forest.build(env)
	world.add_child(camera)
	camera.far = 23500
	camera.fov = 59
	camera.current = true
	await capture("final", Vector3(65, 208, 2370), Vector3(0, 53, -920))
	await capture("lake", Vector3(1280, 660, -1160), Vector3(-2200, -100, -3440))
	await capture("strip", Vector3(3, 4.5, 525), Vector3(12, 3, 120))
	await capture("terminal", Vector3(38, 30, 425), Vector3(154, 3, 288))
	await capture("farm", Vector3(648, 98, 960), Vector3(766, 12, 581))
	terrain.set_weather(2)
	await capture("rain", Vector3(-42, 105, 1520), Vector3(0, 12, 130))
	quit()


func capture(id: String, at: Vector3, target: Vector3) -> void:
	camera.look_at_from_position(at, target)
	terrain.update_view(at, 1)
	for count in 12:
		if forest: forest.update_view(at, 1)
		if scenery: scenery.update_view(at, 1)
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(out.path_join(id + ".png"))
	print(id," ", err, " draws ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" triangles ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
