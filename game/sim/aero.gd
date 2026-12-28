extends RefCounted
## Forças em N e momentos em N m, no referencial local do avião.
## X direita, Y cima, -Z nariz. As taxas aeronáuticas (p,q,r) são (-ωz,ωx,-ωy).

const Perforation := preload("res://sim/perforation.gd")
const Propeller := preload("res://sim/propeller.gd")
const G := 9.80665
const RHO0 := 1.225
const KT := 1852.0 / 3600.0
const FT := 0.3048
const S := 16.16513
const SPAN := 11.0
const CHORD := S / SPAN
const SEMI_ARM := 2.39
const TAIL_ARM := 4.85
const LIFT_SLOPE := 5.25
const CD0 := 0.031
const INDUCED := 0.05965
const WINDMILL_CD := 0.0195
const ELEVATOR_CM := 0.438
const AILERON_ALPHA := 0.034

# Correção de posição do sistema pitot-estático simplificada. Na região de
# estol a calibração de potência reduzida difere da tabela de voo nivelado.
const INDICATED := [0.0, 40.0, 48.0, 60.0, 70.0, 80.0, 90.0, 110.0, 130.0, 163.0]
const CLEAN := [0.0, 45.0, 53.0, 62.0, 70.0, 78.0, 87.0, 107.0, 127.0, 160.0]
const TAKEOFF := [0.0, 49.0, 55.6, 63.0, 71.0, 80.0, 89.0, 109.0, 129.0, 162.0]
const LANDING := [0.0, 48.0, 54.8, 63.0, 72.0, 81.0, 91.0, 111.0, 131.0, 164.0]

var force := Vector3.ZERO
var moment := Vector3.ZERO
var alpha := 0.0
var beta := 0.0
var stall_fraction := 0.0
var peak_alpha := 0.0
var left_lift := 0.0
var right_lift := 0.0
var left_reaction := Vector3.ZERO
var right_reaction := Vector3.ZERO
var thrust := 0.0
var advance_ratio := 0.0
var shaft_torque := 0.0
var blade_torque := 0.0
var roll_torque := 0.0


static func density(h: float) -> float:
	# Troposfera ISA, altitude geométrica em metros acima do nível médio do mar.
	return RHO0 * pow(1.0 - 0.0065 * clampf(h, -500.0, 11000.0) / 288.15, 4.25588)


static func _cas_point(i: int, flap: float) -> float:
	if flap <= 10.0:
		return lerpf(CLEAN[i], TAKEOFF[i], flap * 0.1)
	return lerpf(TAKEOFF[i], LANDING[i], (flap - 10.0) * 0.05)


static func indicated(kt: float, flap: float) -> float:
	if flap == 0.0:
		var j := clampi(CLEAN.bsearch(kt, false), 1, CLEAN.size() - 1)
		return lerpf(INDICATED[j - 1], INDICATED[j], inverse_lerp(CLEAN[j - 1], CLEAN[j], kt))
	var prev := 0.0
	for i in range(1, INDICATED.size()):
		var cur := _cas_point(i, flap)
		if kt < cur or i == INDICATED.size() - 1:
			return lerpf(INDICATED[i - 1], INDICATED[i], inverse_lerp(prev, cur, kt))
		prev = cur
	return 0.0


static func calibrated(kt: float, flap: float) -> float:
	var i := clampi(INDICATED.bsearch(kt, false), 1, INDICATED.size() - 1)
	var t := inverse_lerp(INDICATED[i - 1], INDICATED[i], kt)
	if flap == 0.0:
		return lerpf(CLEAN[i - 1], CLEAN[i], t)
	return lerpf(_cas_point(i - 1, flap), _cas_point(i, flap), t)


static func lift_offset(flap: float) -> float:
	# Primeiro estágio acrescenta mais sustentação por grau que o último.
	return 0.31 + 0.021 * flap - 0.00014 * flap * flap


static func max_cl(flap: float) -> float:
	return 1.541 + 0.0159 * minf(10.0, flap) + 0.00895 * maxf(0.0, flap - 10.0)


static func critical_alpha(flap: float) -> float:
	return deg_to_rad(15.0 - 0.075 * flap)


static func wing_cl(a: float, flap: float) -> float:
	# Curva contínua, com derivada nula no máximo. Perda progressiva de
	# sustentação após o pico e modelo de placa em incidências extremas.
	var positive := a >= 0.0
	var peak := critical_alpha(flap) if positive else deg_to_rad(17.0)
	var side := 1.0 if positive else -1.0
	var limit := max_cl(flap) if positive else 1.0 - 0.009 * flap
	var offset := lift_offset(flap) * side
	var x := absf(a)
	if x > peak:
		var plate := 0.76 * sin(2.0 * x)
		return side * lerpf(limit, plate, smoothstep(peak, peak + 0.21, x))
	var knee := 2.0 * (limit - offset) / LIFT_SLOPE - peak
	if x <= knee:
		return lift_offset(flap) + LIFT_SLOPE * a
	var dx := peak - x
	return side * (limit - 0.5 * LIFT_SLOPE * dx * dx / (peak - knee))


static func section_drag(cl: float, flap: float, ground_factor: float) -> float:
	return CD0 + flap * (0.00049 + 0.000046 * flap) + INDUCED * cl * cl * ground_factor


static func max_thrust(airspeed: float, rho: float) -> float:
	# Aproximação de tração para uma hélice de passo fixo de 1,93 m.
	# A curva estática tem valor finito mesmo quando a velocidade é zero.
	var u := maxf(0.0, airspeed)
	return maxf(0.0, 2455.0 - u * (1.8 + 0.204 * u)) * pow(rho / RHO0, 1.1)


static func trim_alpha(qs: float, weight: float, flap: float) -> float:
	var cl := weight / maxf(1.0, qs)
	return clampf((cl - lift_offset(flap)) / LIFT_SLOPE, -0.09, critical_alpha(flap))


static func trim_elevator(a: float, flap: float) -> float:
	return (0.83 * a - 0.021 + 0.00075 * flap) / ELEVATOR_CM


func _panel(f, side: float, damage: float, ground_factor: float) -> float:
	var part: StringName = &"wing_l" if side < 0.0 else &"wing_r"
	if f.detached[part]:
		return 0.0
	var span = f._structure.left if side < 0.0 else f._structure.right
	var offset: Vector4 = span.pressure_center
	var r := Vector3(SEMI_ARM * side + offset.x, offset.y, offset.z)
	var u: Vector3 = f.air_local + f.omega.cross(r)
	var speed_sq := u.y * u.y + u.z * u.z
	if speed_sq < 0.0001:
		return 0.0
	var plane_speed := sqrt(speed_sq)
	var a := atan2(-u.y, -u.z)
	var control: float = f.aileron * AILERON_ALPHA * (1.0 - damage)
	var local_a := a + side * (0.050 * sin(beta) - control) - 0.036 * damage + offset.w
	var flap: float = f.flaps * (1.0 - 0.44 * damage)
	var critical := critical_alpha(flap) - damage * 0.044
	var separation := smoothstep(critical, critical + 0.21, absf(local_a))
	stall_fraction = maxf(stall_fraction, separation)
	peak_alpha = maxf(peak_alpha, local_a - critical)
	var cl := wing_cl(local_a + 0.044 * damage, flap) * (1.0 - damage * 0.9)
	# Correção do esforço de equilíbrio da cauda, normalizada por qS.
	var balance: float = (0.058 + 0.003 * flap) * CHORD / TAIL_ARM
	var cd := section_drag(cl, flap, ground_factor)
	cd = lerpf(cd, 0.078 + 1.48 * sin(a) * sin(a), separation)
	cd += 0.155 * damage + 0.050 * sin(beta) ** 2
	var qs: float = 0.25 * f.rho * speed_sq * S
	var lift := qs * (cl + balance * (1.0 - separation))
	# A sustentação permanece perpendicular ao vento local, com inclinação
	# da normal dada pela flexão da semiasa do passo anterior.
	var up_axis := (Vector3(0.0, -u.z, u.y) / plane_speed).rotated(u.normalized(), -side * span.slope)
	var reaction := up_axis * lift - u.normalized() * (qs * cd)
	if side < 0.0:
		left_reaction = reaction
	else:
		right_reaction = reaction
	force += reaction
	moment += r.cross(reaction)
	if side < 0.0 and f.perforation.w > 0.0:
		var extra := Perforation.aerodynamic(f, cl + balance * (1.0 - separation), S)
		span.hole_force = extra
		left_reaction += extra
		force += extra
		moment += span.hole_arm.cross(extra)
		lift -= f.hole_lift_n
	return lift


func evaluate(f) -> void:
	var v: Vector3 = f.air_local
	var speed := v.length()
	var rho: float = f.rho
	var flap: float = f.flaps
	var roll_rate: float = -f.omega.z
	var pitch_rate: float = f.omega.x
	var yaw_rate: float = -f.omega.y
	var speed_xz := sqrt(v.y * v.y + v.z * v.z)
	alpha = atan2(-v.y, -v.z) if speed_xz > 0.4 else 0.0
	beta = atan2(v.x, speed_xz) if speed > 0.4 else 0.0
	var q_s := 0.5 * rho * S * speed_xz * speed_xz
	var powered := 0.0
	var spin := 0.0
	thrust = 0.0
	advance_ratio = 0.0
	shaft_torque = 0.0
	blade_torque = 0.0
	if not (f.detached[&"prop"] or f.detached[&"engine"]):
		if f.dynamic_propulsion:
			if not f.in_water:
				var n: float = f.rpm / 60.0
				var s := maxf(0.0, -v.z) / Propeller.DIAMETER
				var loads := Propeller.loads(n, s, rho)
				advance_ratio = s / n if n > 0.0 else 0.0
				thrust = loads.x
				powered = maxf(0.0, thrust)
				spin = Propeller.INERTIA * TAU * n
				blade_torque = loads.y
				shaft_torque = Propeller.engine(n, f.power, rho, f.engine_running, f._starter_s > 0.0) if n > 0.0 else blade_torque
		else:
			var power: float = f.power
			powered = max_thrust(-v.z, rho) * power
			var prop_drag := WINDMILL_CD * (1.0 - smoothstep(0.0, 0.4, power))
			if f.engine_running:
				prop_drag *= 0.71
			thrust = powered - 0.5 * rho * S * prop_drag * absf(v.z) * (-v.z)
	force = Vector3.FORWARD * thrust
	moment = Vector3.ZERO
	var cell = f._frame
	if cell.active and not f.detached[&"engine"]:
		force = cell.thrust_axis * thrust
		moment = cell.thrust_arm.cross(force)
	peak_alpha = -PI
	stall_fraction = 0.0
	# A altura da asa, e não a altura do CG, governa o efeito solo.
	var h := maxf(0.0, f.agl_m + f.basis.y.y * 0.88)
	var height_parameter := (16.0 * h / SPAN) ** 2
	var ground_factor := height_parameter / (1.0 + height_parameter)
	left_reaction = Vector3.ZERO
	right_reaction = Vector3.ZERO
	var left_damage: float = f.damage[&"wing_l"]
	if f.perforation.w > 0.0:
		# A abertura já tem força própria. O indicador de integridade inclui
		# a perda de chapa, que sairia duas vezes se afetasse todo o painel.
		left_damage = maxf(0.0, left_damage - f._hole_skin)
		f.hole_flow_m3s = 0.0
		f.hole_lift_n = 0.0
		f.hole_drag_n = 0.0
		f._structure.left.hole_force = Vector3.ZERO
	left_lift = _panel(f, -1.0, left_damage, ground_factor)
	right_lift = _panel(f, 1.0, f.damage[&"wing_r"], ground_factor)

	# A empenagem horizontal equilibra o momento próprio da asa. Aplicar a
	# força na cauda também altera a força normal durante manobras bruscas.
	var tail_health: float = 0.0 if f.detached[&"tail"] else 1.0 - 0.87 * f.damage[&"tail"]
	var cm_wing := -(0.058 + 0.003 * flap) * (1.0 - stall_fraction)
	var alpha_eff := clampf(alpha, -0.42, 0.42)
	var bent: bool = cell.active and not f.detached[&"tail"]
	if bent:
		alpha_eff = clampf(alpha + cell.incidence, -0.42, 0.42)
	var cm := 0.021 - 0.83 * alpha_eff - 0.00075 * flap
	cm -= 0.060 * signf(alpha) * stall_fraction
	var tail_qs := q_s + powered * 1.55
	var q_rate := pitch_rate * CHORD / maxf(6.0, 2.0 * speed)
	var control_moment: float = (ELEVATOR_CM * f.elevator - 11.4 * q_rate) * tail_qs
	var tail_force := -((cm - cm_wing) * q_s + control_moment) * tail_health * CHORD / TAIL_ARM
	if bent:
		var reaction: Vector3 = cell.elevator_axis * (tail_force * cell.elevator_scale)
		force += reaction
		moment.x += q_s * CHORD * cm_wing
		moment += (Vector3.BACK * TAIL_ARM + cell.elevator_offset).cross(reaction)
	else:
		force.y += tail_force
		moment.x += q_s * CHORD * cm_wing - TAIL_ARM * tail_force

	# As velocidades laterais locais do estabilizador incorporam o
	# amortecimento de guinada. Não se aplica outro Cnr ao mesmo efeito.
	var side_speed := v.x - yaw_rate * TAIL_ARM + roll_rate * 0.52
	var fin_arm := Vector3(0.0, 0.52, TAIL_ARM)
	if bent:
		fin_arm += cell.fin_offset
		side_speed = (v + f.omega.cross(fin_arm)).dot(cell.fin_axis)
	var tail_speed := sqrt(speed_xz * speed_xz + side_speed * side_speed)
	var fin_force: float = -0.5 * rho * S * 0.244 * tail_speed * side_speed
	fin_force -= (q_s + 2.45 * powered) * 0.063 * f.rudder
	fin_force *= tail_health
	if bent:
		var reaction: Vector3 = cell.fin_axis * (fin_force * cell.fin_scale)
		force += reaction
		force.x -= 0.5 * rho * S * speed * v.x * 0.094
		moment += fin_arm.cross(reaction)
	else:
		force.x += fin_force - 0.5 * rho * S * speed * v.x * 0.094
		moment.y += TAIL_ARM * fin_force
		moment.z -= 0.52 * fin_force
	# Torque e assimetria da hélice, parcialmente compensados em cruzeiro.
	var compensation := 1.0 - smoothstep(25.0, 62.0, speed) * 0.91
	var slipstream := powered * compensation
	moment.y += slipstream * (0.044 + 0.46 * clampf(alpha, 0.0, 0.24))
	if f.dynamic_propulsion:
		# Aceleração do eixo, parcela não compensada da reação do ar e
		# precessão do rotor. O eixo aponta para a frente, como a tração.
		var axis: Vector3 = cell.thrust_axis if cell.active else Vector3.FORWARD
		# Com o rotor parado aproximamos o disco por uma resistência axial.
		var wake := 0.30 * compensation * smoothstep(0.0, 360.0, f.rpm)
		roll_torque = shaft_torque - blade_torque * (1.0 - wake)
		moment -= axis * roll_torque + f.omega.cross(axis * spin)
	else:
		roll_torque = slipstream * 0.059
		moment.z += roll_torque
	force -= v * (0.5 * rho * S * speed * (0.072 * f.damage[&"fuselage"] + 0.05 * f.damage[&"engine"]))
