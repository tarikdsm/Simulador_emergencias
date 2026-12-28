# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Valida os pontos de apoio, instrumentos, partes móveis e o ciclo de danos.
## Rode após --headless --import. O teste não requer driver gráfico.

const Trainer := preload("res://aircraft/trainer.gd")
const Flight := preload("res://sim/flight.gd")
const Bench := preload("res://tests/sim_env.gd")
const Obstacles := preload("res://world/obstacles.gd")
const DT := 1.0 / 120.0
var errors := PackedStringArray()
var checks := 0
var plane := Trainer.new()
var env := Bench.new()
var f := Flight.new(env)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors.append(message)


func _near(value: float, reference: float, tol: float, message: String) -> void:
	_check(absf(value - reference) <= tol, "%s  %.6f != %.6f" % [message, value, reference])


func _angle(key: String, degrees: float) -> void:
	var rad: float = plane.parts[key].rotation.z
	_near(angle_difference(rad, deg_to_rad(degrees)), 0., .0001, key)


func _bounds(key: String) -> AABB:
	var piece: MeshInstance3D = plane.parts[key]
	return plane.global_transform.affine_inverse() * piece.global_transform * piece.get_aabb()


func _obstructs(key: StringName, start: Vector3, end: Vector3) -> bool:
	var piece: MeshInstance3D = plane.parts[key]
	var local := piece.global_transform.affine_inverse() * plane.global_transform
	var a := local * start
	var b := local * end
	var face := piece.mesh.get_faces()
	for i in range(0,face.size(),3):
		var point = Geometry3D.segment_intersects_triangle(a,b,face[i],face[i+1],face[i+2])
		if point != null:
			return true
	return false


func _sightline() -> void:
	# O piloto está 400 m acima da pista e a 3,8 km da cabeceira.
	f.reset(Vector3(0.,400.,4400.),70.)
	var eye := plane.eye()
	var to_runway := f.basis.inverse() * (Vector3(0.,0.,600.) - f.position)
	for id in [&"engine",&"panel",&"fuselage"]:
		_check(not _obstructs(id,eye.origin,eye.origin + eye.origin.direction_to(to_runway)*3.),
				"Linha de visão a 70 nós obstruída por " + id)
	var tangent := tan(deg_to_rad(Trainer.FOV * .5))
	for id in [&"indicated",&"bank_index",&"altitude",&"turn",&"compass",&"vertical",
			&"tach",&"fuel_quantity",&"bus",&"flow"]:
		var point: Vector3 = eye.affine_inverse() * plane.to_local(plane.parts[id].global_position)
		var half_height := -point.z * tangent
		_check(absf(point.y) < half_height and absf(point.x) < half_height*16./9., "Mostrador fora da vista " + id)


func _beam_contact() -> void:
	plane.reset()
	env.obstacles = Obstacles.new()
	env.obstacles.add_tree(Vector3(-5.,0.,-10.),16.,.14)
	f.reset(Vector3.UP * 7.,105.)
	for i in 32:
		f.step(DT,{})
		plane.global_transform = Transform3D(f.basis,f.position)
		plane.sync(f,DT,false)
	_check(f.detached.wing_l and not f.detached.wing_r, "Impacto assimétrico")
	_check(f.flex.wing_l[4].z > 0., "Recuo da ponta atingida")
	for key in [&"wing_l",&"aileron_l",&"flap_l"]:
		var node: MeshInstance3D = plane.parts[key]
		for index in 5:
			var sample: Vector4 = node.get_instance_shader_parameter(plane._damage.STATIONS[index])
			_check(sample.is_equal_approx(f.flex.wing_l[index]), "Viga após a ruptura %s estação %d" % [key,index])
	env.obstacles = null
	plane.reset()


func _geometry() -> void:
	var p := plane.parts
	_check(p.size() >= 58, "Importação incompleta")
	for k in f.PARTS:
		_check(p.has(k), "Falta peça " + k)
	_near(_bounds("wing_l").position.x, -5.50, .04, "Ponta esquerda")
	_near(_bounds("wing_r").end.x, 5.50, .04, "Ponta direita")
	_near(_bounds("tail").end.y, 1.47, .01, "Deriva")
	_near(_bounds("tail").end.z, 5.98, .035, "Cone de cauda")
	_near(_bounds("blades").end.y, .965, .002, "Raio da hélice")
	_near(p.prop.position.z, -2.30, .001, "Centro do cubo")
	var expected := [Vector3(-1.27,-1.25,.38),Vector3(1.27,-1.25,.38),Vector3(0.,-1.25,-1.27)]
	for i in 3:
		var id: String = ["wheel_l","wheel_r","wheel_n"][i]
		var b := _bounds(id)
		var lower := b.get_center()
		lower.y = b.position.y
		_near(lower.distance_to(expected[i]), 0., .003, "Contato " + id)
	_check(plane.eye().origin.x < 0., "Olho do piloto")
	_check(Trainer.FOV >= 52. and Trainer.FOV <= 66., "Campo de visão")


func _gauges() -> void:
	var p := plane.parts
	f.reset(Vector3(237.0, 472., 830.), 81., 333., 320., 20)
	f.ias_kt = 68.
	f.cas_kt = 94.
	f.alt_ft = 4125.
	f.vsi_fpm = -770.
	f.rpm = 2360.
	f.fuel_l = 127.
	f.fuel_flow_lph = 27.
	f.volts = 26.3
	f.pitch_deg = 5.3
	f.bank_deg = -42.
	f.heading_deg = 321.
	f.aileron = .41
	f.elevator = -.68
	f.rudder = .33
	f.brake_l = .87
	f.brake_r = .1
	f.pump = true
	f.pitot_heat = false
	plane.global_transform = Transform3D(f.basis,f.position)
	plane.sync(f, DT, true)
	_check(plane._finish.glass.get_shader_parameter("inside") and not p.blades.visible, "Cabine e disco em rotação")
	_near(plane._finish.compass.uv1_offset.x,321./360.,.00001,"Bússola")
	_check(not p.break_engine.visible, "Berço exposto prematuramente")
	_angle("indicated", -97.04)
	_angle("altitude", -45.)
	_angle("thousands", -148.5)
	_angle("vertical", 151.6)
	_angle("compass", 321.)
	_angle("bank_index", -42.)
	_angle("tach", -79.4)
	_angle("fuel_quantity", -34.02)
	_angle("flow", 12.6)
	_angle("bus", -81.1125)
	_angle("yoke_l", -29.93)
	_angle("yoke_r", -29.93)
	_near(plane._horizon.get_shader_parameter("pitch"), 5.3, .00001, "Arfagem")
	_near(plane._horizon.get_shader_parameter("bank"), deg_to_rad(-42.), .00001, "Inclinação")
	_check(p.aileron_r.rotation.x < 0. and p.aileron_l.rotation.x > 0., "Sinal dos ailerons")
	_check(p.elevator.rotation.x > 0. and p.rudder.rotation.y > 0., "Profundor e leme")
	_check(p.pedal_l_l.rotation.x < p.pedal_l_r.rotation.x, "Freio diferencial")
	_check(p.switch_pump.rotation.x < p.switch_heat.rotation.x, "Bomba e aquecimento")
	_near(p.flap_r.rotation.x, deg_to_rad(20.), .001, "Flap")
	f.volts = 0.
	f.rpm = 0.
	f.compression.gear_l = .104
	f.flex.gear_l[0] = Vector4(-.07, .104, .056, 0.)
	f.flex.wing_l[4] = Vector4(.028, .286, -.041, .13)
	plane.sync(f, DT, false)
	_angle("fuel_quantity", 126.)
	_angle("flow", 126.)
	_angle("bus", 126.)
	_check(not plane._finish.glass.get_shader_parameter("inside") and p.blades.visible, "Vista de fora com motor parado")
	_near(p.bogie_l.position.y, plane.rest.bogie_l.origin.y+.104,.0001,"Curso do trem")
	_near(p.bogie_l.position.x, plane.rest.bogie_l.origin.x-.07,.0001,"Flecha lateral do trem")
	_near(p.bogie_l.position.z, plane.rest.bogie_l.origin.z+.056,.0001,"Recuo do trem")
	for id in [&"wing_l", &"aileron_l", &"flap_l"]:
		_check(p[id].get_instance_shader_parameter(&"flex4") == f.flex.wing_l[4],"Torção em "+id)


func _separation() -> void:
	plane.reset()
	env.level = 9.0
	f.reset(Vector3(36., 16., -27.), 49., 72.)
	plane.global_transform = Transform3D(f.basis, f.position)
	plane.sync(f, DT, false)
	var p := plane.parts
	var surface_original: Material = p.wing_l.get_surface_override_material(0)
	for id in Flight.Fragment.PIVOTS:
		_check(plane.rest[id].origin.is_equal_approx(Flight.Fragment.PIVOTS[id]), "Pivô de ruptura "+id)
	var marks := {
		&"wing_l":Vector3(-4.1,.88,-.52), &"wing_r":Vector3(5.,.89,.51),
		&"engine":Vector3(.21,.0,-1.77), &"prop":Vector3(.0,-.92,-2.30),
		&"tail":Vector3(0.,1.22,5.34), &"fuselage":Vector3(.45,-.2,1.32),
		&"gear_l":Vector3(-1.27,-1.20,.38), &"gear_r":Vector3(1.27,-1.2,.38),
		&"gear_n":Vector3(0.,-1.25,-1.27),
	}
	for id in marks:
		f.strike(id, plane.global_transform * marks[id], .48, &"tree")
	plane.sync(f, DT, false)
	_check(plane._damage._fragments.is_empty(), "Amassado virou ruptura")
	_check(p.wing_l.get_surface_override_material(0) == surface_original, "Reusou material no impacto")
	_near(p.wing_l.get_instance_shader_parameter(&"strike").w, .48,.0001,"Intensidade")
	_near(plane._damage._centres.wing_l.distance_to(marks.wing_l), 0., .0001, "Centro local")
	for id in marks:
		f.strike(id, plane.global_transform * marks[id], .69, &"tree")
	plane.sync(f, DT, false)
	_check(plane._damage._fragments.size() == 8, "Rupturas simultâneas")
	_check(p.break_engine.visible and p.break_wing_l.visible, "Detalhes de ruptura")
	var before: Vector3 = p.wing_l.global_position
	plane.position += Vector3(340.,100.,-20.)
	_near(p.wing_l.global_position.distance_to(before), 0., .001, "Vínculo do destroço")
	for i in 720:
		for step in 2: f.step(1./120.,{})
		plane.sync(f,1./60.,false)
	for id in plane._damage._fragments:
		var debris: Dictionary = f.fragments[id]
		var pose: Transform3D = p[id].global_transform
		_check(pose.is_finite(), "Transformação inválida " + id)
		_near(pose.basis.determinant(),1.,.0001,"Rigidez " + id)
		var low := INF
		for probe in debris.probes:
			var point: Vector3 = pose * (probe + debris.offset)
			low = minf(low, point.y - debris.radius)
		_near(low,env.level,.025,"Solo local " + id)
		_check(debris.velocity.length() < .6, "Repouso " + id)
	plane.reset()
	for id in marks:
		_check(not p[id].top_level and p[id].transform.is_equal_approx(plane.rest[id]), "Reset " + id)
	_check(plane._damage._fragments.is_empty() and not p.break_wing_l.visible, "Sobras no reset")
	_check(p.wing_l.get_surface_override_material(0) == surface_original,"Pintura restaurada")
	_check(not plane._lamps.wing_l.is_empty(),"Luzes da asa")
	f.reset(Vector3.ZERO)
	plane.global_transform = Transform3D(f.basis,f.position)
	plane.sync(f, DT, false)


func _run() -> void:
	root.add_child(plane)
	_geometry()
	_sightline()
	_beam_contact()
	_gauges()
	_separation()
	for msg in errors:
		push_error(msg)
	print("PT-SDV | %d verificações | %d erros" % [checks,errors.size()])
	quit(0 if errors.is_empty() else 1)
