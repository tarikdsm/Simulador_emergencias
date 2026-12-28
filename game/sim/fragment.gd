# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Independent pieces are part of the fixed-step simulation and its checkpoints.
## After separation only the world acts on a piece. A piece never pushes the
## aircraft, other fragments, buildings or trees.

const Soil := preload("res://sim/soil.gd")
const Structure = preload("res://sim/structure.gd")
const Balance = preload("res://sim/mass_balance.gd")
const PIVOTS := {
	&"wing_l":Vector3(-2.910,.853,.084), &"wing_r":Vector3(2.910,.853,.084),
	&"gear_l":Vector3(-.401,-.287,.219), &"gear_r":Vector3(.401,-.287,.219),
	&"gear_n":Vector3(0.,-.287,-1.415), &"engine":Vector3(0.,-.024,-1.66),
	&"tail":Vector3(0.,.28,5.04), &"prop":Vector3(0.,0.,-2.3)
}


static func release(f, id: StringName, dt: float) -> Dictionary:
	var _local_centre := Vector3.ZERO
	var dry_centre: Vector3 = PIVOTS[id]
	var _probes := PackedVector3Array()
	var _radius := .08
	var _inertia := 1.
	var _drag := .012
	var sign_side := -1.0 if id == &"wing_l" or id == &"gear_l" else 1.0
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
			_drag = .039
		&"tail":
			_probes = PackedVector3Array([
				Vector3(0,-.36,-2.05),Vector3(0,-.021,-2.05),Vector3(0,-.05,.85),
				Vector3(-1.647,-.05,.09),Vector3(1.647,-.05,.09),
				Vector3(0,1.13,.29),Vector3(0,1.06,.54)
			])
			_radius = .083
			_inertia = .73
			_drag = .031
		&"engine":
			_probes = PackedVector3Array([Vector3(0.,-.037,-.255), Vector3(0.,-.065,.192)])
			_radius = .436
			_inertia = .13
			_drag = .0039
		&"prop":
			_probes = PackedVector3Array([Vector3(0.,.921,0.),Vector3(0.,-.921,0.),
					Vector3(0.,0.,-.119),Vector3(0.,0.,.04)])
			_radius = .061
			_drag = .023
		_:
			var nose := id == &"gear_n"
			var axle := Vector3(0.,-.798,.145) if nose else Vector3(sign_side*.869,-.76,.161)
			var shift: Vector4 = f.flex[id][0]
			var shift_xyz := Vector3(shift.x, shift.y, shift.z)
			dry_centre += axle * .77 + (shift_xyz * .77).limit_length(.16)
			axle += shift_xyz
			_radius = .16 if nose else .19
			_local_centre = axle * .77
			_probes = PackedVector3Array([-_local_centre,
					axle - _local_centre, axle - _local_centre + Vector3(0.,.05,.15)])
			_inertia = .101
			_drag = .018
	var pivot: Vector3 = PIVOTS[id]
	var frame_id := &"engine" if id==&"prop" else id
	var frame_piece: bool = f.frame_flex.has(frame_id)
	var mount_shift := Vector3.ZERO
	if frame_piece:
		# The visual shell deforms in the original GLB frame. Put the mass
		# centre and the support probes in the same frame before release.
		mount_shift = f.frame_offset(frame_id,pivot)
		if id == &"prop":
			# The blades follow the displaced shaft as a rigid spinning disc.
			pivot += mount_shift
			dry_centre += mount_shift.limit_length(.75)
		else:
			dry_centre += mount_shift.limit_length(.20 if id == &"engine" else .30)
			for i in _probes.size():
				_probes[i] += f.frame_offset(id,pivot+_probes[i])-mount_shift
			_local_centre = mount_shift
	var p := Balance.load_piece(f,id,dry_centre,_inertia)
	var arm: Vector3 = p.release_arm
	var rotation := Basis(Vector3.BACK,f.prop_angle) if id == &"prop" else Basis.IDENTITY
	# Recenter every probe and the visual pivot by the same vector. None
	# of their world positions moves when the mass centre changes.
	var offset := rotation.transposed() * (arm - pivot)
	var reach := 0.
	for i in _probes.size():
		_probes[i] -= offset - _local_centre
		reach = maxf(reach,_probes[i].length())
	var orientation: Basis = f.basis * rotation
	var spin: Vector3 = f.basis*f.omega
	var center: Vector3 = f.position + f.basis * arm
	var v: Vector3 = f.velocity + spin.cross(center-f.position)
	# Carry relative motion of the failing structure into the free body.
	# An upper bound prevents coarse structural probes from acting as a launcher.
	var relative := Vector3.ZERO
	if dt > 0. and f.flex.has(id):
		var displacement := Structure.offset(f.flex[id],arm)-Structure.offset(f._structure.previous[id],arm)
		relative = (displacement/dt).limit_length(8.)
	elif dt > 0. and frame_piece:
		var previous: Vector3 = f.frame_offset(frame_id,PIVOTS[id],true)
		relative = ((mount_shift-previous)/dt).limit_length(8.)
	if id == &"prop":
		spin -= orientation.z * (f.rpm * TAU / 60.)
	# Mutable values are scalars/vectors. The support probes stay immutable,
	# allowing safe sharing between snapshots of the same piece.
	p.merge({"position":center, "basis":orientation, "velocity":v + f.basis * relative, "spin":spin,
		"offset":offset, "probes":_probes, "radius":_radius, "reach":reach+_radius,
		"mode_velocity":relative, "drag":_drag, "rest_time":0., "sleeping":false,
		"controls":Vector4(f.flaps,f.aileron,f.elevator,f.rudder),
		"impacts":0, "last_kind":&"", "wet":false})
	return p


static func pose(piece: Dictionary) -> Transform3D:
	var basis: Basis = piece.basis
	return Transform3D(basis,piece.position-basis*piece.offset)


static func _impulse(piece: Dictionary, arm: Vector3, n: Vector3, restitution: float, grip: float,
		allowed_closing := 0.) -> void:
	# Effective mass at a rotating contact, using inertia per unit mass.
	var velocity: Vector3 = piece.velocity
	var spin: Vector3 = piece.spin
	var vn := (velocity+spin.cross(arm)).dot(n) + allowed_closing
	if vn>=0.: return
	var inv_i: Basis = piece.inv_tensor * piece.mass
	if piece.anisotropic:
		inv_i = piece.basis * inv_i * piece.basis.transposed()
	var torque := arm.cross(n)
	var dw := inv_i * torque
	var j := -(1.+restitution)*vn/(1.+torque.dot(dw))
	velocity += n*j
	spin += dw*j
	var skid := (velocity+spin.cross(arm)).slide(n)
	if skid.length_squared() > .000001:
		var direction := skid.normalized()
		var twist := arm.cross(direction)
		dw = inv_i * twist
		var friction := minf(j*grip,skid.length()/(1.+twist.dot(dw)))
		velocity -= direction*friction
		spin -= dw*friction
	piece.velocity=velocity
	piece.spin=spin


static func _on_top(hit: Dictionary, a: Vector3, b: Vector3, radius: float) -> bool:
	# Only an upward normal and a sphere reaching the top face qualify.
	# Never lift a buried probe or one moving beyond the roof edge.
	if a.y + radius < hit.position.y - .0001: return false
	var top: Vector4 = hit.top
	var p := Vector3(b.x - top.x, 0., b.z - top.y)
	if hit.yaw != 0.: p = p.rotated(Vector3.UP, -hit.yaw)
	return absf(p.x) <= top.z and absf(p.z) <= top.w


static func advance(piece: Dictionary, h: float, terrain, soil := {}, part := &"") -> void:
	if piece.sleeping or h<=0.: return
	# A spinning prop can sweep over half a turn in one game tick.
	# At .60 rad the deviation of the blade-tip arc from its chord is
	# .0412 m, below its .061 m probe radius. Use smaller wing intervals.
	var angle := .12 if piece.anisotropic else .60
	var count := clampi(ceili(piece.spin.length() * h / angle), 1, 16)
	for i in count:
		_advance(piece,h/count,terrain,soil,part)
		if piece.sleeping: break


static func _turn(piece: Dictionary, rotation: Basis, spin: Vector3, h: float) -> Basis:
	piece.spin = spin
	if spin.length_squared() <= .00001 or h == 0.:
		return rotation
	if not piece.anisotropic:
		return (Basis(spin.normalized(),spin.length()*h)*rotation).orthonormalized()
	var w0 := rotation.transposed() * spin
	var mid := Balance.midpoint(w0,piece.tensor,piece.inv_tensor,h)
	var end := (rotation * Basis(Balance.turn(mid,h))).orthonormalized()
	piece.spin = end * (w0 + (piece.inv_tensor * (piece.tensor * mid).cross(mid)) * h)
	return end


## A long wing can rest on several probes at once. Resolving only the
## deepest contact excites a perpetual rocking motion around the spar.
## At low speeds, project the remaining closing speeds over one tick.
static func _supports(piece: Dictionary, normal: Vector3, terrain, top: Dictionary, h: float) -> void:
	var probes: PackedVector3Array = piece.probes
	var centre: Vector3 = piece.position
	var skin: float = piece.radius
	for sample in probes:
		var r: Vector3 = piece.basis * sample
		var point := centre + r
		var clearance: float = point.y - skin - terrain.ground(point.x, point.z)
		if not top.is_empty() and _on_top(top, point, point, skin):
			clearance = minf(clearance,point.y - skin - top.position.y)
		var allowed := maxf(0., (clearance * normal.y - .002) / h)
		if (piece.velocity + piece.spin.cross(r)).dot(normal) < -allowed:
			_impulse(piece,r-normal*skin,normal,0.,.53,allowed)


static func _advance(piece: Dictionary, h: float, terrain, soil: Dictionary, part: StringName) -> void:
	var center: Vector3 = piece.position
	var rotation: Basis = piece.basis
	var probes: PackedVector3Array = piece.probes
	var radius: float = piece.radius
	var v: Vector3 = piece.velocity
	var w: Vector3 = piece.spin
	var air: Vector3 = terrain.wind(center)
	v.y -= 9.80665*h
	var slip := v-air
	v = air + slip/(1.+piece.drag*slip.length()*h)
	w *= exp(-.265*h)
	var dest := center+v*h
	var end := _turn(piece,rotation,w,h)
	piece.velocity = v
	var depth := 0.
	var lever := Vector3.ZERO
	var support: StringName = &""
	var side_impact := false
	var top := {}
	if terrain.may_hit(center,dest,piece.reach):
		var contact := {}
		var contact_probe := Vector3.ZERO
		var earliest := 2.
		var top_probe := Vector3.ZERO
		for sample in probes:
			var a := center+rotation*sample
			var b := dest+end*sample
			var hit: Dictionary = terrain.sweep(a,b,radius)
			if hit.is_empty(): continue
			# Treat a horizontal roof like terrain. Select the deepest probe,
			# including simultaneous supports, rather than bouncing off one
			# point and letting the opposite end of the fragment sink through.
			if hit.has("top") and _on_top(hit, a, b, radius):
				var overlap: float = hit.position.y + radius - b.y
				if overlap > depth:
					depth = overlap
					top = hit
					top_probe = sample
				continue
			if hit.t>=earliest or (b-a).dot(hit.normal)>=0.: continue
			contact = hit
			contact_probe = sample
			earliest = hit.t
		if not contact.is_empty():
			side_impact = true
			var n: Vector3 = contact.normal
			var at := center.lerp(dest,earliest)
			end = _turn(piece,rotation,w,h*earliest)
			piece.basis = end
			_impulse(piece,contact.position-at,n,.14,.55)
			# Continue both translation and rotation after the bounce. Keeping
			# one frozen at t=0 can trap a spinning wing at the foot of a wall.
			var remaining := h*(1.-earliest)
			dest = at + piece.velocity*remaining
			end = _turn(piece,end,piece.spin,remaining)
			var gap := n.dot(dest + end*contact_probe - contact.position) - radius
			dest += n * clampf(.002-gap,0.,.10)
			piece.impacts += 1
			piece.last_kind = contact.kind
		if not top.is_empty():
			lever = end * top_probe
			# Recheck the supporting probe after a simultaneous wall strike.
			if side_impact:
				var p := dest + lever
				depth = maxf(0., top.position.y + radius - p.y) \
						if _on_top(top, center + rotation * top_probe, p, radius) else 0.
			if depth > 0.: support = top.kind
	piece.basis = end
	piece.position = dest
	for sample in probes:
		var r := end*sample
		var p := dest+r
		var penetration: float = terrain.ground(p.x,p.z)+radius-p.y
		if penetration>depth:
			depth = penetration
			lever = r
			support = &""
	if depth<=0.:
		piece.rest_time = maxf(0.,piece.rest_time-h)
		return
	var point := dest+lever
	var kind: StringName = &"paved" if support != &"" else terrain.surface(point.x,point.z)
	var normal := Vector3.UP
	if kind != &"paved" and kind != &"water":
		var x: float = terrain.ground(point.x+.5,point.z)-terrain.ground(point.x-.5,point.z)
		var z: float = terrain.ground(point.x,point.z+.5)-terrain.ground(point.x,point.z-.5)
		normal = Vector3(-x,1.,-z).normalized()
	piece.position += normal*(depth*normal.y)
	var wet := kind==&"water"
	piece.wet = wet
	if part!=&"":
		if wet:
			Soil.wash(soil,part,h)
		elif kind==Soil.EARTH or kind==Soil.GRASS:
			var arm := lever-normal*radius
			var local: Vector3 = PIVOTS[part]+piece.offset+end.transposed()*arm
			var closing := maxf(0.,-(v+w.cross(arm)).dot(normal))
			var rub_speed := (v+w.cross(arm)).slide(normal).length()
			# Use the normal impact and the length rubbed across the ground.
			var dose := maxf(0.,closing-.25)**2/56.+maxf(0.,rub_speed-.3)*h/4.
			Soil.deposit(soil,part,local,kind,dose)
	if support != &"" and not side_impact:
		# Resting pressure is not another collision on every fixed tick.
		if piece.last_kind != support or (v + w.cross(lever)).y < -.5:
			piece.impacts += 1
		piece.last_kind = support
	_impulse(piece,lever-normal*radius,normal,0. if wet else .12,.31 if wet else .53)
	if not wet and piece.anisotropic and piece.velocity.length_squared()<4. and piece.spin.length_squared()<4.:
		_supports(piece,normal,terrain,top,h)
	var drag := exp((-6.2 if wet else -2.8)*h)
	var slide: Vector3 = piece.velocity.slide(normal)
	piece.velocity -= (1.-drag)*slide
	piece.spin *= exp((-7.5 if wet else -4.6)*h)
	if piece.velocity.length_squared()<.13 and piece.spin.length_squared()<.13:
		piece.rest_time += h
		if piece.rest_time>=.37:
			piece.sleeping = true
			piece.velocity = Vector3.ZERO
			piece.spin = Vector3.ZERO
	else:
		piece.rest_time = 0.
