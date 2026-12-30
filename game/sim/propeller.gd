# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Hélice de passo fixo e motor solidários. As variáveis n e s são em s⁻¹.
## O estado de rotação permanece em Flight.rpm para a caixa-preta.

const DIAMETER := 1.9304
const D4 := DIAMETER * DIAMETER * DIAMETER * DIAMETER
const D5_TAU := D4 * DIAMETER / TAU
const INERTIA := 1.45
const RHO0 := 1.225
const RATED_NM := 180.0 * 745.7 / (45.0 * TAU)
const IDLE_NM := 40.0
const IDLE_N := 11.35
const PUMPING := 5.0
const MAX_N := 70.0
# Hipóteses do mapa fora da faixa nominal. A dimensão da alimentação
# acompanha a versão do motor, com 20% de margem no fluxo de referência.
const SUPPLY_LPH := 1.20 * 49.0
const BRAKE_EFFICIENCY := .36
const Bay := preload("res://sim/engine_bay.gd")
const W_PER_LPH := Bay.FUEL_KG_L * Bay.HEAT_VALUE / 3600.
const CT0 := 0.09408
const CT1 := -0.002
const CT2 := -0.0888
const CP0 := 0.05921
const CP2 := -0.02565
const BREAK := 1.25
const KT_HIGH := CT0 * BREAK * BREAK + CT1 * BREAK + CT2
const KP_HIGH := CP0 * BREAK * BREAK + CP2
const DT_HIGH := 2.0 * CT0 * BREAK + CT1
const DP_HIGH := 2.0 * CP0 * BREAK


class Mount:
	# O diâmetro preserva C_T e C_P no mesmo avanço geométrico.
	# O padrão também é usado pelo avião em voo.
	var diameter := DIAMETER
	var d4 := D4
	var d5_tau := D5_TAU
	var inertia := INERTIA
	var rating := 180.*745.7
	var ratio := 1.

	func configure(watts: float, meters: float, kg_m2: float) -> void:
		rating = clampf(watts,60000.,180000.)
		ratio = rating/(180.*745.7)
		inertia = clampf(kg_m2,.6,3.)
		diameter = clampf(meters,1.68,2.12)
		d4 = diameter * diameter * diameter * diameter
		d5_tau = d4*diameter/TAU


static func wake_speed(thrust: float, axial: float, rho: float, diameter := DIAMETER) -> float:
	# Acréscimo de velocidade na esteira distante do disco atuador.
	var area := 0.25 * PI * diameter * diameter
	return sqrt(axial * axial + 2.0 * maxf(0.0, thrust) / (rho * area)) - axial


static func _blend(a: float, b: float, ma: float, mb: float, t: float) -> float:
	# Hermite cúbico, com derivadas em relação ao intervalo unitário.
	return a + t * (ma + t * (3.0 * (b - a) - 2.0 * ma - mb + t * (ma + mb - 2.0 * (b - a))))


static func loads(n: float, s: float, rho: float, mount: Mount = null) -> Vector2:
	# X é tração em N. Y é torque resistente em N m, negativo em autorrotação.
	# O polinômio em n e s equivale a n² C(J). Nunca dividimos por n.
	var d4 := mount.d4 if mount else D4
	var d5 := mount.d5_tau if mount else D5_TAU
	if s < 0.0:
		# Vento de cauda. O disco parado opõe-se ao escoamento; com o
		# eixo em movimento há torque resistente adicional. Não estender
		# a curva de avanço normal ao quadrante de fluxo reverso.
		return Vector2(rho * d4 * (CT0*n*n + CT1*n*s + 0.0423*s*s),
			rho * d5 * (CP0*n*n + 0.020*s*s))
	if n >= BREAK * s:
		var n2 := n * n
		var s2 := s * s
		return Vector2(rho * d4 * (CT0 * n2 + CT1 * n * s + CT2 * s2),
				rho * d5 * (CP0 * n2 + CP2 * s2))
	# Na passagem de tração para freio usamos lambda = 1/J e K = C/J².
	var ratio := n / s
	var kt: float
	var kp: float
	if ratio >= 0.95:
		var x := (ratio - 0.95) / 0.30
		kt = _blend(-0.022, KT_HIGH, 0.30 * 0.30, DT_HIGH * 0.30, x)
		kp = _blend(0.026, KP_HIGH, 0.14 * 0.30, DP_HIGH * 0.30, x)
	elif ratio > 0.80:
		var x := (ratio - 0.80) / 0.15
		kt = _blend(-0.0423, -0.022, 0.0, 0.30 * 0.15, x)
		kp = _blend(-0.0315, 0.026, 0.0, 0.14 * 0.15, x)
	else:
		kt = -0.0423
		kp = -0.0315 - 0.004 * (0.80 - ratio) * (0.80 - ratio)
	return Vector2(rho * d4 * kt, rho * d5 * kp) * (s * s)


static func admission(power: float) -> float:
	var shape := lerpf(-0.02, 0.11, smoothstep(0.1, 0.34, power))
	return power * (1.0 + shape * (1.0 - power))


static func fuel_rate(power: float,rho: float) -> float:
	# Vazão do conjunto de série. Aplicar a razão de potência da
	# instalação ao combustível e ao torque depois da interpolação.
	return minf(SUPPLY_LPH,4.0 + 45.0 * power * (rho / RHO0))


static func engine(n: float, power: float, rho: float, running: bool, start: bool, mount: Mount = null) -> float:
	if not running:
		# Compressão e atrito resistente perto da parada.
		var friction := -37.0 - n - 12.0 * (1.0 - smoothstep(1.0, 8.0, n))
		return maxf(friction, 18.0 * (4.33 - n)) if start else friction
	# Torque líquido no eixo. A curva do acelerador representa a admissão.
	# Ao pegar, aproximar a potência de marcha lenta até a rotação nominal.
	# A limitação de torque evita divisão singular perto de zero.
	var idle := IDLE_NM * clampf(IDLE_N / maxf(n, 1.0), 1.0, 2.0)
	var torque := lerpf(idle, RATED_NM, admission(power)) * pow(rho / RHO0, 1.1)
	# A borboleta quase fechada restringe a admissão em alta rotação.
	var net := torque - PUMPING * maxf(0.0, n - IDLE_N) * (1.0 - smoothstep(0.0, 0.12, power))
	# O rendimento não pode crescer indefinidamente com a rotação ou a
	# densidade. A resistência adicional fora de regime atua no eixo,
	# antes da integração. Não há governador nem correção direta das rpm.
	var available := fuel_rate(power,rho)*W_PER_LPH*BRAKE_EFFICIENCY
	var over := maxf(0.,n-45.)
	net = minf(net,available/(TAU*maxf(1.,n))) - .25*over*over
	return net*mount.ratio if mount else net


static func advance(f, start: bool, dt: float) -> float:
	if f.detached.prop or f.detached.engine or f.in_water:
		return 0.0
	var n: float = f.rpm / 60.0
	var s: float = -f.air_local.z / f.rotor.diameter
	var torque := engine(n, f.power, f.rho, f.engine_running, start,f.rotor)
	var resistant := loads(n, s, f.rho,f.rotor).y
	return 60.0 * clampf(n + dt * (torque - resistant) / (TAU * f.rotor.inertia), 0.0, MAX_N)


static func predicted_thrust(f, horizon: float) -> float:
	# Apenas para a referência de trajetória do assistente. A projeção usa
	# a aceleração do eixo e para na inversão do torque líquido.
	var current: float = f._aero.thrust
	if f.detached.prop or f.detached.engine or f.in_water:
		return current
	# Projetar a tendência da manete por um intervalo curto.
	var p := clampf(f.power + 0.25 * f._power_rate, 0.0, 1.0)
	var torque: float = engine(f.rpm / 60.0, p, f.rho, f.engine_running, false,f.rotor) - f._aero.blade_torque
	if absf(torque) < 0.1:
		return current
	var s: float = -f.air_local.z / f.rotor.diameter
	var n := clampf(f.rpm / 60.0 + horizon * torque / (TAU * f.rotor.inertia), 0.0, MAX_N)
	var future := loads(n, s, f.rho,f.rotor)
	var next := engine(n, p, f.rho, f.engine_running, false,f.rotor) - future.y
	if next * torque < 0.0:
		return lerpf(current, future.x, torque / (torque - next))
	return future.x


static func equilibrium(u: float, rho: float, power: float, running: bool, start: bool, mount: Mount = null) -> float:
	# Apenas na inicialização. O voo utiliza a equação diferencial do eixo.
	var s := u / (mount.diameter if mount else DIAMETER)
	var low := 0.0
	var high := MAX_N
	for i in 30:
		var n := (low + high) * 0.5
		if engine(n, power, rho, running, start,mount) > loads(n, s, rho,mount).y:
			low = n
		else:
			high = n
	return 60.0 * low


static func throttle_for(u: float, rho: float, thrust: float, mount: Mount = null) -> float:
	# Inverte a tração e a curva de torque no equilíbrio de partida.
	var s := u / (mount.diameter if mount else DIAMETER)
	var low := 0.0
	var high := MAX_N
	for i in 26:
		var n := (low + high) * 0.5
		if loads(n, s, rho,mount).x < thrust:
			low = n
		else:
			high = n
	var rate := low
	var torque := loads(rate, s, rho,mount).y
	low = 0.0
	high = 1.0
	for i in 26:
		var p := (low + high) * 0.5
		if engine(rate, p, rho, true, false,mount) < torque:
			low = p
		else:
			high = p
	return low
