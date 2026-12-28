# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Câmeras fixas para comparar o solo, as silhuetas e a luz no cenário integral.

const Capture = preload("res://tests/weather_route.gd")

class Inspection extends Capture.Route:
	const STAGES := {
		"campos": [Vector3(538,142,1730), Vector3(749,15,1260), 50.],
		"rio": [Vector3(-600,214,1690), Vector3(-1270,-65,882), 50.],
		"vale": [Vector3(0,391,4325), Vector3(0.,-618.,0.), 50.],
		"serra": [Vector3(-740,471,-2120), Vector3(2730,201,-2990), 50.],
		"alto": [Vector3(1210,1948,480), Vector3(-521.,-1200.,-1340.), 50.],
		"sitios": [Vector3(487,229,961), Vector3(780,108,247), 34.],
		"terreiro": [Vector3(674,147,464), Vector3(746,114,366), 41.],
		"pista": [Vector3(-4,1.86,515), Vector3(-29,0,217), 50.],
		"pasto": [Vector3(-688,42,1534), Vector3(-268,7,1164), 53.],
	}
	var only := PackedStringArray()
	var homes := {}

	func _review() -> void:
		var args := OS.get_cmdline_user_args()
		for arg in args:
			if arg.begins_with("--only="): only = arg.trim_prefix("--only=").split(",")
		plane.reset()
		plane.hide()
		fx.hide()
		view.reset(false)
		get_viewport().use_taa = quality > 0
		if "--benchmark" in args:
			var run := Runner.new()
			run.context = {"scene":"landscape", "quality":quality, "route":"farms", "taa":get_viewport().use_taa}
			run.output = output.path_join("route.json")
			run.warmup_seconds = 4.
			run.phase_seconds = 4.
			run.phases = [&"campos", &"rio", &"alto", &"sitios", &"mata"]
			add_child(run)
			return
		_houses()
		for id: String in STAGES.keys() + homes.keys() + ["mata","copas","solo","externa","cabine","tarde","noite"]:
			if not only.is_empty() and not id in only: continue
			var flight := id in ["solo","externa","cabine","tarde","noite"]
			plane.visible = flight
			fx.visible = flight
			if flight:
				view.reset(id == "cabine")
				get_viewport().use_taa = quality > 0 and not view.cockpit
				match id:
					"solo": f.reset(Vector3(0,0,561))
					"externa","tarde","noite": f.reset(Vector3(-1420.,443.,-1980.),107.,167.)
					_: f.reset(Vector3(0,118,2420),69.,0.,390.,20)
				_frame(6., 1 if id == "tarde" else (3 if id == "noite" else 0))
			else:
				benchmark_frame(id, 0.)
			for i in 12: await RenderingServer.frame_post_draw
			await _shot(id)
		get_tree().quit(int(failed))

	func _houses() -> void:
		const Farms = preload("res://world/homesteads.gd")
		const Plot = preload("res://world/farm_plot.gd")
		var points := FileAccess.get_file_as_bytes(Farms.SOURCE).to_vector4_array()
		var trunks := Farms.new()._existing_trunks(points)
		for index in [20, 27, 28, 30, 75, 92, 93]:
			var house := Plot.new(region, points[index], index, trunks.get(index, Vector2.INF))
			var eye := house.world(13., 18.)
			eye.y = maxf(eye.y + 4., house.centre.y + 5.5)
			homes["casa%d" % index] = [eye, house.centre + Vector3.UP * 1.7, 50.]

	func benchmark_phase(_phase: StringName) -> void:
		pass

	func benchmark_frame(phase: StringName, progress: float) -> void:
		var eye: Vector3
		var target: Vector3
		if phase in [&"mata", &"copas"]:
			var z := -200. - progress * 600.
			if phase == &"mata":
				var focus := Vector3(1728., region.ground(1728., -480.) + 9., -480.)
				eye = focus + Vector3(96.,127.,510.) + progress * Vector3(18.,-50.,-121.)
				target = focus
				view.fov = 40.
			else:
				eye = Vector3(1728., region.ground(1728., z) + 24., z)
				target = eye + Vector3(-55., -18., -100.)
				view.fov = 59.
		else:
			var stage: Array = STAGES[phase] if STAGES.has(phase) else homes[phase]
			eye = stage[0]
			target = stage[1]
			view.fov = stage[2]
			eye += eye.direction_to(target) * progress * 169.
		view.look_at_from_position(eye,target)
		terrain.update_view(eye,quality)
		scenery.update_view(eye,quality)
		scenery.approach.observe(eye)
		forest.update_view(eye,quality)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var output := ""
	for arg in args:
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if not "--test" in args or output.is_empty():
		printerr("Use -- --test --out=PASTA e escolha --inspect ou --survey.")
		quit(2)
		return
	if "--survey" in args:
		if DisplayServer.get_name() != "headless":
			printerr("O levantamento deve ser executado com --headless.")
			quit(2)
			return
		_survey.call_deferred(output)
		return
	if not "--inspect" in args or DisplayServer.get_name() == "headless":
		printerr("As capturas precisam de uma janela e de --inspect.")
		quit(2)
		return
	root.add_child.call_deferred(Inspection.new())


# Registre os mesmos campos das colisões nas duas revisões. Os identificadores
# de objetos da cena mudam entre execuções e ficam fora da comparação.
func _survey(output: String) -> void:
	const Region = preload("res://world/region.gd")
	const Forest = preload("res://world/forest.gd")
	const Scenery = preload("res://world/scenery.gd")
	var region := Region.new()
	var scenery := Scenery.new()
	var forest := Forest.new()
	root.add_child(scenery)
	root.add_child(forest)
	scenery.build(region, null, forest)
	forest.build(region)
	var boxes := {}
	for cell in region.obstacles._cells.values():
		for box in cell.obstacles:
			boxes[box] = [box.center, box.half, box.yaw, box.rounding, box.kind, box.lo, box.hi, box.first_cell]
	DirAccess.make_dir_recursive_absolute(output)
	var survey := FileAccess.open(output.path_join("survey.bin"), FileAccess.WRITE)
	if not survey:
		printerr("Falha ao gravar o levantamento em ", output)
		quit(1)
		return
	var ok := survey.store_buffer(var_to_bytes([boxes.values(), region.obstacles._trees]))
	survey.close()
	print("Levantamento com ", forest.tree_count, " troncos e ", boxes.size(), " caixas.")
	quit(0 if ok else 1)
