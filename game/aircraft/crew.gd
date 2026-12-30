# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Ocupante visual. A pose é calculada no referencial do CG, em metros.
## A única entrada são os comandos já animados e a leitura do estado de voo.

const Flight := preload("res://sim/flight.gd")
const Occupant := preload("res://sim/occupant.gd")
const MODEL := preload("res://art/plane/pilot.glb")

var _torso: Node3D
var _head: Node3D
var _hip: Vector3
var _neck: Vector3
var _motion := Vector3.ZERO
var _left: Arm
var _right: Arm
var _fabric := ShaderMaterial.new()
var _pedal_l: Node3D
var _pedal_r: Node3D
var _panel := Transform3D.IDENTITY
var _pedal_travel := 0.


class Arm:
	var upper: Node3D
	var lower: Node3D
	var hand: Node3D
	var wrist: Node3D
	var anchor: Vector3
	var shoulder: Vector3
	var hint: Vector3
	var _upper_dir: Vector3
	var _lower_dir: Vector3
	var _a: float
	var _b: float
	var _control: Node3D
	var _left: bool

	func _init(model: Node3D, control: Node3D, side: String) -> void:
		upper = model.get_node("arm_" + side)
		lower = model.get_node("forearm_" + side)
		hand = model.get_node("hand_" + side)
		wrist = hand.get_node("wrist_" + side)
		_control = control
		_left = side == "l"
		# The neutral yoke and throttle are expressed in the same GLB
		# frame as the companion model. Never subtract world coordinates.
		anchor = control.transform.affine_inverse() * hand.position
		shoulder = upper.position
		var arm := lower.position - shoulder
		var forearm := hand.transform * wrist.position - lower.position
		_a = arm.length()
		_b = forearm.length()
		_upper_dir = arm / _a
		_lower_dir = forearm / _b
		hint = Vector3(-.04 if side == "l" else .27, -1., .31)

	func _segment(start: Vector3, end: Vector3, rest: Vector3, ratio: float) -> Transform3D:
		# Scale only the axis of the limb, keeping wrist and sleeve girths.
		var direction := (end - start).normalized()
		# Preserve the tiny rotations near the rest pose. The imported
		# arm and target never point in opposite directions in the cabin.
		var axis := rest.cross(direction)
		var q := Quaternion(axis.x, axis.y, axis.z, 1. + rest.dot(direction))
		var basis := Basis(q.normalized())
		if ratio > 1.00001:
			var shift := rest * (ratio - 1.)
			basis *= Basis(Vector3.RIGHT + rest * shift.x, Vector3.UP + rest * shift.y,
					Vector3.BACK + rest * shift.z)
		return Transform3D(basis, start)

	func pose(body: Transform3D, panel := Transform3D.IDENTITY) -> void:
		var joint := body * shoulder
		hand.transform = Transform3D(_control.basis, _control.transform * anchor)
		if panel != Transform3D.IDENTITY:
			# A mão acompanha a pega sem herdar o esmagamento do painel.
			hand.transform = Transform3D(panel.basis.orthonormalized() * hand.basis,
					panel * hand.position)
		if _left:
			# Allow the palm to pivot on the grip as it rolls towards
			# the knee, rather than forcing the wrist down with the yoke.
			var tilt := smoothstep(.21, 1.37, _control.rotation.z)
			hand.rotate_object_local(Vector3.UP, .747 * tilt)
			hint.x = -.079 - .35 * tilt
		var target := hand.transform * wrist.position
		var d := joint.distance_to(target)
		var direction := (target - joint) / d
		# Two-link IK with a soft reach limit. Retain a small bend even
		# when the pilot pushes away against the full aileron stop.
		var span := d / (_a + _b)
		var ratio := 1. + smoothstep(.961, 1.018, span) * maxf(0., span - .963)
		var along := (ratio * ratio * (_a * _a - _b * _b) + d * d) / (2. * d)
		var bend := sqrt(maxf(0., _a * _a * ratio * ratio - along * along))
		var elbow := joint + direction * along + hint.slide(direction).normalized() * bend
		upper.transform = _segment(joint, elbow, _upper_dir, ratio)
		lower.transform = _segment(elbow, target, _lower_dir, ratio)


func install(parts: Dictionary) -> void:
	name = "Crew"
	var model: Node3D = MODEL.instantiate()
	add_child(model)
	_torso = model.get_node("uniform")
	_head = model.get_node("portrait")
	_hip = _torso.position
	_neck = _head.position
	_left = Arm.new(model, parts.yoke_l, "l")
	_right = Arm.new(model, parts.throttle, "r")
	_pedal_l = parts.pedal_l_l
	_pedal_r = parts.pedal_l_r
	_fabric.shader = preload("res://aircraft/crew.gdshader")
	_fabric.set_shader_parameter(&"weave", preload("res://art/plane/grain.png"))
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		node.visibility_range_end = 125.
		for i in node.mesh.get_surface_count():
			if node.mesh.surface_get_material(i).resource_name == "Twil":
				node.set_surface_override_material(i, _fabric)
		# The uniform is inside the opaque fuselage. Disable shadow maps
		# for the occupant, particularly the fine wire frames and headset.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func reset() -> void:
	_motion = Vector3.ZERO
	if _torso:
		_torso.transform = Transform3D(Basis.IDENTITY, _hip)
		_head.transform = Transform3D(Basis.IDENTITY, _neck)
		_left.pose(Transform3D.IDENTITY)
		_right.pose(Transform3D.IDENTITY)
		_footrests(Transform3D.IDENTITY)
		_fabric.set_shader_parameter(&"controls", Vector3.ZERO)


func _footrests(panel: Transform3D) -> void:
	if _panel == panel and (panel == Transform3D.IDENTITY or _pedal_l.position.z == _pedal_travel):
		return
	_panel = panel
	_pedal_travel = _pedal_l.position.z
	_fabric.set_shader_parameter(&"foot_l", panel * _pedal_l.position - _pedal_l.position)
	_fabric.set_shader_parameter(&"foot_r", panel * _pedal_r.position - _pedal_r.position)


## A transição usa o relógio gravado. Saltar direto para um instante da
## caixa-preta produz a mesma inclinação que reproduzir a sequência.
static func _slump(o: Occupant, t: float) -> float:
	if o.state==Occupant.State.UNCONSCIOUS: return smoothstep(0.,.52,t-o.last_loss_s)
	var dead := o.state==Occupant.State.DEAD
	if o.blackout_count>0:
		for i in o.history.size():
			var e := o.history[-1-i]
			if int(e.y)==Occupant.Event.AWAKE:
				if not dead: return 1.-smoothstep(0.,1.1,t-e.x)
				break
			if int(e.y)==Occupant.Event.LOST: return smoothstep(0.,.52,t-o.last_loss_s)
	return smoothstep(0.,.52,t-o.death_s) if dead else 0.


func sync(f: Flight, dt: float, cockpit: bool, panel := Transform3D.IDENTITY) -> void:
	if visible == cockpit:
		visible = not cockpit
	if cockpit:
		return
	var t := f.time_s
	var relaxed := _slump(f.occupant,t)
	var target := Vector3(clampf(f.load_g - 1., -.8, 1.8), clampf(f.bank_deg / 42., -1., 1.), f.aileron)
	_motion = _motion.lerp(target, 1. - exp(-6.2 * dt))
	var turn := _motion.y * .69 + _motion.z * .31
	var breath := sin(t * 1.53)
	if f.occupant.state==Occupant.State.DEAD: breath *= 1.-smoothstep(0.,.52,t-f.occupant.death_s)
	var lean := Vector3(-.017 + .004 * breath - .009 * _motion.x, -.018, -.018 * turn)
	if relaxed>0.: lean = lean.lerp(Vector3(-.092,-.021,-.026),relaxed)
	var movement := Basis.from_euler(lean)
	var rise := _hip + Vector3.UP * (breath * .0017 - lerpf(.003 * _motion.x,.007,relaxed))
	var body := Transform3D(movement, rise - movement * _hip)
	_torso.transform = Transform3D(movement, rise)
	var glance := smoothstep(.82, 1., sin(t * .61 - .8))
	var gaze := Vector3(-.014 - glance * .115 - _motion.x * .027,
			-.18 * turn + sin(t * .77) * .058 + sin(t * 1.21) * .027 - glance * .084,
			.076 * _motion.y + .013 * sin(.48 * t))
	if relaxed>0.: gaze = gaze.lerp(Vector3(-.364,-.042,-.081),relaxed)
	_head.transform = Transform3D(movement * Basis.from_euler(gaze), body * _neck)
	_left.pose(body, panel)
	_right.pose(body, panel)
	_footrests(panel)
	var travel := .105 * smoothstep(.02, .75, absf(f.aileron))
	var offset := travel * (.66 + .34 * smoothstep(-1., 1., f.elevator))
	_fabric.set_shader_parameter(&"controls", Vector3(offset if f.aileron < 0 else 0.,
			offset if f.aileron > 0 else 0., .044 * f.rudder))
