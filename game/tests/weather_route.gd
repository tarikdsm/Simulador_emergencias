# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Percurso fixado em coordenadas do mundo. Não mede física, som nem interface.
## -- --test --inspect para capturas ou -- --test --out=... para medição.

class Route extends Node3D:
	const Runner = preload("res://bench/benchmark.gd")
	const Region = preload("res://world/region.gd")
	const Flight = preload("res://sim/flight.gd")
	const Landscape = preload("res://world/landscape.gd")
	const Forest = preload("res://world/forest.gd")
	const Scenery = preload("res://world/scenery.gd")
	const View = preload("res://play/view.gd")
	const Trainer = preload("res://aircraft/trainer.gd")
	const Effects = preload("res://world/effects.gd")
	var region := Region.new()
	var f := Flight.new(region)
	var terrain := Landscape.new()
	var forest := Forest.new()
	var scenery := Scenery.new()
	var view := View.new()
	var plane := Trainer.new()
	var fx := Effects.new()
	var quality := 1
	var output := ProjectSettings.globalize_path("res://../.cache/weather")
	var no_volume := false
	var no_rain := false
	var failed := false

	func _ready() -> void:
		var args := OS.get_cmdline_user_args()
		no_volume = "--without-volume" in args
		no_rain = "--without-rain" in args
		for arg in args:
			if arg.begins_with("--quality="): quality = clampi(arg.trim_prefix("--quality=").to_int(), 0, 2)
			if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
		for node in [terrain, forest, scenery, view, plane, fx]:
			add_child(node)
		plane.environment = region
		fx.bind_windows(plane.parts.Windows)
		terrain.build(region)
		scenery.build(region, terrain.terrain_material.get_shader_parameter("elevation"), forest)
		forest.sun = terrain.sun
		forest.build(region)
		var vp := get_viewport()
		vp.msaa_3d = Viewport.MSAA_2X if quality == 1 else (Viewport.MSAA_4X if quality == 2 else Viewport.MSAA_DISABLED)
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.scaling_3d_scale = .8 if quality == 0 else 1.
		if quality == 0: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		DirAccess.make_dir_recursive_absolute(output)
		if "--inspect" in args:
			_review()
			return
		var run := Runner.new()
		run.context = {"scene":"weather", "quality":quality, "route":"final36",
			"volume":not no_volume, "rain":not no_rain}
		run.output = output.path_join("route.json")
		run.warmup_seconds = 3.
		run.phase_seconds = 3.
		run.phases = [&"day", &"rain", &"glass", &"sunset", &"mist", &"switch"]
		if "--extra" in args: run.phases.append(&"all_skies")
		if "--moon-only" in args: run.phases.clear()
		if "--moon" in args or "--moon-only" in args: run.phases.append_array([&"moon", &"moon_storm"])
		add_child(run)

	func benchmark_phase(phase: StringName) -> void:
		region.weather = 2 if phase in [&"rain", &"glass", &"moon_storm"] else 0
		f.reset(Vector3(0., 128., 2610.), 69., 0., 390., 20)
		plane.reset()
		view.reset(phase == &"glass")

	func benchmark_frame(phase: StringName, progress: float) -> void:
		if phase == &"switch": region.weather = 2 if floori(progress * 8.) % 2 else 0
		f.position = Vector3(0., 128. - 21. * progress, 2610. - 340. * progress)
		var daylight := _period(phase)
		if phase == &"all_skies":
			var target := floori(progress * 12.) % 4
			region.weather = 2 if target == 3 else 0
			daylight = target % 3
		_frame(4. + progress * 10., daylight)

	func _period(phase: StringName) -> int:
		match phase:
			&"sunset": return 1
			&"mist": return 2
			&"moon", &"moon_storm": return 3
		return 0

	func _frame(clock: float, daylight: int) -> void:
		region.daylight = daylight
		region.clock = clock
		f.time_s = clock
		f.wind = region.wind(f.position)
		plane.global_transform = Transform3D(f.basis, f.position)
		plane.sync(f, 1./60., view.cockpit)
		view.follow(f, plane, region, 1./60.)
		terrain.set_weather(region.weather, daylight)
		terrain.update_view(view.position, quality)
		scenery.update_view(view.position, quality)
		scenery.approach.observe(plane.global_transform * Trainer.EYE)
		forest.update_view(view.position, quality)
		fx.update(view, f, region, 1./60., true, false)
		if no_volume: terrain.climate.visible = false
		if no_rain:
			fx.rain.visible = false
			fx._wet_window.visible = false

	func _review() -> void:
		var glass: MeshInstance3D = plane.parts.Windows
		var material := glass.get_active_material(0)
		var stages: Array[StringName] = [&"day", &"rain", &"sunset", &"mist"]
		var args := OS.get_cmdline_user_args()
		if "--moon-only" in args: stages.clear()
		if "--moon" in args or "--moon-only" in args: stages.append_array([&"moon", &"moon_storm"])
		for phase in stages:
			benchmark_phase(phase)
			var daylight := _period(phase)
			for label in ["solo", "final", "cabine", "alto"]:
				view.reset(label == "cabine")
				match label:
					"solo": f.reset(Vector3(0,0,561))
					"alto": f.reset(Vector3(805,620,650), 96., 323.)
					_: f.reset(Vector3(0,118,2420),69.,0.,390.,20)
				_frame(6., daylight)
				var storm := region.weather == 2 and not no_rain
				if fx.rain.visible != storm or fx._wet_window.visible != (storm and view.cockpit):
					printerr("Chuva inesperada em ", phase, " ", label)
					failed = true
				if glass.get_active_material(0) != material or fx._wet_window.mesh != glass.mesh:
					printerr("A película substituiu o vidro.")
					failed = true
				await _shot(phase + "_" + label)
				if storm and phase == &"rain" and label == "cabine" and "--extra" in args:
					await _check_cockpit()
			if not "--extra" in args: continue
			if phase == &"moon":
				view.reset(false)
				view.look.y = .095
				f.reset(Vector3(-1840.,440.,-1710.),83.,355.)
				_frame(6., daylight)
				await _shot("moon_lago")
				view.reset(false)
				view.look = Vector2(-.92,.72)
				_frame(6., daylight)
				await _shot("moon_estrelas")
				view.reset(true)
				f.reset(Vector3(0,51,1350),69.,0.,390.,20)
				_frame(12., daylight)
				await _shot("moon_curta")
			if phase == &"moon_storm":
				view.reset(false)
				f.reset(Vector3(0,118,2420),69.,0.,390.,20)
				_frame(8.1, daylight)
				await _shot("moon_storm_flash")
			if phase == &"rain":
				view.reset(false)
				f.reset(Vector3(0,118,2420),69.,0.,390.,20)
				_frame(8.1, daylight)
				await _shot("rain_flash")
				view.reset(true)
				view.look = Vector2(1.08,-.21)
				_frame(12., daylight)
				await _shot("rain_lateral")
				glass.hide()
				if fx._wet_window.is_visible_in_tree():
					printerr("Gotas sem o vidro.")
					failed = true
				glass.show()
				view.reset(true)
				view.look.y = -.39
				_frame(12., daylight)
				await _shot("rain_painel")
				view.reset(false)
				f.reset(Vector3(805,1700,650), 96., 323.)
				_frame(15., daylight)
				await _shot("rain_topo")
			if phase == &"mist":
				view.reset(true)
				f.reset(Vector3(0,51,1350),69.,0.,390.,20)
				_frame(12., daylight)
				await _shot("mist_curta")
			if phase == &"sunset":
				view.reset(false)
				f.reset(Vector3(805,620,650), 96., 135.)
				_frame(6., daylight)
				await _shot("sunset_leste")
		get_tree().quit(int(failed))

	func _shot(id: String) -> void:
		for i in 8: await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var result := img.save_png(output.path_join(id + ".png"))
		if result != OK: failed = true
		print(id, " ", result)
		if id in ["moon_solo", "moon_final", "moon_cabine", "moon_storm_final"]:
			_check_moon(img, id != "moon_storm_final")

	func _check_moon(img: Image, clear: bool) -> void:
		# O disco deve acompanhar a direção do reflexo e sumir sob o teto.
		var source := view.global_position + terrain.sun.basis.z * 3000.
		var uv := view.unproject_position(source) / get_viewport().get_visible_rect().size
		var center := Vector2i(uv * Vector2(img.get_size()))
		var bounds := Rect2i(Vector2i.ZERO, img.get_size()).grow(-1)
		if not bounds.has_point(center) or view.is_position_behind(source):
			printerr("A lua saiu da visada da pista 36.")
			failed = true
			return
		var light := 0.
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				light += img.get_pixel(center.x + dx, center.y + dy).get_luminance()
		light /= 9.
		print("Direção da lua ", center, "  Luminância ", snappedf(light, .001))
		if (clear and light < .6) or (not clear and light > .45):
			printerr("A luminância na direção da lua diverge do céu esperado.")
			failed = true

	func _check_cockpit() -> void:
		# Compare a mesma câmera e o mesmo instante, removendo só a água.
		var wet := get_viewport().get_texture().get_image()
		fx.rain.hide()
		fx._wet_window.hide()
		for i in 2: await RenderingServer.frame_post_draw
		var dry := get_viewport().get_texture().get_image()
		var w := wet.get_width()
		var h := wet.get_height()
		var changed := 0
		var pillar := 0
		var sky := 0
		for y in range(0, h, 2):
			for x in range(0, w, 2):
				var base := dry.get_pixel(x,y).get_luminance()
				var du := absf(wet.get_pixel(x,y).get_luminance() - base)
				if du < .035: continue
				var uv := Vector2(.5 + (x - .5 * w) * 9. / (16. * h), float(y) / h)
				if uv.x > .39 and uv.x < .95 and uv.y > .67: changed += 1
				# Isole a borracha da coluna, que afina em direção ao painel.
				var axis := .14 + uv.y * .30
				var radius := .062 * (1. - uv.y)
				if base < .04 and absf(uv.x - axis) < radius and uv.y < .56: pillar += 1
				if uv.y < .38 and uv.x > .40: sky += 1
		print("Visada ", sky, "  Painel ", changed, "  Coluna ", pillar)
		if changed != 0 or sky == 0 or pillar != 0:
			printerr("A água deve aparecer pela janela e preservar o painel e a coluna.")
			failed = true


func _initialize() -> void:
	if not "--test" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		printerr("O ensaio precisa de renderização e de -- --test.")
		quit(2)
		return
	root.add_child.call_deferred(Route.new())
