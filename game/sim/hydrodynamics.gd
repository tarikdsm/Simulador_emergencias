# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Cargas distribuídas na entrada em água calma. O objeto só contém
## temporários recalculados em solve(). Ver docs/amerissagem.md.

const Structure := preload("res://sim/structure.gd")
const Perforation := preload("res://sim/perforation.gd")
const RHO := 1000.0
const G := 9.80665

# Peça, centro, semieixos, volume, área de arrasto, amortecimento horizontal
# e vertical, coeficiente de impacto vertical, inclinação e área de planeio.
const HULL := [
	[&"fuselage", Vector3(-0.40, 0.13, -0.60), Vector3(0.26, 0.66, 0.62), 0.95, 0.013, 105.0, 2100.0, 500.0, 0.090, 0.075],
	[&"fuselage", Vector3(0.40, 0.13, -0.60), Vector3(0.26, 0.66, 0.62), 0.95, 0.013, 105.0, 2100.0, 500.0, 0.090, 0.075],
	[&"fuselage", Vector3(-0.40, 0.13, 0.60), Vector3(0.26, 0.66, 0.62), 0.95, 0.013, 105.0, 2100.0, 500.0, 0.010, 0.075],
	[&"fuselage", Vector3(0.40, 0.13, 0.60), Vector3(0.26, 0.66, 0.62), 0.95, 0.013, 105.0, 2100.0, 500.0, 0.010, 0.075],
	[&"engine", Vector3(0, 0.04, -1.58), Vector3(0.46, 0.46, 0.56), 0.61, 0.021, 100.0, 1900.0, 650.0, 0.25, 0.25],
	[&"fuselage", Vector3(0, 0.175, 1.71), Vector3(0.44, 0.53, 0.62), 0.85, 0.011, 75.0, 1500.0, 400.0, 0.0, 0.0],
	[&"tail", Vector3(0, 0.22, 3.65), Vector3(0.32, 0.30, 1.20), 0.28, 0.003, 40.0, 650.0, 210.0, 0.0, 0.0],
]
const AXLES := [Vector3(-1.27, -1.047, 0.38), Vector3(1.27, -1.047, 0.38), Vector3(0, -1.085, -1.27)]
const WING := [Vector3(2.10, 0.88, 0.0), Vector3(3.75, 0.91, 0.04), Vector3(5.25, 0.92, 0.08)]
const CABIN_COUNT := 4
const LEFT_WING := 3
const RIGHT_WING := 6
const NOSE_SLOT := 9
const TAIL_SLOT := 10

# Grandezas no corpo. O empuxo hidrostático é calculado separadamente
# das cargas que dissipam energia durante o avanço e a entrada na água.
var force := Vector3.ZERO
var moment := Vector3.ZERO
var cabin_weight := 0.0
var entry := Vector3.ZERO
var _up := Vector3.ZERO
var _speed := Vector3.ZERO
var _float_force := Vector3.ZERO
var _float_moment := Vector3.ZERO
var _loads := PackedVector3Array()
var _arms := PackedVector3Array()
var _volume := PackedFloat32Array()
var water_arm := Vector3.ZERO
var _intake := 0.0


func _init() -> void:
	_loads.resize(TAIL_SLOT + 1)
	_arms.resize(TAIL_SLOT + 1)
	_volume.resize(TAIL_SLOT + 1)


## Atualizar antes da massa do corpo, inclusive ao retirar a asa da água.
## O único estado persistente é o volume em Flight, em litros.
func exchange(f, dt: float) -> void:
	_intake = 0.0
	if f.detached[&"wing_l"]:
		f.hole_water_l = 0.0
		return
	if f.hole_water_l == 0.0 and (f.surface != &"water" or f.agl_m > 6.0 + f._structure.reach):
		return
	var cut: Vector4 = f.perforation
	var centre := Vector3(cut.x, cut.y, cut.z)
	water_arm = centre + Structure.offset(f.flex[&"wing_l"], centre)
	var up: Vector3 = f.basis.transposed() * Vector3.UP
	var face := clampf(absf(Perforation.normal(f, centre).dot(up)), 0.0, 1.0)
	var height := 0.15086 * face + 2.0 * cut.w * sqrt(1.0 - face * face)
	var depth: float = 0.5 * height - f.agl_m - water_arm.dot(up)
	if depth < 0.0 or f.surface != &"water" or not _water_at(f, water_arm, depth):
		depth = 0.0
	var wet := clampf(depth / height, 0.0, 1.0)
	var old: float = f.hole_water_l
	var head := depth - height * old / Perforation.BAY_L
	var area := PI * cut.w * cut.w * (sqrt(wet) if head > 0.0 else 1.0)
	var flow := 0.61 * area * sqrt(2.0 * G * absf(head))
	f.hole_water_l = move_toward(old, wet * Perforation.BAY_L, dt * 1000.0 * flow)
	_intake = maxf(0.0, f.hole_water_l - old) / dt


func _water_at(f, r: Vector3, draft: float) -> bool:
	if draft <= 0.0:
		return false
	var p: Vector3 = f.position + f.basis * r
	return f.env.surface(p.x, p.z) == &"water"


func _pressure(f, slot: int, r: Vector3, fraction: float, volume: float, area: float,
		horizontal: float, vertical: float, slam: float, slope := 0.0, plane := 0.0) -> void:
	var displaced := _up * (RHO * G * volume * fraction)
	_float_force += displaced
	_float_moment += r.cross(displaced)
	var v: Vector3 = _speed + f.omega.cross(r)
	var vn := v.dot(_up)
	var tangent := v - _up * vn
	var resistance := -tangent * (0.5 * RHO * area * tangent.length() + horizontal)
	resistance -= _up * (vertical + slam * maxf(0.0, -vn)) * vn
	if plane > 0.0:
		var normal := Vector3(0.0, 1.0, slope).normalized()
		var face := smoothstep(0.0, 0.30, normal.dot(_up))
		var incidence := maxf(0.0, -v.dot(normal))
		resistance += normal * (0.5 * RHO * plane * face * incidence * incidence)
	# A resistência atinge o valor integral antes de a seção toda afundar.
	resistance *= minf(1.0, 4.0 * fraction)
	force += resistance
	moment += r.cross(resistance)
	if slot >= 0:
		_arms[slot] = r
		_loads[slot] = resistance
		_volume[slot] = volume * fraction


func _hull(f) -> void:
	for i in HULL.size():
		var section: Array = HULL[i]
		var part: StringName = section[0]
		if f.detached[part]:
			continue
		var center: Vector3 = section[1]
		if f._frame.active:
			center += f.frame_offset(part, center)
		var radius: float = (_up * section[2]).length()
		var draft: float = radius - f.agl_m - center.dot(_up)
		if not _water_at(f, center, draft):
			continue
		var fraction := minf(1.0, 0.5 * draft / radius)
		var r := center - _up * (radius * (1.0 - fraction))
		if i < CABIN_COUNT:
			entry += center * fraction
			cabin_weight += fraction
		var slot := NOSE_SLOT if part == &"engine" else (TAIL_SLOT if part == &"tail" else -1)
		_pressure(f, slot, r, fraction, section[3], section[4], section[5],
				section[6], section[7], section[8], section[9])


func _wheels(f) -> void:
	for i in 3:
		var leg = f._structure.legs[i]
		if f.detached[leg.id]:
			continue
		var radius := 0.165 if i == 2 else 0.203
		var center: Vector3 = AXLES[i] + Vector3(leg.u.x, f.compression[leg.id], leg.u.z)
		var draft: float = radius - f.agl_m - center.dot(_up)
		if not _water_at(f, center, draft):
			continue
		var fraction := minf(1.0, 0.5 * draft / radius)
		var r := center - _up * (radius * (1.0 - fraction))
		_pressure(f, i, r, fraction, 0.010, 0.00090 if i == 2 else 0.00115, 4.0, 24.0, 13.0)


func _wings(f) -> void:
	var radius := 0.095 + 0.20 * absf(_up.x) + 0.33 * absf(_up.z)
	for side in [-1.0, 1.0]:
		var id: StringName = &"wing_l" if side < 0.0 else &"wing_r"
		if f.detached[id]:
			continue
		for i in 3:
			var r: Vector3 = WING[i]
			r.x *= side
			r += Structure.offset(f.flex[id], r)
			var draft: float = radius - f.agl_m - r.dot(_up)
			if not _water_at(f, r, draft):
				continue
			var j := i + (LEFT_WING if side < 0.0 else RIGHT_WING)
			var solid := 1.0
			if j == LEFT_WING + 1 and f.perforation.w > 0.0:
				solid -= PI * f.perforation.w * f.perforation.w / (1.379 * Structure.SPACING)
			_pressure(f, j, r, minf(1.0, 0.5 * draft / radius),
					0.065, 0.012, 46.0, 380.0 * solid, 240.0 * solid)


func _transfer(f, dt: float, scale: float) -> void:
	for i in _loads.size():
		if _volume[i] == 0.0:
			continue
		var load := _loads[i] * scale
		if i < LEFT_WING:
			f._structure.legs[i].force += load + _up * (RHO * G * _volume[i])
			continue
		var arm := _arms[i]
		var power := maxf(0.0, -load.dot(_speed + f.omega.cross(arm)))
		var id: StringName
		var damage := 0.0
		if i >= NOSE_SLOT:
			# Na extremidade só o trabalho acima da carga tolerada é
			# atribuído ao esmagamento. A flutuação em repouso não causa dano.
			id = &"engine" if i == NOSE_SLOT else &"tail"
			var limit := 25000.0 if i == NOSE_SLOT else 12000.0
			var overload := 1.0 - limit / maxf(limit, load.length())
			damage = overload * power * dt / (29000.0 if i == NOSE_SLOT else 16000.0)
			if damage > 0.0:
				f._frame.impact(id, arm, load.normalized(), overload * power * dt, overload * load.length() * dt)
		else:
			id = &"wing_l" if i < RIGHT_WING else &"wing_r"
			if f.detached[id] or load == Vector3.ZERO:
				continue
			f._structure.impact(id, arm, load.normalized(), power * dt, load.length() * dt)
			damage = maxf(0.0, power - 25000.0) * dt / 18500.0
		if damage > 0.0:
			f.impact = maxf(f.impact, minf(1.0, damage * 8.0))
			f.strike(id, f.position + f.basis * arm, damage, &"water")


func solve(f, dt: float) -> void:
	_up = f.basis.transposed() * Vector3.UP
	_speed = f.basis.transposed() * f.velocity
	force = Vector3.ZERO
	moment = Vector3.ZERO
	_float_force = Vector3.ZERO
	_float_moment = Vector3.ZERO
	cabin_weight = 0.0
	entry = Vector3.ZERO
	_volume.fill(0.0)
	_hull(f)
	_wheels(f)
	_wings(f)
	if f.hole_water_l > 0.0 and _intake > 0.0:
		# A água recolhida estava em repouso. A parcela que sai acompanha
		# a velocidade da seção e não aplica um novo impulso de entrada.
		var entrainment: Vector3 = -(_speed + f.omega.cross(water_arm)) * _intake
		force += entrainment
		moment += water_arm.cross(entrainment)
	if cabin_weight > 0.0:
		entry = f.position + f.basis * (entry / cabin_weight)
		entry.y = f.position.y - f.agl_m
	# Limitar o impulso total de resistência no sistema de 6 graus de
	# liberdade. Inclui o braço das forças e a rotação local do avião.
	var power := maxf(0.0, -force.dot(_speed) - moment.dot(f.omega))
	var q: float = force.length_squared() / f.mass + moment.dot(moment / f.inertia)
	var scale := minf(1.0, 0.85 * power / (dt * q)) if q > 0.000001 else 1.0
	_transfer(f, dt, scale)
	force = force * scale + _float_force
	moment = moment * scale + _float_moment
