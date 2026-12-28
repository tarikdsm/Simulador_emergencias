extends SceneTree
## Captures actual game states to an explicit directory, including the rendered aircraft.
var app
var out := "user://"


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--test" in args:
		printerr("Add -- --test to keep settings isolated")
		quit(2)
		return
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await capture("home")
	app.menu.show_page("missions",2)
	await capture("missions")
	app.menu.back()
	app.menu.show_page("free",9)
	await capture("free")
	app.depart(0)
	await capture("runway")
	app.controls.act(&"camera",app)
	await capture("cabin")
	app.depart(3)
	await capture("final")
	app.controls.act(&"map",app)
	await capture("map")
	app.controls.act(&"help",app)
	await capture("help")
	app.controls.act(&"help",app)
	app.controls.act(&"camera",app)
	await capture("pilot")
	app.depart(5)
	await capture("storm")
	app.pause_game()
	app.menu.show_page("report")
	await capture("report")
	app.home()
	app.menu.show_page("options")
	await capture("settings")
	app.menu.show_page("calibrate")
	await capture("pad")
	app.home()
	app.menu.show_page("controls")
	await capture("controls")
	app.sortie.origin = 1
	app.depart(0)
	app.controls.act(&"failures",app)
	await capture("faults")
	app.controls.act(&"failures",app)
	app.sortie.trigger(&"fire")
	for i in 180: app._physics_process(1./120.)
	await capture("fire")
	app.depart(8)
	app.sortie.f.strike(&"wing_l",app.sortie.f.position+Vector3(-3,.7,0),1.,&"tree")
	await capture("damage")
	quit()


func capture(id: String) -> void:
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(out.path_join(id + ".png"))
	print(id," ",err)
