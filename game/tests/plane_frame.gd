# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Continuidade entre malha e simulação, com e sem uma GPU.
## O ensaio visual e a medição ficam em plane_frame_view.gd.

const Flight := preload("res://sim/flight.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const Frame := preload("res://aircraft/frame.gd")
const Bench := preload("res://tests/sim_env.gd")
const Obstacles := preload("res://world/obstacles.gd")
const TREE := Vector3(.33,0.,-2.45)
const DT := 1. / 120.
const MARKS := {
	&"engine": Vector3(-.42,-.11,-1.94),
	&"fuselage": Vector3(-.45,.045,1.37),
	&"tail": Vector3(-1.45,.21,4.94)
}

var checks := 0
var errors := PackedStringArray()
var plane := Trainer.new()
var f := Flight.new(Bench.new())
var daylight := 3


# Vetores de prova propositadamente grandes e assimétricos. Isolam o erro
# de interpolação do resultado de um acidente gerado pelo integrador.
static func deform(state: Flight) -> void:
	var body := PackedVector4Array([
		Vector4(.038,-.037,.064,-.109), Vector4(.013,-.007,.021,-.031),
		Vector4(.014,.002,.021,-.032), Vector4(.004,-.004,.012,-.009),
		Vector4(.114,-.057,.017,-.132), Vector4(.017,-.019,.003,-.033),
		Vector4(.184,-.106,-.152,-.174), Vector4(.088,-.033,-.067,-.051)])
	state.frame_flex.fuselage = body
	state.frame_flex.engine = PackedVector4Array([
		Vector4(.153,-.113,.251,-.31), Vector4(.102,-.071,.146,-.122), body[0],body[1]])
	state.frame_flex.tail = PackedVector4Array([body[6],body[7],
		Vector4(.291,-.251,-.224,-.14), Vector4(.206,-.126,-.152,-.05),
		Vector4(.38,-.348,-.293,-.22), Vector4(.353,-.188,-.188,-.072),
		Vector4(.26,.643,.35,.0), Vector4(-.086,-.128,.105,.0),
		Vector4(-.374,-.186,.123,.0)])
	state.elevator = -.76
	state.rudder = .69
	state.prop_angle = .28


static func dent(state: Flight, id: StringName, amount: float) -> void:
	state.strike(id, state.position + state.basis * MARKS[id], amount, &"tree")


static func collide() -> Flight:
	var env := Bench.new()
	env.obstacles = Obstacles.new()
	env.obstacles.add_tree(TREE,16.,.14)
	var state := Flight.new(env)
	state.reset(Vector3.UP * 7.,80.)
	return state


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors.append(message)


func _loaded() -> void:
	for id in Frame.GROUPS:
		for key in Frame.GROUPS[id]:
			var node: MeshInstance3D = plane.parts[key]
			var mount: Vector4 = node.get_instance_shader_parameter(&"mount")
			var origin: Vector3 = plane.rest[id].origin
			if id != key:
				origin += plane.rest[key].origin
			_check(Vector3(mount.x,mount.y,mount.z).is_equal_approx(origin), "Origem de " + key)
			_check(mount.w == Frame.MODE[id], "Seção de " + key)
			var reach := f.frame_offset(id,MARKS[id]).length()
			_check(node.extra_cull_margin > reach, "Volume visível de " + key)
			for i in f.frame_flex[id].size():
				var sample: Vector4 = node.get_instance_shader_parameter(Frame.SAMPLES[i])
				_check(sample == f.frame_flex[id][i], "Estação %s %d" % [key,i])
	for key in [&"rudder",&"elevator"]:
		var node: MeshInstance3D = plane.parts[key]
		var h: Vector3 = node.get_instance_shader_parameter(&"hinge")
		var q := Quaternion(h.x,h.y,h.z,sqrt(1.-h.length_squared()))
		_check(Basis(q).is_equal_approx(node.basis), "Dobradiça de " + key)


func _seams() -> void:
	for id in [&"engine", &"tail"]:
		var section: Vector2 = plane._damage.SEAMS[id]
		var z := section.y if id == &"engine" else section.x
		var width := .521 if id == &"engine" else .295
		for i in 64:
			var angle := TAU * i / 64.
			var p := Vector3(cos(angle) * width, .10 + sin(angle) * .38, z)
			var d := f.frame_offset(id,p).distance_to(f.frame_offset(&"fuselage",p))
			_check(d < .00001, "Fresta entre fuselagem e %s %.4f m" % [id,d])


func _reset() -> void:
	f.reset(Vector3(3.,5.,-2.),74.,29.)
	plane.reset()
	plane.global_transform = Transform3D(f.basis,f.position)
	plane.sync(f,DT,false)
	for id in Frame.GROUPS:
		for key in Frame.GROUPS[id]:
			var node: MeshInstance3D = plane.parts[key]
			_check(not node.top_level and node.extra_cull_margin == 0., "Restaurar "+key)
			_check(node.get_instance_shader_parameter(&"mount") == Vector4.ZERO, "Cavernas em "+key)
	_check(plane.parts.prop.position == plane.rest.prop.origin, "Cubo restaurado")
	_check(plane._night._beacon.node.position == plane._night._beacon.rest, "Beacon restaurado")
	_check(not plane.parts.break_engine.visible and not plane.parts.break_tail.visible, "Sem rupturas")


func _release() -> void:
	var poses := {}
	for id in [&"tail",&"engine",&"prop"]:
		poses[id] = plane.parts[id].global_transform
	var h: Basis = plane.parts.rudder.basis
	var e: Basis = plane.parts.elevator.basis
	dent(f,&"engine",1.)
	dent(f,&"tail",1.)
	plane.sync(f,DT,false)
	_check(plane.parts.break_engine.visible and plane.parts.break_tail.visible, "Cavernas expostas")
	_check(not plane._night._beacon.node.visible and not plane._night._rear.node.visible,
			"Luzes desligadas na peça solta")
	for id in poses:
		var node: Node3D = plane.parts[id]
		_check(node.top_level, "Peça livre " + id)
		_check(node.global_transform.is_equal_approx(poses[id]), "Continuidade na soltura de "+id)
	f.rudder = -.1
	f.elevator = .58
	plane.translate(Vector3(.22,.18,.25))
	for i in 37:
		for id in poses:
			Flight.Fragment.advance(f.fragments[id],DT,f.env)
	plane.sync(f,DT,false)
	for id in poses:
		var node: Node3D = plane.parts[id]
		_check(node.global_transform == Flight.Fragment.pose(f.fragments[id]), "Trajetória de "+id)
	_check(plane.parts.rudder.basis == h and plane.parts.elevator.basis == e,"Comandos retidos")
	_loaded()


func _physical_impact() -> void:
	plane.reset()
	f = collide()
	var curve := PackedVector4Array()
	for tick in 49:
		f.step(DT,{})
		if tick == 0:
			curve = f.frame_flex.engine.duplicate()
			_check(f.detached.engine and f.detached.prop and curve[1].z > .02,"Choque no motor")
		plane.global_transform = Transform3D(f.basis,f.position)
		plane.sync(f,DT,false)
		for i in curve.size():
			var frame: Vector4 = plane.parts.engine.get_instance_shader_parameter(Frame.SAMPLES[i])
			_check(frame == curve[i], "Forma preservada no destroço em %d" % tick)
		for id in [&"engine",&"prop"]:
			if f.fragments.has(id):
				var actual: Transform3D = plane.parts[id].global_transform
				_check(actual == Flight.Fragment.pose(f.fragments[id]), "Pose " + id)
	_check(plane.parts.break_engine.visible,"Caverna exposta após choque")
	print("Impacto real | 80 kt | recuo do motor à direita %.1f mm" % (curve[1].z * 1000.))


func _run() -> void:
	root.add_child(plane)
	plane.environment = self
	f.reset(Vector3(3.,5.,-2.),74.,29.)
	plane.global_transform = Transform3D(f.basis,f.position)
	plane.sync(f,DT,false)
	var wing: Transform3D = plane.parts.wing_l.transform
	var eye := plane.eye()
	var mass := f.mass
	deform(f)
	for id in MARKS:
		dent(f,id,.47)
	plane.sync(f,DT,false)
	_check(f.mass == mass and plane.eye() == eye, "Massa e câmera preservadas")
	_check(plane.parts.wing_l.transform == wing, "Asa preservada")
	_check(f.fragments.is_empty(), "Sem desprendimento antecipado")
	_check(not plane.parts.break_engine.visible and not plane.parts.break_tail.visible, "Emendas fechadas")
	_check(plane.parts.prop.position.is_equal_approx(plane.rest.prop.origin +
			f.frame_offset(&"engine",plane.rest.prop.origin)), "Apoio da hélice")
	for lamp in [plane._night._beacon,plane._night._rear]:
		_check(lamp.node.position == lamp.rest + f.frame_offset(&"tail",lamp.rest),
				"Luz presa à cauda")
	_loaded()
	_seams()
	f.frame_flex.tail[8].x += .115
	f.frame_flex.engine[0].w += .021
	f.elevator = 1.
	f.rudder = -1.
	plane.sync(f,DT,true)
	_check(not plane._crew.visible, "Cabine sem o piloto externo")
	_loaded()
	_release()
	_reset()
	_physical_impact()
	_reset()
	for error in errors:
		push_error(error)
	print("Célula do PT-SDV | %d verificações | %d erros" % [checks, errors.size()])
	quit(0 if errors.is_empty() else 1)
