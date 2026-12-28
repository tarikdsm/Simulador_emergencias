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
	app.menu.library.open(app.menu,false)
	await capture("archive")
	app.menu.back()
	app.menu.show_page("missions",2)
	await capture("missions")
	app.menu.cursor = 11
	app.menu.queue_redraw()
	await capture("abort_mission")
	app.menu.cursor = 12
	app.menu.queue_redraw()
	await capture("rock_mission")
	app.menu.back()
	app.menu.show_page("cases",1)
	await capture("cases")
	app.menu.cursor = 2
	app.menu.queue_redraw()
	await capture("case_irohy")
	app.menu.cursor = app.sortie.Cases.REPORTS.size()
	app.menu.accept()
	await capture("editor")
	app.menu.back()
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
	app.camera.look = Vector2(.98,.1)
	app.camera._last_input = -15.
	for i in 58: await process_frame
	await capture("fire")
	app.depart(8)
	for i in 514: app._physics_process(1./120.)
	await capture("birds")
	app.depart(8)
	app.sortie.f.strike(&"wing_l",app.sortie.f.position+Vector3(-3,.7,0),1.,&"tree")
	await capture("damage")
	app.sortie.cases.select(1)
	app.depart(-1)
	for i in 40*120: app._physics_process(1./120.)
	app.pause_game()
	app.menu.cursor = app.menu.PAUSE.find("Salvar voo")
	app.menu.accept()
	await capture("store")
	app.menu.back()
	app.menu.cursor = app.menu.PAUSE.find("Rever voo")
	await capture("pause")
	app.menu.accept()
	app.review._jump(app,16*120)
	await capture("review")
	app.review._action(app,7)
	app.sortie.sky = 3
	app.sortie.origin = 2
	app.sortie.custom_height = 187.
	app.depart(0)
	await capture("sunset")
	app.sortie.sky = 4
	app.sortie.origin = 1
	app.depart(0)
	await capture("mist")
	app.sortie.sky = 0
	app.sortie.origin = 6
	app.depart(0)
	await capture("parked")
	app.sortie.sky = 5
	app.depart(0)
	app.camera.look = Vector2(-2.27,.18)
	app.camera._last_input = -20.
	await capture("moon_apron")
	app.sortie.origin = 0
	app.depart(0)
	await capture("moon_strip")
	app.controls.act(&"camera",app)
	await capture("moon_cabin")
	app.sortie.origin = 2
	app.sortie.custom_height = 220.
	app.depart(0)
	await capture("moon_final")
	app.sortie.f.reset(Vector3(0,72,1750),68.,0.,381.,20)
	app.controls.act(&"camera",app)
	await capture("moon_near")
	app.sortie.trigger(&"storm")
	for i in 60: await process_frame
	await capture("moon_rain")
	app.sortie.sky = 0
	app.depart(10)
	app.camera.look = Vector2(.62,.04)
	app.camera._last_input = -20.
	for i in 3086: app._physics_process(1./120.)
	await capture("water_final")
	for i in 17: await process_frame
	await capture("ditch")
	app.depart(11)
	await capture("hillside")
	app.depart(12)
	await capture("grass_strip")
	app.benchmark_phase(&"impact")
	for i in 27: await process_frame
	await capture("touch")
	for i in 63: await process_frame
	await capture("crash")
	quit()


func capture(id: String) -> void:
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(out.path_join(id + ".png"))
	print(id," ",err)
