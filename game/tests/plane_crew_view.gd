# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Compara a mesma pose com e sem o modelo do piloto na cena efetiva do jogo.
## --test desativa a gravação de preferências. --perf habilita a medição.

const Samples := preload("res://bench/samples.gd")
const OUTPUT := "res://../tools/aircraft/preview/"
const N := 72
var app
var folder := ProjectSettings.globalize_path(OUTPUT)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--out="): folder = ProjectSettings.globalize_path(arg.trim_prefix("--out="))
	if "--test" not in args or DisplayServer.get_name() == "headless":
		printerr("Requer renderização e -- --test [--perf].")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	for i in 18:
		await process_frame
	await _save("menu")
	app.depart(0)
	if app.camera.cockpit:
		app.controls.act(&"camera", app)
	app.camera.look = Vector2(-2.17,-.09)
	app.camera._last_input = -15.
	await _save("ground")
	app.depart(3)
	for i in 12:
		await process_frame
	if app.camera.cockpit:
		app.controls.act(&"camera",app)
	await _save("chase")
	app.controls.act(&"camera",app)
	await _save("cabin")
	app.controls.act(&"camera",app)
	for i in 6:
		await process_frame
	app.process_mode = Node.PROCESS_MODE_DISABLED
	if "--perf" in args:
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		await _measure("chase")
	var subject: Transform3D = app.plane.global_transform
	var camera: Camera3D = app.camera
	camera.fov = 33.
	camera.global_position = subject * Vector3(-8.34,1.4,-7.19)
	camera.look_at(subject * Vector3(0.,.24,1.8))
	await _save("front")
	if "--perf" in args:
		await _measure("front")
	camera.fov = 31.
	camera.global_position = subject * Vector3(-1.55,.448,-.955)
	camera.look_at(subject * Vector3(-.239,.394,-.1))
	await _save("window")
	if "--perf" in args:
		await _measure("window")
		_motion_cost()
	if "--descanso" in args:
		var f = app.sortie.f
		f.occupant._pass_out(f.time_s,f.occupant.Cause.LOAD)
		f.time_s += .65
		app.plane.sync(f,.65,false)
		await _save("relaxed")
	quit()


func _save(view: String) -> void:
	for i in 7:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var code := image.save_png(folder.path_join("crew_"+view+".png"))
	print("crew_",view," ",code," ",image.get_size())
	assert(code == OK)
	assert(app.plane._crew.visible == (view != "cabin"))


func _motion_cost() -> void:
	var pilot = app.plane._crew
	var f = app.sortie.f
	for cockpit in [false,true]:
		var start := Time.get_ticks_usec()
		for i in 10000:
			pilot.sync(f,1./60.,cockpit)
		print("Animação com cabine=",cockpit, " %.2f µs" % [(Time.get_ticks_usec()-start)*.0001])

func _measure(view: String) -> void:
	var pilot: Node3D = app.plane._crew
	var states := [Samples.new(),Samples.new()]
	var vp := root.get_viewport_rid()
	# ABBA after warming both paths, same scene and camera throughout.
	for show in [true,false]:
		pilot.visible = show
		for i in 18:
			await process_frame
	for k in [0,1,1,0]:
		pilot.visible = bool(k)
		for i in 12:
			await process_frame
		var last := Time.get_ticks_usec()
		for i in N:
			await process_frame
			var now := Time.get_ticks_usec()
			states[k].sample_viewport(vp,(now-last)*.001,i/60.)
			last = now
	pilot.visible = true
	for k in 2:
		var m: Samples = states[k]
		print("%s com piloto=%s | CPU %.3f ms GPU %.3f ms | %.0f chamadas %.0f primitivas" %
				[view, bool(k), Samples.stats(m.cpu).get("p50",-1.),
				Samples.stats(m.gpu).get("p50",-1.), Samples.stats(m.calls).p50,
				Samples.stats(m.primitives).p50])
