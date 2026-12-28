# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Last fraction of the dark flight. Prepare one intersecting trajectory, then
## let gravity, drag, wind and relative motion decide whether it actually hits.

const Flight := preload("res://sim/flight.gd")
const Structure := preload("res://sim/structure.gd")
const Aero := preload("res://sim/aero.gd")
const DENSITY := 3450.
const DRAG := .68
const MASS := 5.
const PRESET := {"mass":MASS,"span_cm":0,"chord_cm":0}
const BOUNDS := {"mass":[.2,8.],"span_cm":[-25,25],"chord_cm":[-5,5]}
const LEAD := .350
enum { READY, FALLING, THROUGH, MISSED, LANDED }
var phase := READY
var mass := 0.
var radius := 0.
var started_s := -1.
var collision_s := -1.
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var previous := Vector3.ZERO
var previous_local := Vector3.ZERO
var hole_centre := Vector3.ZERO
var contact := Vector3.ZERO
var contact_basis := Basis.IDENTITY
var wing_velocity := Vector3.ZERO
var strike_velocity := Vector3.ZERO
var wind := Vector3.ZERO
var energy_j := 0.
var spent_j := 0.
var impulse_ns := 0.
var diameter := 0.
var _a_by_m := 0.


static func valid_preset(value: Variant) -> bool:
	if not value is Dictionary or value.size()!=BOUNDS.size(): return false
	for key in BOUNDS:
		var n = value.get(key)
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n): return false
		if n<BOUNDS[key][0] or n>BOUNDS[key][1]: return false
		if key!="mass" and int(n)!=n: return false
	return true


static func aim_shift(preset: Dictionary) -> Vector3:
	return Vector3(-preset.span_cm*.01,0.,preset.chord_cm*.01)


func reset() -> void:
	phase = READY
	mass = 0.
	radius = 0.
	started_s = -1.
	collision_s = -1.
	position = Vector3.ZERO
	velocity = Vector3.ZERO
	previous = Vector3.ZERO
	previous_local = Vector3.ZERO
	hole_centre = Vector3.ZERO
	contact = Vector3.ZERO
	contact_basis = Basis.IDENTITY
	wing_velocity = Vector3.ZERO
	strike_velocity = Vector3.ZERO
	wind = Vector3.ZERO
	energy_j = 0.
	spent_j = 0.
	impulse_ns = 0.
	diameter = 0.
	_a_by_m = 0.


func launch(f: Flight, kg := MASS, offset := Vector3.ZERO) -> bool:
	if phase!=READY or f.detached.wing_l or f.crashed or not is_finite(kg) or kg<=0.:
		return false
	mass = kg
	radius = pow(3.*kg/(4.*PI*DENSITY),1./3.)
	_a_by_m = .5*DRAG*PI*radius*radius/kg
	started_s = f.time_s
	var target := Flight.METEOR_CENTER+offset
	target += Structure.offset(f.flex.wing_l,target)
	var turn := f.omega.length()
	var aim := f.basis
	if turn>.0001: aim *= Basis(f.omega/turn,turn*LEAD)
	var predicted := f.position+f.velocity*LEAD + aim*target
	if not f.on_ground and not f.in_water:
		var acceleration := f.basis*f._aero.force/f.mass + Vector3.DOWN*Aero.G
		predicted += .5*LEAD*LEAD*acceleration.limit_length(32.)
	# Terminal speed at half-height of the short observed path. No steering
	# or reading the target's future inputs once the trajectory has been set.
	var terminal := sqrt(Aero.G/(_a_by_m*f.rho))
	var rho := Aero.density(f.elevation+predicted.y+terminal*LEAD*.5)
	velocity = f.env.wind(predicted)+Vector3.DOWN*sqrt(Aero.G/(_a_by_m*rho))
	position = predicted-velocity*LEAD
	previous = position
	previous_local = _local(f)
	phase = FALLING
	return true


func _local(f: Flight) -> Vector3:
	var p := f.basis.transposed()*(position-f.position)
	# Invert the local mapping of the bent wing by two fixed point updates.
	var local := p-Structure.offset(f.flex.wing_l,p)
	return p-Structure.offset(f.flex.wing_l,local)


func _height(p: Vector3) -> float:
	return p.y-Flight.METEOR_CENTER.y+.012*(p.x-Flight.METEOR_CENTER.x)


func step(f: Flight,dt: float) -> void:
	if phase==READY or phase==LANDED or f.time_s<=started_s: return
	previous = position
	var air: Vector3 = velocity-f.env.wind(position)
	var drag := _a_by_m*Aero.density(f.elevation+position.y)*air.length()
	var acceleration := Vector3.DOWN*Aero.G - drag*air
	position += (velocity+.5*dt*acceleration)*dt
	velocity += acceleration*dt
	if phase==FALLING:
		var current := _local(f)
		var a := _height(previous_local)
		var b := _height(current)
		if a*b<=0. and absf(a-b)>.00001:
			var fraction := clampf(a/(a-b),0.,1.)
			var p := previous_local.lerp(current,fraction)
			phase = MISSED
			if not f.detached.wing_l and p.x<-.58 and p.x>-5.45 and p.z>-.52 and p.z<.73:
				_hit(f,p,fraction,dt)
		elif f.time_s > started_s+2.*LEAD: phase = MISSED
		previous_local = current
	if position.y <= f.env.ground(position.x,position.z)+radius or f.time_s-started_s>9.:
		phase = LANDED


func _hit(f: Flight,p: Vector3,fraction: float,dt: float) -> void:
	var shift := Structure.offset(f.flex.wing_l,p)
	var prior := Structure.offset(f._structure.previous.wing_l,p)
	wing_velocity = f.velocity+f.basis*(f.omega.cross(p+shift)+(shift-prior)/dt)
	strike_velocity = velocity
	contact = previous.lerp(position,fraction)
	contact_basis = f.basis
	wind = f.env.wind(contact)
	var rel := f.basis.transposed()*(velocity-wing_velocity)
	var result := f.meteor_hit(p,rel,mass,radius)
	if result.is_empty():
		# Outside the measured bay, fall back to the existing damage zones.
		# No circular opening through a spar or hinged control is implied.
		var j := mass*minf(28.,absf(rel.y)*.31)
		var n := Vector3.UP*signf(rel.y)
		var impulse := n*j
		energy_j = .5*mass*rel.length_squared()
		impulse_ns = j
		var lever: Vector3 = (p-f.cg_local).cross(n)
		spent_j = maxf(0.,j*(absf(rel.y)-.5*j*(1./mass+1./f.mass+lever.dot(f.inverse_moment(lever)))))
		f.apply_local_impulse(p, impulse)
		f._structure.impact(&"wing_l",p,n,spent_j,j)
		f.impact_external(&"wing_l",contact,clampf(spent_j/34000.,.01,1.),&"meteor")
		velocity -= f.basis*impulse/mass
	else:
		energy_j = result.energy_j
		spent_j = result.spent_j
		impulse_ns = result.impulse_ns
		velocity = wing_velocity + f.basis*result.residual_local
		diameter = 2.*result.radius
	hole_centre = p
	collision_s = f.time_s
	position = contact+velocity*((1.-fraction)*dt)
	phase = THROUGH
