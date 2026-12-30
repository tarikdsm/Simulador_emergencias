extends RefCounted
## Forças em N e momentos em N m, no referencial local do avião.
## X direita, Y cima, -Z nariz. As taxas aeronáuticas (p,q,r) são (-ωz,ωx,-ωy).

const Perforation := preload("res://sim/perforation.gd")
const Propeller := preload("res://sim/propeller.gd")
const Atmosphere := preload("res://sim/atmosphere.gd")
const Structure := preload("res://sim/structure.gd")
const G := Atmosphere.G
const RHO0 := Atmosphere.RHO0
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
const PITCH_DAMPING := 11.4
const AILERON_ALPHA := 0.034
const DIHEDRAL := 0.060
const RUDDER_CY := 0.020
const FIN_CY := 0.244
const COS_30 := 0.8660254037844386
const HORIZONTAL_AREA := 3.35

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
var wake_thrust := 0.0
var advance_ratio := 0.0
var shaft_torque := 0.0
var blade_torque := 0.0
var roll_torque := 0.0


## Instrumentação opcional da balança. Não alocar amostras no voo normal.
class Balance:
	var points: Array[Dictionary] = []
	var couple := Vector3.ZERO

	func add(id: StringName, arm: Vector3, reaction: Vector3, label: String) -> void:
		points.append({"id":id, "arm":arm, "force":reaction, "label":label})


static func density(h: float) -> float:
	# Troposfera ISA, altitude geométrica em metros acima do nível médio do mar.
	return Atmosphere.standard_density(h)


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


## Ajuste indicado em nós para o módulo da velocidade relativa em m/s.
static func true_speed(indicated_kt: float, flap: float, rho: float) -> float:
	return calibrated(indicated_kt,flap)*KT*sqrt(RHO0/rho)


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
		return side * lerpf(limit, plate, smoothstep(peak, peak + 0.40, x))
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


func _panel(f, side: float, damage: float, ground_factor: float, report: Balance,
		span: Structure.Span, r: Vector3, u: Vector3, slip_sine: float) -> float:
	var part: StringName = &"wing_l" if side < 0.0 else &"wing_r"
	if f.detached[part]:
		return 0.0
	var speed_sq := u.y * u.y + u.z * u.z
	if speed_sq < 0.0001:
		return 0.0
	var plane_speed := sqrt(speed_sq)
	var a := atan2(-u.y, -u.z)
	var control: float = f.aileron * AILERON_ALPHA * (1.0 - damage)
	var local_a := a + side * (DIHEDRAL * slip_sine - control) - 0.036 * damage + span.pressure_center.w
	var flap: float = f.flaps * (1.0 - 0.44 * damage)
	var critical := critical_alpha(flap) - damage * 0.044
	var separation := smoothstep(critical, critical + 0.40, absf(local_a))
	stall_fraction = maxf(stall_fraction, separation)
	var margin := local_a - critical if local_a >= 0.0 else -local_a - deg_to_rad(17.0)
	peak_alpha = maxf(peak_alpha, margin)
	var cl := wing_cl(local_a + 0.044 * damage, flap) * (1.0 - damage * 0.9)
	# Correção do esforço de equilíbrio da cauda, normalizada por qS.
	var balance: float = (0.058 + 0.003 * flap) * CHORD / TAIL_ARM
	var cd := section_drag(cl, flap, ground_factor)
	cd = lerpf(cd, 0.078 + 1.48 * sin(a) * sin(a), separation)
	cd += 0.155 * damage + 0.050 * slip_sine ** 2
	var qs: float = 0.25 * f.rho * speed_sq * S
	var lift := qs * (cl + balance * (1.0 - separation))
	# A sustentação permanece perpendicular ao vento local, com inclinação
	# da normal dada pela flexão da semiasa do passo anterior.
	var direction := u.normalized()
	var up_axis := (Vector3(0.0, -u.z, u.y) / plane_speed).rotated(direction, -side * span.slope)
	var reaction := up_axis * lift - direction * (qs * cd)
	if side < 0.0:
		left_reaction = reaction
	else:
		right_reaction = reaction
	force += reaction
	moment += r.cross(reaction)
	if report:
		report.add(part,r,reaction,"Asa E" if side < 0.0 else "Asa D")
	if side < 0.0 and f.perforation.w > 0.0:
		var extra := Perforation.aerodynamic(f, cl + balance * (1.0 - separation), S)
		span.hole_force = extra
		left_reaction += extra
		force += extra
		moment += span.hole_arm.cross(extra)
		if report: report.add(&"hole",span.hole_arm,extra,"Abertura")
		lift -= f.hole_lift_n
	return lift


static func rudder_load(q_s: float, powered: float) -> float:
	# A parcela banhada pela hélice conserva pressão mesmo com o avião parado.
	return RUDDER_CY * q_s + 0.063 * 2.45 * powered


func evaluate(f, report: Balance = null, propeller := true) -> void:
	if report:
		report.points.clear()
		report.couple = Vector3.ZERO
	var v: Vector3 = f.air_local
	var speed := v.length()
	var rho: float = f.rho
	var flap: float = f.flaps
	var omega: Vector3 = f.omega
	var roll_rate := -omega.z
	var pitch_rate := omega.x
	var speed_xz := sqrt(v.y * v.y + v.z * v.z)
	var incidence := atan2(-v.y, -v.z)
	var sideslip := atan2(v.x, speed_xz)
	alpha = incidence if speed_xz > 0.4 else 0.0
	beta = sideslip if speed > 0.4 else 0.0
	# Os ângulos indicados ficam em zero quase sem vento. Para calcular
	# as forças, suavizar essa passagem mesmo quando o corpo ainda gira.
	if speed_xz < 0.4: incidence *= smoothstep(0.0, 0.4, speed_xz)
	if speed < 0.4: sideslip *= smoothstep(0.0, 0.4, speed)
	var slip_sine := sin(sideslip)
	var q_s := 0.5 * rho * S * speed_xz * speed_xz
	var powered := 0.0
	var spin := 0.0
	thrust = 0.0
	advance_ratio = 0.0
	shaft_torque = 0.0
	blade_torque = 0.0
	if propeller and not (f.detached[&"prop"] or f.detached[&"engine"]):
		if f.dynamic_propulsion:
			if not f.in_water:
				var n: float = f.rpm / 60.0
				var rotor: Propeller.Mount = f.rotor
				var s := -v.z / rotor.diameter
				var loads := Propeller.loads(n, s, rho,rotor)
				advance_ratio = s / n if n > 0.0 else 0.0
				thrust = loads.x
				powered = maxf(0.0, thrust)
				if s < 0.0: powered = maxf(0.0,thrust-Propeller.loads(0.,s,rho,rotor).x)
				spin = rotor.inertia * TAU * n
				blade_torque = loads.y
				shaft_torque = Propeller.engine(n, f.power, rho, f.engine_running, f._starter_s > 0.0,rotor) if n > 0.0 else blade_torque
		else:
			var power: float = f.power
			powered = max_thrust(-v.z, rho) * power
			var prop_drag := WINDMILL_CD * (1.0 - smoothstep(0.0, 0.4, power))
			if f.engine_running:
				prop_drag *= 0.71
			thrust = powered - 0.5 * rho * S * prop_drag * absf(v.z) * (-v.z)
	wake_thrust = powered
	force = Vector3.FORWARD * thrust
	moment = Vector3.ZERO
	var cell = f._frame
	if cell.active and not f.detached[&"engine"]:
		force = cell.thrust_axis * thrust
		moment = cell.thrust_arm.cross(force)
	if report and propeller:
		report.add(&"thrust",cell.thrust_arm if cell.active else Vector3(0,0,-2.30),force,"Hélice")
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
		f.hole_delta_pa = 0.0
		f._structure.left.hole_force = Vector3.ZERO
	# Os mesmos braços e velocidades locais alimentam a sustentação
	# e a repartição do arrasto entre as asas e a empenagem.
	var left: Structure.Span = f._structure.left
	var right: Structure.Span = f._structure.right
	var lc := left.pressure_center
	var rc := right.pressure_center
	var left_arm := Vector3(-SEMI_ARM + lc.x, lc.y, lc.z)
	var right_arm := Vector3(SEMI_ARM + rc.x, rc.y, rc.z)
	var left_flow := v + omega.cross(left_arm)
	var right_flow := v + omega.cross(right_arm)
	left_lift = _panel(f, -1.0, left_damage, ground_factor, report, left, left_arm, left_flow, slip_sine)
	right_lift = _panel(f, 1.0, f.damage[&"wing_r"], ground_factor, report, right, right_arm, right_flow, slip_sine)
	# Os dois painéis médios perdem a derivada de rolagem juntos. Nas pontas
	# com torção negativa e na empenagem ainda há pressão contra a rotação.
	# Parcela residual de Clp no estol, dissipa trabalho nos dois sentidos.
	if not f.detached.wing_l and not f.detached.wing_r:
		var residual := smoothstep(-0.055, 0.025, peak_alpha)
		var damping := residual * 0.15 * q_s * SPAN * roll_rate * SPAN / maxf(6.0, 2.0 * speed)
		moment.z += damping
		if report: report.couple.z += damping

	# A empenagem horizontal equilibra o momento próprio da asa. Aplicar a
	# força na cauda também altera a força normal durante manobras bruscas.
	var tail_health: float = 0.0 if f.detached[&"tail"] else 1.0 - 0.87 * f.damage[&"tail"]
	var cm_wing := -(0.058 + 0.003 * flap) * (1.0 - stall_fraction)
	# Com vento de cauda, +π e −π representam a mesma condição. A parcela
	# linear remanescente usa o desvio do eixo longitudinal mais próximo.
	var tail_alpha := incidence if v.z <= 0.0 else atan2(-v.y, v.z)
	if v.z > 0.0 and speed_xz < 0.4: tail_alpha *= smoothstep(0.0, 0.4, speed_xz)
	var alpha_eff := clampf(tail_alpha, -0.42, 0.42)
	var bent: bool = cell.active and not f.detached[&"tail"]
	if bent:
		alpha_eff = clampf(tail_alpha + cell.incidence, -0.42, 0.42)
	var cm := 0.021 - 0.83 * alpha_eff - 0.00075 * flap
	cm -= 0.060 * clampf(tail_alpha * 10.,-1.,1.) * stall_fraction
	var q_rate := pitch_rate * CHORD / maxf(6.0, 2.0 * speed)
	var control_cm: float = ELEVATOR_CM * f.elevator - PITCH_DAMPING * q_rate
	var control_moment := control_cm * (q_s + 1.55 * powered)
	var tail_force := -((cm - cm_wing) * q_s + control_moment) * tail_health * CHORD / TAIL_ARM
	# A reação da cauda migra da polar de equilíbrio para a pressão de
	# placa. Um vento fraco não inverte a corrente da hélice.
	var separated := smoothstep(deg_to_rad(12.0), deg_to_rad(21.0), absf(incidence))
	if powered > 0.0 and separated > 0.0:
		var wash := Propeller.wake_speed(powered, maxf(0.0, -v.z), rho, f.rotor.diameter)
		separated *= smoothstep(0.04, 0.50, speed_xz / maxf(0.01, wash))
	var free_plate := smoothstep(deg_to_rad(21.0), deg_to_rad(36.0), absf(incidence))
	var arm := Vector3.BACK * TAIL_ARM
	var normal := Vector3.UP
	if bent:
		arm += cell.elevator_offset
		normal = cell.elevator_axis
	# A rotação pode inverter o escoamento da cauda antes do vento no CG.
	# Entre 30° e 60° locais, a placa prevalece mesmo com o nariz alinhado.
	var u := v + omega.cross(arm)
	var aft := Vector3.BACK.slide(normal).normalized() if bent else Vector3.BACK
	var axial := -u.dot(aft)
	var crossflow := u.dot(normal)
	var chord_speed := sqrt(axial * axial + crossflow * crossflow)
	var local_mix := 1.0 - smoothstep(0.5, COS_30, axial / maxf(0.0001, chord_speed))
	var weight_h := maxf(separated, local_mix)
	var blown := -control_cm * (1.55 * powered) * tail_health * CHORD / TAIL_ARM
	var shield := 1.0
	var jet := 0.0
	if powered > 0.0 and (axial < 0.0 or separated > 0.0):
		jet = Propeller.wake_speed(powered, maxf(0.0, axial), rho, f.rotor.diameter)
		shield = 1.0 - smoothstep(0.25, 1.0, -axial / maxf(0.001, jet))
	var combined := Vector3.ZERO
	if weight_h < 1.0:
		# Conservar a componente normal calibrada, perpendicular ao vento
		# local. A parcela alimentada pela hélice tem fonte de energia própria.
		var lift := normal + aft * (crossflow / maxf(0.0001, axial))
		combined = lift * ((tail_force - blown) * (1.0 - weight_h))
	combined += normal * (shield * blown * (1.0 - separated))
	if weight_h > 0.0:
		# A pressão reage à mesma normal defletida usada para medir o
		# fluxo incidente. Sem jato, o trabalho é proporcional a −vn².
		var delta: float = f.elevator * 0.14
		var sd := sin(delta)
		var cd := cos(delta)
		var pressure_axis := normal - aft * (sd / cd)
		var vn := crossflow * cd + axial * sd
		var dynamic := vn * sqrt(vn * vn + axial * axial)
		var stress := dynamic * weight_h
		if powered > 0.0 and separated > 0.0:
			var mixed := vn + (0.45 * jet) * sd
			stress += (mixed * sqrt(mixed * mixed + axial * axial) - dynamic) * shield * separated
		combined -= pressure_axis * (0.5 * rho * HORIZONTAL_AREA * 1.64 * tail_health * stress)
	var tail_axial := combined.z * (1.0 - free_plate) * (1.0 - local_mix)
	if bent: combined *= cell.elevator_scale
	force += combined
	moment.x += q_s * CHORD * cm_wing
	moment += arm.cross(combined)
	if report:
		report.add(&"elevator", arm, combined, "Profundor")
		report.couple.x += q_s * CHORD * cm_wing

	var fin_arm := Vector3(0.0, 0.52, TAIL_ARM)
	var fin_normal := Vector3.RIGHT
	if bent:
		fin_arm += cell.fin_offset
		fin_normal = cell.fin_axis
	var local_fin := v + omega.cross(fin_arm)
	var fin_chord := Vector3.BACK.slide(fin_normal).normalized() if bent else Vector3.BACK
	var along := -local_fin.dot(fin_chord)
	var slip := local_fin.dot(fin_normal)
	var tail_speed := sqrt(speed_xz * speed_xz + slip * slip)
	# Um vento transversal, ou a rotação da deriva com o CG parado,
	# também invalida a aproximação de pressão a partir da velocidade do CG.
	var section := sqrt(slip * slip + along * along)
	var coherence := minf(along, tail_speed) / maxf(0.0001, maxf(section, tail_speed))
	var weight_f := maxf(free_plate, 1.0 - smoothstep(0.5, COS_30, coherence))
	var fin_reaction := Vector3.ZERO
	var rudder_axial := 0.0
	if weight_f < 1.0:
		# Expressar a autoridade calibrada do leme pela inclinação
		# equivalente da normal. A reação axial fecha o balanço de potência.
		var q_fin := q_s * (1.0 - separated) + 0.5 * rho * S * v.z * v.z * separated
		var pressure := 0.5 * rho * S * FIN_CY * tail_speed
		var command: float = RUDDER_CY * q_fin * f.rudder
		var fin_force := -pressure * slip - command
		var tilt := command / maxf(0.0001, pressure * along)
		var shift := -tilt * fin_force * tail_health
		fin_reaction = fin_normal * (fin_force * tail_health) + fin_chord * shift
		rudder_axial = fin_chord.z * shift * (1.0 - weight_f)
	if weight_f > 0.0:
		# Fora da polar, só as componentes no plano da seção geram
		# pressão. O comando troca de sinal com o vento de cauda.
		var tilt: float = RUDDER_CY / FIN_CY * f.rudder
		var pressure := 0.5 * rho * S * FIN_CY * section * (slip + along * tilt)
		var plate := -(fin_normal - fin_chord * tilt) * pressure
		fin_reaction = fin_reaction.lerp(tail_health * plate, weight_f)
	if powered > 0.0:
		var shielding := 1.0
		if along < 0.0:
			var wash_speed := Propeller.wake_speed(powered, 0.0, rho, f.rotor.diameter)
			shielding = 1.0 - smoothstep(0.25, 1.0, -along / maxf(0.001, wash_speed))
		fin_reaction -= fin_normal * (0.063 * 2.45 * powered * f.rudder * tail_health * shielding)
	if bent: fin_reaction *= cell.fin_scale
	force += fin_reaction
	force.x -= 0.5 * rho * S * speed * v.x * 0.094
	moment += fin_arm.cross(fin_reaction)
	if report: report.add(&"fin", fin_arm, fin_reaction, "Deriva")

	# A polar de arrasto foi calibrada para o avião completo. Redistribuir
	# a parcela axial já incluída nela, sem tornar ativa nenhuma semiasa.
	# A carga da abertura tem braço próprio e fica fora dessa repartição.
	if not bent and not f.detached.wing_l and not f.detached.wing_r and v.z < -1.0:
		var forward := minf(-v.z, minf(-left_flow.z, -right_flow.z))
		var phase := smoothstep(1.0, 5.0, forward)
		var share := 0.5 * (tail_axial + rudder_axial)
		var left_force := left_reaction - left.hole_force if f.perforation.w > 0.0 else left_reaction
		if share > 0.0:
			var available := minf(-left_force.dot(left_flow) / maxf(1.0, -left_flow.z),
					-right_reaction.dot(right_flow) / maxf(1.0, -right_flow.z))
			share *= 1.0 - smoothstep(0.65, 1.0, share / maxf(0.0001, available))
		share *= phase
		left_reaction.z -= share
		right_reaction.z -= share
		force.z -= 2.0 * share
		moment += (left_arm + right_arm).cross(Vector3.FORWARD * share)
		# Conservar o momento de arfagem da polar durante a transferência.
		var delta_x := (left_arm.y + right_arm.y) * share - fin_arm.y * rudder_axial * phase
		moment.x += delta_x
		if report:
			report.couple.x += delta_x
			for surface in report.points:
				if surface.id == &"wing_l": surface.force = left_force + Vector3.FORWARD * share
				if surface.id == &"wing_r": surface.force = right_reaction

	# Torque e assimetria da hélice, parcialmente compensados em cruzeiro.
	var compensation := 1.0 - smoothstep(25.0, 62.0, speed) * 0.91
	var slipstream := powered * compensation
	var before_rotor := moment
	moment.y += slipstream * (0.044 + 0.46 * clampf(incidence, 0.0, 0.24)*smoothstep(0.,5.,-v.z))
	if f.dynamic_propulsion:
		# Aceleração do eixo, parcela não compensada da reação do ar e
		# precessão do rotor. O eixo aponta para a frente, como a tração.
		var axis: Vector3 = cell.thrust_axis if cell.active else Vector3.FORWARD
		# Com o rotor parado aproximamos o disco por uma resistência axial.
		var wake := 0.30 * compensation * smoothstep(0.0, 360.0, f.rpm)
		roll_torque = shaft_torque - blade_torque * (1.0 - wake)
		moment -= axis * roll_torque + omega.cross(axis * spin)
	else:
		roll_torque = slipstream * 0.059
		moment.z += roll_torque
	var body_drag: Vector3 = v * (0.5 * rho * S * speed * (0.072 * f.damage[&"fuselage"] + 0.05 * f.damage[&"engine"]))
	force -= body_drag
	if report:
		report.couple += moment - before_rotor
		report.add(&"body", Vector3.ZERO, -body_drag - Vector3.RIGHT * (0.5 * rho * S * speed * v.x * 0.094),"Fuselagem")
