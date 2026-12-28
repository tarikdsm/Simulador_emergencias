# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Duas células independentes. O vento e as colisões são avaliados no
## mundo, sem usar câmera ou relógio do renderizador. Ver docs/fenomenos.md.

const Structure := preload("res://sim/structure.gd")
const BURST_RADIUS := 480.0
const BURST_SPEED := 9.6
const BURST_LIFE := 125.0
const HAIL_LENGTH := 400.0
const HAIL_WIDTH := 80.0
const HAIL_LIFE := 34.0
const HAIL_DENSITY := 0.055
const ICE_DENSITY := 850.0

var hail := 0.0
var hail_strength := 0.0
var hail_center := Vector3.ZERO
var hail_axis := Vector3.FORWARD
var hail_velocity := Vector3.ZERO
var hail_started_s := -1.0
var hail_age_s := 0.0
var hail_hit := 0.0
var hail_last_s := -1.0
var hail_point := Vector3.ZERO
var hail_part: StringName = &""
var hail_hits := 0
var hail_panel := 0.0
var hail_left := 0.0
var hail_right := 0.0
var hail_dents_l := PackedVector4Array()
var hail_dents_r := PackedVector4Array()
var hail_glass := PackedVector4Array()
var hail_recent := PackedVector4Array()
var hail_energy_j := 0.0
var hail_impulse_ns := 0.0
var microburst := 0.0
var microburst_strength := 0.0
var microburst_center := Vector3.ZERO
var microburst_wind := Vector3.ZERO
var microburst_started_s := -1.0
var microburst_age_s := 0.0
var _burst_drift := Vector3.ZERO
var _hail_drift := Vector3.ZERO
var _burst_remainder := Vector3.ZERO
var _hail_remainder := Vector3.ZERO
var _seed := 0
var _until := 0.0


func reset() -> void:
	hail = 0.0
	hail_strength = 0.0
	hail_center = Vector3.ZERO
	hail_axis = Vector3.FORWARD
	hail_velocity = Vector3.ZERO
	hail_started_s = -1.0
	hail_age_s = 0.0
	hail_hit = 0.0
	hail_last_s = -1.0
	hail_point = Vector3.ZERO
	hail_part = &""
	hail_hits = 0
	hail_panel = 0.0
	hail_left = 0.0
	hail_right = 0.0
	hail_dents_l.clear()
	hail_dents_r.clear()
	hail_glass.clear()
	hail_recent.clear()
	hail_energy_j = 0.0
	hail_impulse_ns = 0.0
	microburst = 0.0
	microburst_strength = 0.0
	microburst_center = Vector3.ZERO
	microburst_wind = Vector3.ZERO
	microburst_started_s = -1.0
	microburst_age_s = 0.0
	_burst_drift = Vector3.ZERO
	_hail_drift = Vector3.ZERO
	_burst_remainder = Vector3.ZERO
	_hail_remainder = Vector3.ZERO
	_seed = 0
	_until = 0.0


func can_trigger(fault: StringName) -> bool:
	match fault:
		&"hail":
			return hail_started_s < 0.0 or hail_age_s >= HAIL_LIFE
		&"microburst":
			return microburst_started_s < 0.0 or microburst_age_s >= BURST_LIFE
	return false


func _draw() -> float:
	# Estado inteiro capturado junto do voo. Jamais consumir o sorteio
	# do cenário ou alterar a sequência por causa da quantidade de quadros.
	_seed = (_seed * 1664525 + 1013904223) & 0xffffffff
	return (float(_seed) + 0.5) / 4294967296.0


func launch(f, fault: StringName) -> bool:
	if not can_trigger(fault) or f.crashed:
		return false
	var drift: Vector3 = f.wind - microburst_wind
	drift.y = 0.0
	var relative: Vector3 = f.velocity - drift
	relative.y = 0.0
	var speed := relative.length()
	var axis := relative.normalized() if speed > 3.0 else Vector3(-f.basis.z.x, 0.0, -f.basis.z.z).normalized()
	if axis == Vector3.ZERO:
		axis = Vector3.FORWARD
	if fault == &"microburst":
		microburst_started_s = f.time_s
		microburst_age_s = 0.0
		_burst_drift = drift
		_burst_remainder = Vector3.ZERO
		var ahead := clampf(24.0 * speed, BURST_RADIUS, 1220.0)
		microburst_center = f.position + axis * ahead
		microburst_center.y = f.env.ground(microburst_center.x, microburst_center.z)
	else:
		hail_started_s = f.time_s
		hail_age_s = 0.0
		hail_axis = axis
		_hail_drift = drift
		_hail_remainder = Vector3.ZERO
		hail_center = f.position + axis * minf(320.0, speed * 7.0) - axis.cross(Vector3.UP) * 6.8
		hail_center.y = f.env.ground(hail_center.x, hail_center.z)
		hail_velocity = f.wind + Vector3.DOWN * 15.0
		_seed = 16009 + roundi(f.time_s * 120.0)
		_until = -log(_draw())
	return true


## Campo axissimétrico obtido de uma função de corrente. O perfil vertical
## e sua derivada garantem conservação local de volume sobre terreno plano.
func wind_at(p: Vector3, ground_m: float) -> Vector3:
	if microburst_strength <= 0.0:
		return Vector3.ZERO
	var h := p.y - ground_m
	if h <= 0.0:
		return Vector3.ZERO
	var delta := p - microburst_center
	delta.y = 0.0
	var q := delta.length_squared() / (2.0 * BURST_RADIUS * BURST_RADIUS)
	if q > 18.0:
		return Vector3.ZERO
	var t := h / 62.0
	var core := exp(-t)
	var boundary := exp(-h / 0.80)
	var profile := 1.0 - (1.0 + 0.82 * t) * core - (0.18 * 0.80 / 62.0) * (1.0 - boundary)
	var gradient := ((0.18 + 0.82 * t) * core - 0.18 * boundary) / 62.0
	# A corrente de entrada em altura alimenta o núcleo descendente.
	var scale := BURST_SPEED * microburst_strength * exp(-q - h * h / (1750.0 * 1750.0))
	gradient -= 2.0 * h * profile / (1750.0 * 1750.0)
	return scale * (0.5 * gradient * delta - (1.0 - q) * profile * Vector3.UP)


func _burst_step(f, dt: float) -> void:
	microburst_age_s = minf(BURST_LIFE, microburst_age_s + dt)
	if _burst_drift != Vector3.ZERO:
		# Conservar a fração do deslocamento menor que a precisão do vetor
		# mesmo junto à borda do mapa e durante a troca da origem do mundo.
		var delta := _burst_drift * dt + _burst_remainder
		var next := microburst_center + delta
		_burst_remainder = delta - (next - microburst_center)
		microburst_center = next
		microburst_center.y = f.env.ground(next.x, next.z)
	microburst_strength = smoothstep(0.0, 12.0, microburst_age_s) * (1.0 - smoothstep(52.0, BURST_LIFE, microburst_age_s))
	if microburst_age_s >= BURST_LIFE - 1e-8:
		microburst_age_s = BURST_LIFE
		microburst_strength = 0.0
	microburst_wind = wind_at(f.position, f.env.ground(f.position.x, f.position.z))
	microburst = clampf(microburst_wind.length() / BURST_SPEED, 0.0, 1.0)


func step(f, dt: float) -> void:
	if dt <= 0.0:
		return
	if microburst_started_s >= 0.0 and microburst_age_s < BURST_LIFE:
		_burst_step(f, dt)
	if hail_started_s >= 0.0 and hail_age_s < HAIL_LIFE:
		_hail_step(f, dt)
	if hail_hit > 0.0:
		hail_hit = move_toward(hail_hit, 0.0, dt * 5.5)


func _cross_section(x: float) -> float:
	# O núcleo de gelo graúdo atravessa um dos lados primeiro. A célula
	# fica no mundo e qualquer lado pode entrar ou sair da região mais densa.
	var outer := maxf(0.0, 1.0 - x * x / (HAIL_WIDTH * HAIL_WIDTH))
	return outer * outer * (1.0 - 0.84 * smoothstep(1.0, 14.0, absf(x)))


func _hail_step(f, dt: float) -> void:
	hail_age_s = minf(HAIL_LIFE, hail_age_s + dt)
	if _hail_drift != Vector3.ZERO:
		var delta_xz := _hail_drift * dt + _hail_remainder
		var next := hail_center + delta_xz
		_hail_remainder = delta_xz - (next - hail_center)
		hail_center = next
		hail_center.y = f.env.ground(next.x, next.z)
	if hail_age_s >= HAIL_LIFE - 1e-8:
		hail_age_s = HAIL_LIFE
		hail_strength = 0.0
		hail = 0.0
		hail_velocity = Vector3.ZERO
		return
	hail_strength = smoothstep(0.0, 1.25, hail_age_s) * (1.0 - smoothstep(22.0, HAIL_LIFE, hail_age_s))
	var delta: Vector3 = f.position - hail_center
	var right := hail_axis.cross(Vector3.UP)
	var along := delta.dot(hail_axis) / HAIL_LENGTH
	var crosswind := delta.dot(right)
	var curtain := maxf(0.0, 1.0 - along * along)
	curtain *= curtain * hail_strength
	hail = curtain * _cross_section(crosswind)
	var density_factor := sqrt(1.225 / maxf(0.45, f.rho))
	hail_velocity = f.env.wind(f.position)
	hail_velocity.y = 0.5 * hail_velocity.y - 14.26 * density_factor
	if curtain <= 0.0 or absf(crosswind) > HAIL_WIDTH + 6.0:
		return
	var relative: Vector3 = f.basis.transposed() * (hail_velocity - f.velocity)
	var front := 1.05 * maxf(0.0, relative.z)
	var surfaces := 6.8 * absf(relative.y)
	var arm: float = right.dot(f.basis.x) * 3.10
	var left := 0.0 if f.detached[&"wing_l"] else (front + surfaces) * _cross_section(crosswind - arm)
	var both := left
	if not f.detached[&"wing_r"]:
		both += (front + surfaces) * _cross_section(crosswind + arm)
	var glass := maxf(0.0, 0.42 * relative.z - 0.47 * relative.y) * _cross_section(crosswind)
	var volume := both + glass
	# Processo de Poisson no volume varrido. A referência exponencial é
	# mantida entre passos, inclusive quando a aeronave abandona a cortina.
	_until -= dt * HAIL_DENSITY * curtain * volume
	while _until <= 0.0:
		_until -= log(_draw())
		var sample := _draw() * volume
		var part: StringName = &"fuselage"
		if sample < both:
			part = &"wing_l" if sample < left else &"wing_r"
		var edge := _draw() * (front + surfaces) < front
		_pellet(f, part, edge, density_factor, relative.y)


func _pellet(f, part: StringName, edge: bool, density_factor: float, normal_y: float) -> void:
	var size := pow(_draw(), 1.30)
	var diameter := 0.020 + 0.022 * size
	var mass := ICE_DENSITY * (PI / 6.0) * diameter * diameter * diameter
	var ice := hail_velocity + Vector3.DOWN * ((11.0 + 7.5 * size - 14.26) * density_factor)
	var point: Vector3
	var normal: Vector3
	var cabin := part == &"fuselage"
	var side := -1.0 if part == &"wing_l" else 1.0
	if cabin:
		var first := hail_glass.is_empty()
		var sign_x := -1.0 if first or _draw() < 0.5 else 1.0
		var t := lerpf(0.20, 0.46, _draw()) if first else lerpf(0.055, 0.755, _draw())
		var v := lerpf(0.32, 0.51, _draw()) if first else lerpf(0.28, 0.78, _draw())
		var t2 := t * t
		# Parametrização do para-brisa do PT-SDV em tools/aircraft/fuselage.py.
		var base := Vector3(sign_x * (0.521 + 0.020 * t2) * pow(sin(t * PI * 0.5), 0.73),
				0.108 + 0.005 * t2 + (0.155 + 0.001 * t2) * pow(cos(t * PI * 0.5), 0.73), -1.112 + 0.212 * t2)
		var top := Vector3(sign_x * t * 0.48, 0.727 - 0.070 * t2, -0.555 + 0.109 * t2)
		point = base.lerp(top, v) + Vector3(sign_x * t * 0.0135, 0.006, -0.045 * (1.0 - t2)) * sin(PI * v)
		normal = Vector3(-sign_x * t * 0.52, -0.76, 0.65).normalized()
	else:
		var x := lerpf(0.93, 5.27, _draw())
		var k := clampf((x - 2.37) / 2.94, 0.0, 1.0)
		var chord := 1.604 - 0.378 * k
		var lead := -0.633 + 0.158 * k
		var y := 0.778 + 0.029 * (x - 0.46) + 0.4 * chord * (0.027 - 0.021 * (x - 0.46) / 5.04)
		point = Vector3(side * x, y, lead)
		if edge:
			normal = Vector3(-0.0537 * side if k > 0.0 else 0.0, 0.0, 1.0).normalized()
		else:
			var fraction := lerpf(0.04, 0.71, _draw())
			point.z += chord * fraction
			point.y -= signf(normal_y) * 0.055 * chord
			normal = Vector3(-side * 0.029, 1.0, 0.0).normalized() * signf(normal_y)
			if side < 0.0 and f.perforation.w > 0.0:
				var distance := Vector2(point.x - f.perforation.x, point.z - f.perforation.z).length()
				if distance + 0.5 * diameter < f.perforation.w:
					return
	var arm := point
	if cabin:
		arm += f.frame_offset(part, point)
	else:
		arm += Structure.offset(f.flex[part], point)
	var world_point: Vector3 = f.position + f.basis * arm
	if f.agl_m < 6.0 + f._structure.reach + f._frame.reach and world_point.y < f.env.ground(world_point.x, world_point.z):
		# A superfície do lago ou do terreno intercepta o gelo antes da pele.
		return
	var relative: Vector3 = f.basis.transposed() * (ice - f.velocity) - f.omega.cross(arm)
	var closing := relative.dot(normal)
	if closing <= 0.0:
		return
	var lever: Vector3 = (arm - f.cg_local).cross(normal)
	var inverse: float = 1.0 / mass + 1.0 / f.mass + lever.dot(f.inverse_moment(lever))
	var impulse := 1.08 * closing / inverse
	var work := impulse * (closing - 0.5 * inverse * impulse)
	if f.offset_mass:
		f.apply_local_impulse(arm, normal * impulse)
	else:
		f.velocity += f.basis * normal * impulse / f.mass
		f.omega += lever * impulse / f.inertia
	var strength := clampf(sqrt(work / 28.0), 0.0, 1.0)
	var amount := 0.0
	if cabin:
		f._frame.impact(part, point, normal, work, impulse)
		var old := hail_panel
		hail_panel += (0.82 - old) * (1.0 - exp(-maxf(0.0, work - 0.45) / 120.0))
		amount = 0.012 * (hail_panel - old)
		if hail_glass.size() < 5 and work > 0.45:
			hail_glass.append(Vector4(point.x, point.y, point.z, strength))
	else:
		f._structure.impact(part, point, normal, work, impulse)
		var prior := hail_left if side < 0.0 else hail_right
		var dose := 0.00020 * maxf(0.0, work - 2.2) if edge else 0.00005 * maxf(0.0, work - 0.50)
		amount = minf(1.0 - f.damage[part], (0.14 - prior) * (1.0 - exp(-dose / 0.14)))
		if side < 0.0:
			hail_left += amount
		else:
			hail_right += amount
		f.hail_asymmetry = absf(hail_left - hail_right)
		var marks := hail_dents_l if side < 0.0 else hail_dents_r
		if edge and marks.size() < 14 and work > 2.2:
			marks.append(Vector4(point.x, point.y, point.z, strength))
	f.impact_external(part, world_point, amount, &"hail")
	hail_hits += 1
	hail_part = part
	hail_last_s = f.time_s
	hail_point = point
	if hail_recent.size() == 6:
		hail_recent.remove_at(0)
	hail_recent.append(Vector4(point.x, point.y, point.z, f.time_s))
	hail_hit = maxf(hail_hit, strength)
	hail_energy_j += work
	hail_impulse_ns += impulse
