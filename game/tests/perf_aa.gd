# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Trajetórias com passo fixo de câmera. As capturas vêm depois do trecho cronometrado.

const Main = preload("res://main.gd")
const Samples = preload("res://bench/samples.gd")
const ROUTES := ["home", "external", "cockpit", "grove", "ground", "orbit"]
const REGIONS := {
	"home": Rect2i(1100, 297, 800, 96),
	"external": Rect2i(640, 390, 640, 310),
	"cockpit": Rect2i(729, 746, 511, 264),
	"grove": Rect2i(910, 60, 920, 325),
}


class TestMain extends Main:
	var use_game_policy := true

	func _sync_antialiasing(front: bool) -> void:
		if use_game_policy: super._sync_antialiasing(front)


var app: TestMain
var opts := {}
var routes := PackedStringArray()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--test" in args:
		quit(2)
		return
	for arg in args:
		var kv := arg.trim_prefix("--").split("=",true,1)
		if kv.size() == 2: opts[kv[0]] = kv[1]
	routes = str(opts.get("routes", "home,external,cockpit,grove")).split(",")
	for route in routes:
		if route not in ROUTES:
			quit(2)
			return
	if "--check-policy" in args:
		_check_policy.call_deferred()
	elif opts.has("analyze"):
		_analyze.call_deferred()
	elif DisplayServer.get_name() == "headless" or int(opts.get("count", 72)) <= 0:
		quit(2)
	elif int(opts.get("shots", 0)) > 0 and not DirAccess.dir_exists_absolute(str(opts.get("out", ""))):
		printerr("Use --out com o caminho absoluto de uma pasta existente.")
		quit(2)
	else:
		_run.call_deferred()


func _check_policy() -> void:
	app = TestMain.new()
	root.add_child(app)
	var checks := 0
	for level: int in [0, 1, 2, 0]:
		app.cfg.quality = level
		app.forest.update_view(app.camera.position, level)
		var profile: Vector4 = app.forest._distant.get_shader_parameter("canopy")
		if (profile.x < .6) != (level == 0):
			printerr("Perfil incorreto de folhagem em Q", level)
			quit(1)
			return
		for inside in [true, false]:
			app.camera.cockpit = inside
			for front: bool in [false, true]:
				app._sync_antialiasing(front)
				checks += 1
				if root.use_taa != (level > 0 and (front or not inside)):
					printerr("TAA incorreto em Q", level, ", cabine ", inside, ", menu ", front)
					quit(1)
					return
	print("AA_POLICY ", checks)
	quit()


func _run() -> void:
	app = TestMain.new()
	var mode := str(opts.get("aa", "game"))
	app.use_game_policy = mode == "game"
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.sound.volume = 0.
	app._bench = Main.Benchmark.new()
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	match mode:
		"taa":
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.use_taa = true
		"taa2": root.use_taa = true
		"smaa": root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
		"fxaa": root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		"msaa4": root.msaa_3d = Viewport.MSAA_4X
		"fsr2":
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		"native", "game": pass
		_:
			app._bench.free()
			quit(2)
			return
	var results := {"routes":{}, "quality":app.cfg.quality, "resolution":str(root.size),
		"mode":mode, "msaa":root.msaa_3d, "ssaa":root.screen_space_aa}
	var count := int(opts.get("count",72))
	var shots := int(opts.get("shots",0))
	var warm := 48
	var failed := false
	for route in routes:
		var sample := Samples.new()
		var grove := route in ["grove", "ground"]
		app.plane.visible = not grove
		app.menu.visible = not grove
		app.effects.visible = not grove
		if route == "home": app.home()
		elif not grove:
			app.benchmark_phase(&"external")
			app.camera.reset(route == "cockpit")
		else:
			app.hud.visible = false
			app.camera.fov = 40.
			app._sync_antialiasing(true)
		var last := 0
		var start := 0
		for i in warm+count+shots:
			if grove:
				var look := Vector3(1728.,app.region.ground(1728.,-480.)+9.,-480.)
				if route == "ground":
					var eye := Vector3(1768., app.region.ground(1768., -456.) + 2.5, -456.)
					app.camera.fov = 59.
					app.camera.look_at_from_position(eye, look)
				else: app.camera.look_at_from_position(look+Vector3(96.,127.,510.),look)
				app.camera.rotate_y(atan((i-count-warm)*.25*tan(deg_to_rad(20.))/540.))
				app.landscape.update_view(app.camera.position,app.cfg.quality)
				app.scenery.update_view(app.camera.position,app.cfg.quality)
				app.forest.update_view(app.camera.position,app.cfg.quality)
			else:
				for j in 2: app._physics_process(1./120.)
				app._process(1./60.)
				if route == "orbit":
					var angle := (i-warm-count)*.028+.79
					var focus := app.plane.global_position
					var offset := Vector3(11.*sin(angle),1.6,-11.*cos(angle))
					app.camera.look_at_from_position(focus+app.plane.global_basis*offset,focus)
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i == warm-1: start = now
			if i >= warm and i < warm+count:
				sample.sample_viewport(rid,(now-last)*.001,(now-start)*.000001)
			elif i >= warm+count:
				var frame := i-warm-count
				var image := root.get_texture().get_image()
				var path := str(opts.out).path_join("%s_%02d" % [route,frame])
				if frame == 0 or route == "orbit":
					if image.save_png(path+".png") != OK: failed = true
				if shots > 1:
					image.convert(Image.FORMAT_L8)
					var file := FileAccess.open(path+".l8",FileAccess.WRITE)
					if file:
						file.store_buffer(image.get_data())
						file.close()
					else: failed = true
			last = now
		results.routes[route] = sample.summary(true)
		results.routes[route].taa = root.use_taa
		if app.use_game_policy and root.use_taa != (app.cfg.quality > 0 and route != "cockpit"):
			printerr("TAA inesperado em ", route)
			failed = true
	print("AA_RESULTS ",JSON.stringify(results))
	app._bench.free()
	quit(1 if failed else 0)


## Analisa a sequência depois, sem afetar o aquecimento nem o tempo de GPU.
func _analyze() -> void:
	var shots := int(opts.get("shots", 12))
	if shots < 3:
		quit(2)
		return
	var report := {}
	for route in routes:
		if not REGIONS.has(route): continue
		var roi: Rect2i = REGIONS[route]
		var first := PackedByteArray()
		var last := PackedByteArray()
		var histogram := PackedInt64Array()
		histogram.resize(511)
		var delta := 0
		var gradient := 0
		for i in shots:
			var path := str(opts.analyze).path_join("%s_%02d.l8" % [route, i])
			var pixels := FileAccess.get_file_as_bytes(path)
			if pixels.size() != 1920 * 1080:
				printerr("Esperava quadro L8 de 1920 × 1080 em ", path)
				quit(2)
				return
			for y in range(roi.position.y, roi.end.y):
				var left := 1920 * y + roi.position.x
				for p in range(left, left + roi.size.x):
					if p > left: gradient += absi(pixels[p] - pixels[p - 1])
					if i >= 2:
						var change := absi(pixels[p] - 2 * last[p] + first[p])
						delta += change
						histogram[change] += 1
			first = last
			last = pixels
		var count := roi.get_area() * (shots - 2)
		var needed := ceili(.99 * count)
		var p99 := 0
		while histogram[p99] < needed:
			needed -= histogram[p99]
			p99 += 1
		report[route] = {
			"temporal_mean": float(delta) / count,
			"temporal_p99": p99,
			"horizontal_gradient": float(gradient) / ((roi.size.x - 1) * roi.size.y * shots)
		}
	print("AA_METRICS ", JSON.stringify(report))
	quit(2 if report.is_empty() else 0)
