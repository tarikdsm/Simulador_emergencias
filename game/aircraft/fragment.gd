# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Fragmento visual autônomo. A simulação de voo já retirou a massa e o
## contato desta peça, portanto o destroço nunca devolve forças ao avião.

const Flight := preload("res://sim/flight.gd")
const MAX_DT := 1.0 / 90.0
var _part: Node3D
var _centre := Vector3.ZERO
var _local_centre := Vector3.ZERO
var _basis := Basis.IDENTITY
var _velocity := Vector3.ZERO
var _spin := Vector3.ZERO
var _probes := PackedVector3Array()
var _radius := .08
var _inertia := 1.0
var _drag := .012
var _rest_time := 0.0
var _sleeping := false


func _init(id: StringName, node: Node3D, f: Flight) -> void:
	_part = node
	var pose := node.global_transform
	node.top_level = true
	node.global_transform = pose
	var sign_side := -1.0 if id == &"wing_l" or id == &"gear_l" else 1.0
	var kick := Vector3.ZERO
	var spin := Vector3.ZERO
	match id:
		&"wing_l", &"wing_r":
			_probes = PackedVector3Array([
				Vector3(-2.43 * sign_side, -.06, -.623),
				Vector3(-2.43 * sign_side, -.07, .805),
				Vector3(.09 * sign_side, -.02, -.54),
				Vector3(.09 * sign_side, -.02, .77),
				Vector3(2.49 * sign_side, .07, -.431),
				Vector3(2.49 * sign_side, .07, .57),
				Vector3(-2.38 * sign_side, -1.19, -.606),
			])
			# Freeze the tips and spar probes at the shape of the torn wing.
			var curve: PackedVector4Array = f.flex[id]
			for i in _probes.size():
				var q := _probes[i]
				var x := absf(2.91 * sign_side + q.x)
				var t := clampf((x - .5) / 1.25, 0., 4.)
				var k := mini(3, floori(t))
				var bend := curve[k].lerp(curve[k+1], t-k)
				var spar := Vector3(q.x, .778 + .029 * (x-.46) - .853, -.004)
				_probes[i] = spar + (q-spar).rotated(Vector3.RIGHT, bend.w) + Vector3(bend.x,bend.y,bend.z)
			_radius = .091
			_inertia = 1.44
			_drag = .039
			kick = Vector3(sign_side * 2.8, 1.5, 2.1)
			spin = Vector3(.5, sign_side * 1.55, sign_side * 2.78)
		&"tail":
			_probes = PackedVector3Array([
				Vector3(0,-.36,-2.05),Vector3(0,-.021,-2.05),Vector3(0,-.05,.85),
				Vector3(-1.647,-.05,.09),Vector3(1.647,-.05,.09),
				Vector3(0,1.13,.29),Vector3(0,1.06,.54)
			])
			_radius = .083
			_inertia = .73
			_drag = .031
			kick = Vector3(.17, 1.53, 3.6)
			spin = Vector3(3.3,-1.8,.7)
		&"engine":
			_probes = PackedVector3Array([Vector3(0.,-.037,-.255), Vector3(0.,-.065,.192)])
			_radius = .436
			_inertia = .13
			_drag = .0039
			kick = Vector3(.67, .4, -2.1)
			spin = Vector3(-1.67,.16,-.9)
		&"prop":
			_probes = PackedVector3Array([Vector3(0.,.921,0.),Vector3(0.,-.921,0.),
					Vector3(0.,0.,-.119),Vector3(0.,0.,.04)])
			_radius = .061
			_inertia = .221
			_drag = .023
			kick = Vector3(1.52,.65,-2.5)
			spin = Vector3(-3.5, 2., -clampf(f.rpm * .105, 4., 43.))
		_:
			var nose := id == &"gear_n"
			var axle := Vector3(0.,-.798,.145) if nose else Vector3(sign_side*.869,-.76,.161)
			var shift: Vector4 = f.flex[id][0]
			axle += Vector3(shift.x, shift.y, shift.z)
			_radius = .16 if nose else .19
			_local_centre = axle * .77
			_probes = PackedVector3Array([-_local_centre,
					axle - _local_centre, axle - _local_centre + Vector3(0.,.05,.15)])
			_inertia = .101
			_drag = .018
			kick = Vector3(.31 if nose else sign_side*2.31, .62, 2.1)
			spin = Vector3(3.72, .54, sign_side*4.8)
	_basis = pose.basis.orthonormalized()
	_centre = pose * _local_centre
	_velocity = f.velocity + (f.basis * f.omega).cross(_centre - f.position) + f.basis * kick
	_spin = f.basis * (f.omega + spin)


func advance(dt: float, terrain) -> void:
	if _sleeping or dt <= 0.0:
		return
	var left := minf(dt, .25)
	while left > 0.000001:
		var h := minf(left, MAX_DT)
		_step(h, terrain)
		left -= h
	_part.global_transform = Transform3D(_basis, _centre - _basis * _local_centre)


func _step(h: float, terrain) -> void:
	_velocity.y -= 9.80665 * h
	_velocity *= 1. / (1. + _drag * _velocity.length() * h)
	_spin *= exp(-.265 * h)
	_centre += _velocity * h
	if _spin.length_squared() > .00001:
		_basis = (Basis(_spin.normalized(), _spin.length() * h) * _basis).orthonormalized()
	var deepest := 0.
	var lever := Vector3.ZERO
	for point in _probes:
		var arm := _basis * point
		var p := _centre + arm
		var ground: float = terrain.ground(p.x, p.z) if terrain else 0.
		var depth: float = ground + _radius - p.y
		if depth > deepest:
			lever = arm
			deepest = depth
	if deepest <= 0.:
		_rest_time = maxf(0.,_rest_time - h)
		return
	_centre.y += deepest
	# Resolve the normal impulse at the lowest support, then damp the skid.
	var normal_speed := (_velocity + _spin.cross(lever)).y
	var twist := lever.cross(Vector3.UP)
	if normal_speed < 0.:
		var j := -1.16 * normal_speed / (1. + twist.length_squared() / _inertia)
		_velocity.y += j
		_spin += twist * (j / _inertia)
	var slide := exp(-4.65*h)
	_velocity.x *= slide
	_velocity.z *= slide
	_spin *= exp(-4.4*h)
	if _velocity.length_squared() < .13 and _spin.length_squared() < .13:
		_rest_time += h
		if _rest_time >= .37:
			_sleeping = true
	else:
		_rest_time = 0.
