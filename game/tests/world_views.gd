extends SceneTree
## Camera-only inspection. Save images outside the resource tree, never in a player's settings.
const Game = preload("res://main.gd")
var app: Game
var output := ""


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if output.is_empty() or not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	app = Game.new()
	root.add_child(app)
	app.depart(0)
	app.set_process(false)
	app.set_physics_process(false)
	app.hud.visible = false
	app.plane.visible = false
	app.menu.visible = false
	await shot("below",Vector3(0,32,1410),Vector3(-6,0,270),30.)
	await shot("path",Vector3(0,56.51,1410),Vector3(-6,0,270),30.)
	await shot("above",Vector3(0,82,1410),Vector3(-6,0,270),30.)
	await shot("opposite",Vector3(0,56.51,-1410),Vector3(6,0,-270),30.)
	await shot("hills",Vector3(-740,471,-2120),Vector3(2730,201,-2990))
	await shot("reservoir",Vector3(-1060,923,-1710),Vector3(-1300,-35,-4300))
	await shot("river",Vector3(-600,214,1690),Vector3(-1270,-65,882))
	await shot("farm",Vector3(538,142,1730),Vector3(749,15,1260))
	await shot("valley",Vector3(0,391,4325),Vector3(0.,-618.,0.))
	await shot("high",Vector3(1210,1948,480),Vector3(-521.,-1200.,-1340.))
	await shot("airfield",Vector3(15,57,470),Vector3(125,1,193))
	await shot("apron",Vector3(90,5,100), Vector3(109,1,94), 40.)
	await shot("terminal",Vector3(279,31,405),Vector3(138,3,299), 51.)
	await shot("ground",Vector3(-4,1.86,515),Vector3(-29,0,217))
	quit()


func shot(id: String,eye: Vector3,target: Vector3,angle := 50.) -> void:
	app.camera.fov = angle
	app.camera.look_at_from_position(eye,target)
	app.scenery.update_view(eye,app.cfg.quality)
	app.scenery.approach.observe(eye)
	app.landscape.update_view(eye,app.cfg.quality)
	app.forest.update_view(eye,app.cfg.quality)
	for _i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(output.path_join(id+".png"))
	print(id," ",err)
