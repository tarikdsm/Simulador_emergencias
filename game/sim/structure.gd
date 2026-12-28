# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Viga de Euler–Bernoulli em diferenças finitas e pernas elásticas do trem.
## Todos os graus de liberdade são relativos ao corpo 6-GL. Ver docs/estrutura.md.

const GRAVITY := 9.80665
const ROOT_X := 0.50
const SPACING := 1.25
const SPAR_Z := 0.08
const MASS := Vector4(17.0, 16.0, 14.0, 10.0)
const GYRATION_SQ := 0.17
# Outros 23,1% atuam na raiz fixa. O primeiro momento é exatamente
# 2,39 m vezes a força total, o mesmo braço usado por aero.gd.
const DISTRIBUTION := Vector4(0.320, 0.230, 0.144, 0.075)
const TAPER := Vector4(1.0, 0.95, 0.82, 0.6)
const D1 := Projection(Vector4(1,-1,0,0), Vector4(0,1,-1,0), Vector4(0,0,1,-1), Vector4(0,0,0,1))
const D2 := Projection(Vector4(1,-2,1,0), Vector4(0,1,-2,1), Vector4(0,0,1,-2), Vector4(0,0,0,1))


class Axis:
	# Um vetor guarda os quatro nós móveis, da raiz para a ponta.
	var u := Vector4.ZERO
	var v := Vector4.ZERO
	var impulse := Vector4.ZERO
	var permanent := Vector4.ZERO
	var hardening := 0.0
	var hardened := Vector4.ZERO
	var limit: Vector4
	var gradient: Projection
	var transpose: Projection
	var stiffness: Vector4
	var k: Vector4
	var support: float
	var mass: Vector4
	var inverse: Projection
	var last_dt := 0.0

	func _init(g: Projection, spring: float, onset: Vector4, mount := 0.0, m := MASS) -> void:
		gradient = g
		transpose = Projection(
			Vector4(g.x.x, g.y.x, g.z.x, g.w.x),
			Vector4(g.x.y, g.y.y, g.z.y, g.w.y),
			Vector4(g.x.z, g.y.z, g.z.z, g.w.z),
			Vector4(g.x.w, g.y.w, g.z.w, g.w.w))
		limit = onset
		stiffness = TAPER * spring
		support = mount
		mass = m
		soften(Vector4.ONE)

	func soften(health: Vector4) -> void:
		k = stiffness * health
		last_dt = 0.0

	func weaken(factor: Vector4) -> void:
		# A perda do revestimento persiste mesmo após recalcular o desgaste.
		stiffness *= factor
		k *= factor
		limit *= Vector4(sqrt(factor.x), sqrt(factor.y), sqrt(factor.z), sqrt(factor.w))
		last_dt = 0.0

	func _column(unit: Vector4, dt: float) -> Vector4:
		var ku := transpose * (k * (gradient * unit))
		ku.y += support * unit.y
		# Amortecimento de Rayleigh C = 3 M + 0,002 K.
		return (mass * unit) * (1.0 + 3.0 * dt) + ku * (dt * (dt + 0.002))

	func advance(dt: float, load: Vector4, positive := 1.0, negative := 1.0) -> Vector4:
		if last_dt != dt:
			inverse = Projection(
				_column(Vector4(1,0,0,0), dt), _column(Vector4(0,1,0,0), dt),
				_column(Vector4(0,0,1,0), dt), _column(Vector4(0,0,0,1), dt)).inverse()
			last_dt = dt
		var elastic := transpose * (k * (gradient * u - permanent))
		elastic.y += support * u.y
		v = inverse * (mass * v + impulse + (load - elastic) * dt)
		impulse = Vector4.ZERO
		u += v * dt
		# Projetar só o excesso fora do domínio elástico. A deformação de
		# referência continua alterada mesmo após descarregar a estrutura.
		var strain := gradient * u - permanent
		var onset := limit + hardened
		var step := strain - strain.clamp(-onset * negative, onset * positive)
		if step == Vector4.ZERO:
			return Vector4.ZERO
		if hardening > 0.0:
			# O encruamento retarda a ruptura imediatamente após o primeiro
			# escoamento. A rigidez ainda cai com a deformação acumulada.
			var branch := (Vector4.ONE * (positive + negative) + step.sign() * (positive - negative)) * 0.5
			step /= Vector4.ONE + hardening * limit * branch
			hardened += hardening * limit * step.abs()
		permanent += step
		return step.abs()


class Span:
	var id: StringName
	var side: float
	var axial := Axis.new(D1, 2800000.0, Vector4.ONE * 0.008)
	var vertical := Axis.new(D2, 145000.0, Vector4(0.021, 0.016, 0.049, 0.024), 500000.0)
	var chord := Axis.new(D2, 1250000.0, Vector4(0.012, 0.011, 0.010, 0.009))
	var twist := Axis.new(D1, 140000.0, Vector4(0.023, 0.022, 0.021, 0.019), 0.0, MASS * GYRATION_SQ)
	var wear := Vector4.ZERO
	var health := Vector4.ONE
	var hit := false
	var previous := PackedVector4Array()
	var pressure_center := Vector4.ZERO
	var slope := 0.0
	var reach := 0.0
	var hole_weights := Vector4.ZERO
	var hole_force := Vector3.ZERO
	var hole_arm := Vector3.ZERO

	func _init(key: StringName, direction: float) -> void:
		id = key
		side = direction
		vertical.hardening = 10.3
		previous.resize(5)

	func _weights(point: Vector3) -> Vector4:
		var at := clampf((absf(point.x) - ROOT_X) / SPACING, 0.0, 4.0)
		var j := mini(3, int(at))
		var w := Vector4.ZERO
		w[j] = at - j
		if j > 0:
			w[j-1] = 1.0 - w[j]
		return w

	func perforate(p: Vector3, radius: float) -> float:
		hole_weights = _weights(p)
		var chord_m := 1.604 - 0.378 * (absf(p.x) - 2.37) / 2.94
		var fraction := PI * radius / (2.0 * chord_m)
		var loss := hole_weights * fraction
		axial.weaken(Vector4.ONE - 0.40 * loss)
		vertical.weaken(Vector4.ONE - 0.36 * loss)
		chord.weaken(Vector4.ONE - 0.48 * loss)
		twist.weaken(Vector4.ONE - 1.55 * loss)
		return fraction

	func impact(point: Vector3, normal: Vector3, energy: float, available: float) -> void:
		# Distribuir o impulso entre os vizinhos pela coordenada de repouso.
		var at := clampf((absf(point.x) - ROOT_X) / SPACING, 0.0, 4.0)
		var w := _weights(point)
		var lever := (point.y - (0.86 + 0.015 * at)) * normal.z - (point.z - SPAR_Z) * normal.y
		var inv_mass := w.dot(w / MASS) * (1.0 + lever * lever / GYRATION_SQ)
		if inv_mass < 0.000001:
			return
		# J·v + J²/(2m) limita a energia adicional mesmo ao receber vários
		# impulsos durante uma oscilação. O impulso do passo ainda não foi integrado.
		var velocity := w.dot((axial.v + axial.impulse / MASS) * normal.x
				+ (vertical.v + vertical.impulse / MASS) * normal.y
				+ (chord.v + chord.impulse / MASS) * normal.z
				+ (twist.v + twist.impulse / (MASS * GYRATION_SQ)) * lever)
		var budget := minf(18000.0, energy * 0.35)
		var bound := -velocity / inv_mass
		if budget > 0.0:
			bound += sqrt(velocity * velocity + 2.0 * budget * inv_mass) / inv_mass
		var impulse := w * clampf(bound, 0.0, available)
		axial.impulse += impulse * normal.x
		vertical.impulse += impulse * normal.y
		chord.impulse += impulse * normal.z
		twist.impulse += impulse * lever
		hit = true

	func advance(f, dt: float, reaction: Vector3) -> void:
		if f.detached[id] and not hit:
			return
		hit = false
		if hole_force != Vector3.ZERO:
			# A parcela do furo atua no seu próprio braço, fora da distribuição
			# de carga do painel íntegro.
			reaction -= hole_force
			var impulse := hole_weights * dt
			axial.impulse += impulse * hole_force.x
			vertical.impulse += impulse * hole_force.y
			chord.impulse += impulse * hole_force.z
			var arm_y := hole_arm.y - (0.86 + 0.015 * ((absf(hole_arm.x) - ROOT_X) / SPACING))
			twist.impulse += impulse * (arm_y * hole_force.z - (hole_arm.z - SPAR_Z) * hole_force.y)
		var inertia := MASS * (clampf(f.load_g, -20.0, 20.0) * GRAVITY)
		if side < 0.0 and f.hole_water_l > 0.0:
			inertia += hole_weights * (f.hole_water_l * clampf(f.load_g, -20.0, 20.0) * GRAVITY)
		var dy := vertical.advance(dt, DISTRIBUTION * reaction.y - inertia,
				0.79 if f.flaps > 0.5 else 1.0, 0.40)
		var dz := chord.advance(dt, DISTRIBUTION * reaction.z)
		var dx := axial.advance(dt, DISTRIBUTION * reaction.x)
		var pitch: float = -0.017 * reaction.y - f.aileron * reaction.y * side * 0.019
		var dw := twist.advance(dt, DISTRIBUTION * pitch)
		var increment := dx / 0.080 + dy / 0.210 + dz / 0.130 + dw / 0.420
		if increment != Vector4.ZERO:
			var before := wear[wear.max_axis_index()]
			wear = (wear + increment).clamp(Vector4.ZERO, Vector4.ONE)
			var critical := wear.max_axis_index()
			var joint := Vector3(side * (ROOT_X + SPACING * critical), 0.88, SPAR_Z)
			f.strike(id, f.position + f.basis * joint, wear[critical] - before, &"overload")
			var changed := Vector4.ONE - 0.72 * wear
			if (changed - health).length_squared() > 0.0001:
				health = changed
				for axis in [axial, vertical, chord, twist]:
					axis.soften(health)
		var shape: PackedVector4Array = f.flex[id]
		reach = 0.0
		pressure_center = Vector4.ZERO
		for i in 4:
			var node := Vector4(axial.u[i], vertical.u[i], chord.u[i], twist.u[i])
			previous[i+1] = shape[i+1]
			shape[i+1] = node
			pressure_center += node * DISTRIBUTION[i]
			reach = maxf(reach, node.length_squared())
		reach = sqrt(reach)
		slope = vertical.u.w / (4.0 * SPACING)


class Leg:
	var id: StringName
	var rest: Vector3
	var mass: float
	var stiffness: Vector3
	var limit: Vector3
	var force := Vector3.ZERO
	var impulse := Vector3.ZERO
	var u := Vector3.ZERO
	var v := Vector3.ZERO
	var permanent := Vector3.ZERO
	var wear := 0.0
	var previous := PackedVector4Array([Vector4.ZERO])

	func _init(key: StringName, origin: Vector3, nose: bool) -> void:
		id = key
		rest = origin
		mass = 7.0 if nose else 10.0
		stiffness = Vector3(180000.0, 440000.0, 190000.0) if nose else Vector3(240000.0, 620000.0, 290000.0)
		limit = Vector3(0.031, 0.070, 0.038) if nose else Vector3(0.042, 0.075, 0.048)

	func advance(f, dt: float) -> void:
		if f.detached[id] and impulse == Vector3.ZERO and force == Vector3.ZERO:
			return
		# A lâmina do trem principal abre sob carga. A suspensão de contact.gd
		# já resolve a compressão vertical, aqui só a parcela plástica encurta a perna.
		force.x += signf(rest.x) * 0.23 * force.y
		var k := stiffness * (1.0 - 0.63 * wear)
		v = (v * mass + impulse + (force - k * (u - permanent)) * dt) / (
				Vector3.ONE * (mass + 1480.0 * dt) + k * dt * dt)
		force = Vector3.ZERO
		impulse = Vector3.ZERO
		u += v * dt
		var strain := u - permanent
		var flow := strain - strain.clamp(-limit, limit)
		if flow != Vector3.ZERO:
			permanent += flow
			var amount := flow.length() / 0.38
			wear = minf(1.0, wear + amount)
			f.strike(id, f.position + f.basis * (rest + u), amount, &"overload")
		var shape: PackedVector4Array = f.flex[id]
		previous[0] = shape[0]
		shape[0] = Vector4(u.x, f.compression[id], u.z, 0.0)


var left: Span
var right: Span
var legs: Array[Leg]
var reach := 0.0
var previous: Dictionary[StringName, PackedVector4Array] = {}


func reset(gear: Array) -> void:
	left = Span.new(&"wing_l", -1.0)
	right = Span.new(&"wing_r", 1.0)
	previous[left.id] = left.previous
	previous[right.id] = right.previous
	legs.clear()
	for i in gear.size():
		legs.append(Leg.new(gear[i][0], gear[i][1], i == 2))
		previous[legs[i].id] = legs[i].previous
	reach = 0.0


func advance(f, dt: float) -> void:
	var old_reach := maxf(left.reach, right.reach)
	left.advance(f, dt, f._aero.left_reaction)
	right.advance(f, dt, f._aero.right_reaction)
	for leg in legs:
		leg.advance(f, dt)
	reach = maxf(old_reach, maxf(left.reach, right.reach))


func impact(id: StringName, point: Vector3, n: Vector3, energy: float, j: float) -> void:
	match id:
		&"wing_l", &"wing_r":
			var span := left if id == &"wing_l" else right
			span.impact(point, n, energy, j)
		&"gear_l", &"gear_r", &"gear_n":
			var leg := legs[0 if id == &"gear_l" else (1 if id == &"gear_r" else 2)]
			var speed := (leg.v + leg.impulse / leg.mass).dot(n)
			var budget := minf(5000.0, energy * 0.35)
			var limit := -speed * leg.mass
			if budget > 0.0:
				limit += sqrt(speed * speed + 2.0 * budget / leg.mass) * leg.mass
			leg.impulse += n * clampf(limit, 0.0, j)


static func offset(nodes: PackedVector4Array, r: Vector3) -> Vector3:
	var u := nodes[0]
	if nodes.size() > 1:
		var at := clampf((absf(r.x) - ROOT_X) / SPACING, 0.0, 4.0)
		var j := mini(3, int(at))
		u = nodes[j].lerp(nodes[j+1], at - j)
	return Vector3(u.x, u.y - u.w * (r.z - SPAR_Z), u.z)
