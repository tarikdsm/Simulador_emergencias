# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Valida os pontos de apoio, instrumentos, partes móveis e o ciclo de danos.
## Rode após --headless --import. O teste não requer driver gráfico.

const Trainer := preload("res://aircraft/trainer.gd")
const Flight := preload("res://sim/flight.gd")
const Bench := preload("res://tests/sim_env.gd")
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
	_check(not p.Windows.visible and not p.blades.visible, "Cabine e disco em rotação")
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
	_near(plane._glass.get_shader_parameter("pitch"), 5.3, .00001, "Arfagem")
	_near(plane._glass.get_shader_parameter("bank"), deg_to_rad(-42.), .00001, "Inclinação")
	_check(p.aileron_r.rotation.x < 0. and p.aileron_l.rotation.x > 0., "Sinal dos ailerons")
	_check(p.elevator.rotation.x > 0. and p.rudder.rotation.y > 0., "Profundor e leme")
	_check(p.pedal_l_l.rotation.x < p.pedal_l_r.rotation.x, "Freio diferencial")
	_check(p.switch_pump.rotation.x < p.switch_heat.rotation.x, "Bomba e aquecimento")
	_near(p.flap_r.rotation.x, deg_to_rad(20.), .001, "Flap")
	f.volts = 0.
	f.rpm = 0.
	f.compression.gear_l = .104
	plane.sync(f, DT, false)
	_angle("fuel_quantity", 126.)
	_angle("flow", 126.)
	_angle("bus", 126.)
	_check(p.Windows.visible and p.blades.visible, "Vista de fora com motor parado")
	_near(p.bogie_l.position.y, plane.rest.bogie_l.origin.y+.104,.0001,"Curso do trem")


func _separation() -> void:
	plane.reset()
	env.level = 9.0
	f.reset(Vector3(36., 16., -27.), 49., 72.)
	plane.global_transform = Transform3D(f.basis, f.position)
	plane.sync(f, DT, false)
	var p := plane.parts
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
	_check(p.wing_l.get_surface_override_material(0) is ShaderMaterial, "Material de impacto")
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
		plane.sync(f,1./60.,false)
	for id in plane._damage._fragments:
		var debris = plane._damage._fragments[id]
		var pose: Transform3D = p[id].global_transform
		_check(pose.is_finite(), "Transformação inválida " + id)
		_near(pose.basis.determinant(),1.,.0001,"Rigidez " + id)
		var low := INF
		for probe in debris._probes:
			var point: Vector3 = pose * (probe + debris._local_centre)
			low = minf(low, point.y - debris._radius)
		_near(low,env.level,.025,"Solo local " + id)
		_check(debris._velocity.length() < .6, "Repouso " + id)
	plane.reset()
	for id in marks:
		_check(not p[id].top_level and p[id].transform.is_equal_approx(plane.rest[id]), "Reset " + id)
	_check(plane._damage._fragments.is_empty() and not p.break_wing_l.visible, "Sobras no reset")
	_check(p.wing_l.get_surface_override_material(0) == null,"Pintura restaurada")
	_check(not plane._lamps.wing_l.is_empty(),"Luzes da asa")
	f.reset(Vector3.ZERO)
	plane.global_transform = Transform3D(f.basis,f.position)
	plane.sync(f, DT, false)


func _run() -> void:
	root.add_child(plane)
	_geometry()
	_gauges()
	_separation()
	for msg in errors:
		push_error(msg)
	print("PT-SDV | %d verificações | %d erros" % [checks,errors.size()])
	quit(0 if errors.is_empty() else 1)
