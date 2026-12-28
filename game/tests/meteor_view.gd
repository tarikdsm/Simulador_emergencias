# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Fixed frames of an actual replay. Use -- --test --out=PATH.

const Main := preload("res://main.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
var app: Main
var folder := ""
var failed := false
var overlay := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--out="): folder = a.trim_prefix("--out=")
	if "--test" not in args or folder.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	app = Main.new()
	app.pilot = Pad.new()
	root.add_child(app)
	app.set_process_input(false)
	app.set_physics_process(false)
	app.set_process(false)
	app.sound.volume = 0.
	app.cfg.start_cockpit = false
	app.pilot.prefer_pad = true
	app.depart(app.sortie.METEOR)
	for i in 120*10: app._physics_process(1./120.)
	app.pause_game()
	app.review.open(app)
	app.review._action(app,11)
	app.menu.visible = false
	for frame in [-3,-2,-1,0,1,3,5,9,20,41,81,175,321]:
		await capture("asa_%03d"%(frame+10),frame)
	app.menu.visible = true
	await capture("inspecao",146)
	app.review._action(app,11)
	await capture("reverso",5)
	app.menu.visible = false
	for frame in [-2,-1,0,1,3,6,12,26,64]:
		await capture("saida_%03d"%(frame+10),frame)
	app.review._action(app,5)
	for frame in [-10,-3,0,4,9,13,20,50]:
		await capture("externa_%03d"%(frame+10),frame)
	app.camera.reset(true)
	app.camera.look = Vector2(1.62,.095)
	for frame in [-3,1,5,14,85]:
		await capture("cabine_%03d"%(frame+10),frame)
	app.review._action(app,7)
	app.home()
	app._process(.001)
	if app.meteor_fx.visible: failed = true
	app.queue_free()
	await process_frame
	print("METEOR_VIEW ", "FAIL" if failed else "OK")
	quit(int(failed))


func capture(label: String,offset: int) -> void:
	app.review._jump(app,app.review.impact_tick+offset)
	app._process(.0001)
	if app.meteor_fx.sheets.is_visible_in_tree()!=(offset>=0 and offset<161):
		print("Visibilidade incorreta ",label)
		failed = true
	for i in 7:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.save_png(folder.path_join(label+".png"))!=OK: failed = true
