# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Pose e integração visual do modelo independente do piloto.

const Trainer := preload("res://aircraft/trainer.gd")
const Crew := preload("res://aircraft/crew.gd")
const Occupant := preload("res://sim/occupant.gd")
const Flight := preload("res://sim/flight.gd")
const Bench := preload("res://tests/sim_env.gd")
const DT := 1. / 60.

var plane := Trainer.new()
var env := Bench.new()
var f := Flight.new(env)
var checks := 0
var failures := PackedStringArray()
var reach := 0.
var gap := INF
var head_room := 0.


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok and message not in failures:
		failures.append(message)


func _arm(arm: Crew.Arm, expected: Vector3, body: Transform3D) -> void:
	var wrist := arm.hand.transform * arm.wrist.position
	var upper_end := arm.upper.transform * (arm._upper_dir * arm._a)
	var lower_end := arm.lower.transform * (arm._lower_dir * arm._b)
	var name := arm.hand.name
	_check(arm.hand.position.distance_to(expected) < .0001, "Empunhadura " + name)
	_check(arm.upper.position.distance_to(body * arm.shoulder) < .0001, "Ombro " + name)
	_check(arm.lower.position.distance_to(upper_end) < .0001, "Cotovelo " + name)
	_check(wrist.distance_to(lower_end) < .0001, "Pulso " + name)
	_check(arm.upper.basis.is_finite() and arm.lower.basis.is_finite(), "Base " + name)
	var length := arm.upper.position.distance_to(upper_end) + arm.lower.position.distance_to(lower_end)
	reach = maxf(reach, length / (arm._a + arm._b))
	_check(arm.lower.position.x > -.47, "Cotovelo atravessa a porta " + name)


func _clearance(c: Crew, pants: Array) -> void:
	# Approximate the forearm as a tapered capsule. The trouser vertices
	# have the original UV weights imported from the GLB.
	var controls: Vector3 = c._fabric.get_shader_parameter(&"controls")
	var vertices: PackedVector3Array = pants[Mesh.ARRAY_VERTEX]
	var weights: PackedVector2Array = pants[Mesh.ARRAY_TEX_UV]
	var elbow := c._left.lower.position
	var delta := c._left.hand.transform * c._left.wrist.position - elbow
	var inverse := 1. / delta.length_squared()
	for i in vertices.size():
		var q := vertices[i]
		if q.x >= -.238 or q.z < -.55 or q.z > -.16:
			continue
		var w := weights[i]
		q += Vector3(0., minf(0., w.x) * controls.x, w.y * controls.z)
		var alpha := clampf((q - elbow).dot(delta) * inverse, 0., 1.)
		var distance := q.distance_to(elbow + alpha * delta)
		gap = minf(distance - lerpf(.036,.025,alpha), gap)


func _check_views(c: Crew) -> void:
	var eye := plane.eye()
	for cockpit in [true,false,true,false]:
		plane.sync(f,DT,cockpit)
		_check(c.visible != cockpit, "Visibilidade após troca de câmera")
		for mesh: MeshInstance3D in c.find_children("*","MeshInstance3D",true,false):
			_check(mesh.is_visible_in_tree() != cockpit, "Visibilidade " + mesh.name)
		_check(eye.is_equal_approx(plane.eye()), "A câmera mudou ao ocultar o piloto")
	_check(c.find_children("*","CollisionObject3D",true,false).is_empty(), "Colisor do piloto")
	_check(not plane.parts.has(&"portrait"), "Mistura com o GLB da aeronave")


func _check_slump(c: Crew, pants: Array) -> void:
	var o := f.occupant
	f.time_s = 50.
	o._pass_out(50.,Occupant.Cause.LOAD)
	_check(Crew._slump(o,50.)==0. and is_equal_approx(Crew._slump(o,50.26),.5),"Transição de consciência")
	for a in range(-10,11):
		for e in [-1.,0.,1.]:
			f.time_s += 1.
			f.aileron = .1*a
			f.elevator = e
			plane.sync(f,1.,false)
			var body := Transform3D(c._torso.basis,c._torso.position-c._torso.basis*c._hip)
			_arm(c._left, plane.parts.yoke_l.transform * Vector3(-.152,.039,.008),body)
			_arm(c._right, plane.parts.throttle.transform * Vector3(0.,0.,.042),body)
			_check(c._head.rotation.x<-.36 and body*c._neck==c._head.position,"Cabeça apoiada sem soltar a articulação")
			if a<=0: _clearance(c,pants)
	o._response(f.time_s,8.)
	_check(Crew._slump(o,f.time_s)==1. and Crew._slump(o,f.time_s+1.2)==0.,"Recuperação gradual")
	f.time_s += 3.
	o._die(f.time_s,Occupant.Cause.IMPACT)
	_check(Crew._slump(o,f.time_s)==0.,"Novo impacto depois da recuperação")
	f.time_s += 1.
	plane.sync(f,1.,false)
	var end := c._head.transform
	f.time_s += 4.
	f.bank_deg = -65.
	plane.sync(f,1.,false)
	_check(c._head.transform.is_equal_approx(end),"Sem olhar ou respiração após a morte")


func _run() -> void:
	root.add_child(plane)
	plane.environment = env
	f.reset(Vector3(4381.,288.,-7432.),83.,315.)
	plane.global_transform = Transform3D(f.basis,f.position)
	var c := plane._crew
	var mass := f.mass
	var fuel := f.fuel_l
	var position := f.position
	var velocity := f.velocity
	_check_views(c)
	var legs: MeshInstance3D = c.get_node("Aviador/trousers")
	var pants := legs.mesh.surface_get_arrays(0)
	var head: MeshInstance3D = c._head
	var points: PackedVector3Array = head.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var step := 0
	for aileron in range(-20,21):
		for elevator in [-1.,0.,1.]:
			for power in [0.,.35,1.]:
				f.aileron = aileron * .05
				f.elevator = elevator
				f.throttle = power
				f.rudder = sin(step)
				f.time_s = step * .131
				f.bank_deg = aileron * 2.6
				f.load_g = 1. + 1.8 * sin(step * .408)
				step += 1
				plane.sync(f,.131,false)
				var shift := c._torso.position - c._torso.basis * c._hip
				var body := Transform3D(c._torso.basis, shift)
				var yoke: Transform3D = plane.parts.yoke_l.transform
				var throttle: Transform3D = plane.parts.throttle.transform
				_arm(c._left, yoke * Vector3(-.152,.039,.008), body)
				_arm(c._right, throttle * Vector3(0.,0.,.042), body)
				_check(body * c._neck == c._head.position, "Articulação do pescoço")
				for p in points:
					if p.y < .195:
						continue
					var ws := head.transform * p
					head_room = maxf(head_room,ws.y)
				if aileron <= 0:
					_clearance(c,pants)
	_check_slump(c,pants)
	_check(head_room < .698,"Altura máxima do headset")
	_check(reach < 1.087,"Estiramento dos braços")
	_check(gap >= 0.,"Interseção do antebraço com a coxa")
	_check(mass == f.mass and fuel == f.fuel_l, "Massa ou combustível alterado")
	_check(position == f.position and velocity == f.velocity, "Estado dinâmico alterado")
	plane.reset()
	_check(c._motion.is_zero_approx() and c._torso.position == c._hip,"Reinicialização")
	for msg in failures:
		push_error(msg)
	print("Piloto | %d poses | %d verificações | %d erros | alcance %.3f | folga %.1f mm | topo %.1f mm"
			% [step,checks,failures.size(),reach,1000.*gap,1000.*head_room])
	quit(0 if failures.is_empty() else 1)
