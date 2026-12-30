# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/plane_wreck_view.gd"
## Junções esmagadas nos dois sentidos, antes e após a ruptura. Com
## -- --test --capture, salva também vistas de inspeção fora do projeto.

const Frame := preload("res://aircraft/frame.gd")
const DT := 1.0 / 120.0
const DIR := "res://../.cache/ciclo03/destrocos"
const LOADS := {
	&"engine": [Vector3(.396, -.16, -2.08), Vector3(-1., .37, .76), 75000.],
	&"fuselage": [Vector3(.513, -.38, -1.04), Vector3(-1., .5, .34), 68000.],
	&"tail": [Vector3(.214, .21, 4.19), Vector3(-1., -.65, -.43), 14000.],
}
const FACES := {
	&"engine": [&"break_back_engine", &"break_prop", &"break_gear_n"],
	&"fuselage": [&"break_engine", &"break_tail", &"break_wing_l", &"break_gear_l"],
	&"tail": [&"break_back_tail"],
}
var _checks := 0
var _errors := PackedStringArray()


func _check(ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_errors.append(detail)


func _crush(side: float, count := 3) -> void:
	plane.reset()
	f.reset(Vector3.ZERO)
	plane.global_transform = Transform3D(Basis.IDENTITY, f.position)
	f.rpm = 0.
	var flip := Vector3(side, 1., 1.)
	for repeat in count:
		for id in LOADS:
			var load_data: Array = LOADS[id]
			var p: Vector3 = load_data[0] * flip
			var n: Vector3 = load_data[1] * flip
			f._frame.impact(id, p, n.normalized(), load_data[2], 4000.)
			for tick in 420:
				if not f._frame.moving:
					break
				f._frame.advance(f, DT)
			_check(not f._frame.moving, "Convergência de " + id)
	var gap := 0.
	for id in [&"engine", &"tail"]:
		var width := .52 if id == &"engine" else .295
		var z := -1.112 if id == &"engine" else 2.94
		for i in 64:
			var a := TAU * i / 64.
			var p := Vector3(width * cos(a), .1 + .38 * sin(a), z)
			gap = maxf(gap, f.frame_offset(id, p).distance_to(f.frame_offset(&"fuselage", p)))
	_check(gap < .00001, "Folga estrutural antes de separar")
	print("CRUSH side=%.0f hits=%d gap=%.8f m plastic=%.1f J" % [side, count, gap, f._frame.plastic_work])
	for id in LOADS:
		var p: Vector3 = LOADS[id][0] * flip
		var shift := f.frame_offset(id, p).length()
		_check(shift > .015 and shift < 1., "Deslocamento de " + id)
		print("  %s %.5f m" % [id, shift])
		f.strike(id, f.position + p, .90, &"dirt")
	_sync()


func _cabin(side: float) -> void:
	var panel: Transform3D = plane.parts.panel.transform
	_check(panel.is_finite() and panel.basis.determinant() > .25, "Painel invertido")
	var rail := Vector3(.5 * side, -.14, -.89)
	var inside := rail + f.frame_offset(&"fuselage", rail) - panel * rail
	_check(side * inside.x > .015, "Margem junto à chapa da porta")
	var eye := plane.eye()
	var crew := plane._crew
	for turn in [-1., 1., 0.]:
		f.aileron = turn
		f.rudder = turn
		plane.sync(f, 0., true)
		_check(not crew.visible and eye == plane.eye(), "Câmera em esmagamento")
		_sync()
		_check(crew.visible and panel == plane.parts.panel.transform, "Alternar a câmera")
		for arm in [crew._left, crew._right]:
			var goal: Vector3 = panel * (arm._control.transform * arm.anchor)
			_check(arm.hand.position.distance_to(goal) < .0001, "Empunhadura deslocada")
			_check(absf(arm.hand.basis.determinant() - 1.) < .0001, "Escala da mão")
		for key in ["l", "r"]:
			var pedal: Vector3 = plane.parts["pedal_l_" + key].position
			var move: Vector3 = crew._fabric.get_shader_parameter("foot_" + key)
			_check((move + pedal).distance_to(panel * pedal) < .0001, "Pedal " + key)


func _separate() -> void:
	var poses := {}
	for id in LOADS:
		poses[id] = plane.parts[id].global_transform
	for id in OFFSETS:
		f.strike(id, f.position + HITS[id], 1. - f.damage[id], &"dirt")
	_sync()
	for id in FACES:
		_check(poses[id].is_equal_approx(plane.parts[id].global_transform), "Salto de " + id)
		for key in FACES[id]:
			var face: MeshInstance3D = plane.parts[key]
			_check(face.is_visible_in_tree(), "Ruptura exposta de " + key)
			_check(face.global_transform.is_equal_approx(poses[id]), "Pivô de " + key)
			# As chapas e as peças internas precisam herdar as mesmas curvas
			# e a mesma dobra de contato que o revestimento ao redor.
			for param in Frame.SAMPLES.slice(0, f.frame_flex[id].size()) + \
					[&"mount", &"strike", &"dent", &"seams"]:
				_check(face.get_instance_shader_parameter(param) == \
						plane.parts[id].get_instance_shader_parameter(param), "%s em %s" % [param, key])
	for id in f.fragments:
		f.fragments[id].position += OFFSETS[id]
	_sync()


func _read() -> Image:
	for i in 6:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# Vista ortogonal à lateral. Abaixo das janelas, ocultar o interior deve
# preservar a imagem. Desligar sombras durante a comparação isola a malha.
func _occlusion(side: float, count: int) -> void:
	sun.shadow_enabled = false
	camera.fov = 24.
	var at := plane.position + Vector3(0., -.23, -.82)
	camera.global_position = at + Vector3.RIGHT * (2.6 * side)
	camera.look_at(at)
	for turn in [-1., 1., 0.]:
		f.rudder = turn
		f.aileron = turn
		_sync()
		plane.parts.panel.visible = false
		plane._crew.visible = false
		var empty := await _read()
		plane.parts.panel.visible = true
		plane._crew.visible = true
		var fitted := await _read()
		var size := empty.get_size()
		var pixels := 0
		for y in range(ceili(size.y * .36), size.y):
			for x in size.x:
				var delta := fitted.get_pixel(x, y) - empty.get_pixel(x, y)
				if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > .15:
					pixels += 1
		print("CABIN side=%.0f hits=%d rudder=%.0f pixels=%d" % [side, count, turn, pixels])
		_check(pixels < .00005 * size.x * size.y, "Interseção da cabine")
	sun.shadow_enabled = true


func _capture(label: String, side: float) -> void:
	var cockpit := label == "cockpit"
	plane.sync(f, DT, cockpit)
	if cockpit:
		camera.fov = Trainer.FOV
		camera.global_transform = plane.global_transform * plane.eye()
	else:
		var view: Array = VIEWS[label]
		var eye: Vector3 = view[0]
		var at: Vector3 = view[1]
		if label in ["hood", "side"] and side > 0.:
			eye.x = -eye.x
			at.x = -at.x
		sun.rotation_degrees = Vector3(-40., 152. if eye.z < at.z else -39., 0.)
		camera.fov = view[2]
		camera.global_position = plane.position + eye
		camera.look_at(plane.position + at)
	_check(plane._crew.visible != cockpit, "Piloto em " + label)
	var tag := "normal" if side == 0. else ("left" if side < 0. else "right")
	var file := "crush_%s_%s.png" % [tag, label]
	var path := ProjectSettings.globalize_path(DIR.path_join(file))
	var frame := await _read()
	_check(frame.save_png(path) == OK, "Salvar " + file)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var capture := "--capture" in args
	if "--test" not in args or (capture and DisplayServer.get_name() == "headless"):
		printerr("Use -- --test. A opção --capture exige uma janela com renderização.")
		quit(2)
		return
	if capture:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
		await _setup()
	else:
		camera.free()
		floor_node.free()
		sun.free()
		root.add_child(plane)
		plane.environment = self
		f = Flight.new(self)
	_stand("whole")
	_sync()
	_check(plane.parts.panel.transform == plane.rest.panel, "Painel no solo")
	if capture:
		await _capture("side", 0.)
	f.reset(Vector3.UP * 85., 78.)
	plane.global_transform = Transform3D(f.basis, f.position)
	_sync()
	_check(plane.parts.panel.transform == plane.rest.panel, "Painel no ar")
	if capture:
		await _capture("whole", 0.)
		await _capture("cockpit", 0.)
	for side in [-1., 1.]:
		for count in [1, 2, 6, 3]:
			_crush(side, count)
			_cabin(side)
			if capture:
				await _occlusion(side, count)
		if capture:
			await _capture("hood", side)
			await _capture("side", side)
			await _capture("cockpit", side)
		_separate()
		if capture:
			for label in ["wall", "motor", "shaft", "boom", "tail", "rib", "roof", "gear"]:
				await _capture(label, side)
		plane.reset()
		_check(plane.parts.panel.transform == plane.rest.panel, "Painel restaurado")
		_check(plane._crew._panel == Transform3D.IDENTITY, "Comandos restaurados")
		for id in FACES:
			for key in FACES[id]:
				_check(not plane.parts[key].visible, "Restauração de " + key)
	print("CRUSH checks=%d failures=%d" % [_checks, _errors.size()])
	for message in _errors:
		printerr("FAIL ", message)
	quit(1 if not _errors.is_empty() else 0)
