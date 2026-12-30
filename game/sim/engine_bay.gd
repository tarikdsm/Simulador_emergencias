# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Cofre do motor a pistão. Modelo térmico concentrado do trecho de escape
## perto da linha de injeção. Não confundir temperatura do metal com EGT.
const FUEL_KG_L := 0.72
const HEAT_VALUE := 43.0e6
const CAPACITY := 2400.0
const HOT_K := 623.15
const MIN_FILM_KG := 0.00085
const IGNITION_S := 0.12
const LEAK_L_S := 0.0065
const FIRE_SEED := 0.025
const FULL_BURN_KG_S := 0.004
# Aos 4 g/s de referência, 18 kW dos 172 kW químicos atingem o metal.
const FIRE_TRANSFER := 18000.0 / (FULL_BURN_KG_S * HEAT_VALUE)
const DAMAGE_PER_KG := 0.023 / FULL_BURN_KG_S


## Intensidade instantânea para a indicação e o ajuste estacionário.
## No passo dinâmico, somente a massa devolvida por advance gera calor,
## reduz a potência e causa avaria. A última fração pode ser menor.
static func active_fraction(f) -> float:
	if f.fire<=0. or f.ignition_s<IGNITION_S or f.detached.engine or f.in_water: return 0.
	return minf(f.fire,smoothstep(.22,.70,f.rho))


static func reset(f) -> void:
	f.line_source = &""
	f.line_flow_lps = 0.0
	f.film_kg = 0.0
	f.ignition_s = 0.0
	f.fire = 0.0
	f.exhaust_k = f.air_temperature()
	# No ar o motor já operava estabilizado antes do início do cenário.
	if not f.on_ground and f.engine_running:
		heat(f, 0.0, 0.0, true)


## Integrar depois de repartir o combustível do passo entre motor e perdas.
static func heat(f, dt: float, burned_kg: float, equilibrium := false) -> void:
	var ambient: float = f.air_temperature()
	var flow: float = f._burn_rate() if equilibrium else f.fuel_flow_lph
	var chemical := flow * (FUEL_KG_L * HEAT_VALUE / 3600.0)
	var flame_w := burned_kg * HEAT_VALUE * FIRE_TRANSFER / dt if dt > 0.0 else 0.0
	var hot_gas := ambient + 620.0 + 230.0 * float(f.power)
	var hot_transfer := chemical * 0.19 / (hot_gas - ambient)
	var slip := maxf(0.0, -f.air_local.z) + 0.004 * float(f.rpm)
	var cooling := 18.0 + 4.6 * sqrt(slip * f.rho / 1.225)
	var transfer := hot_transfer + cooling
	var target := ambient + (0.19 * chemical + flame_w) / transfer
	f.exhaust_k = target if equilibrium else lerpf(f.exhaust_k,target,1.0 - exp(-dt * transfer / CAPACITY))


static func rupture(f, source: StringName) -> void:
	if f.detached.engine or f.line_source != &"": return
	f.line_source = source
	f.failures[&"fuel_line"] = true
	f.events.append(f._event(&"failure",&"fuel_line",f.position - f.basis.z * 1.65,1.0,source))


## Devolve somente a massa efetivamente queimada no cofre neste passo.
static func advance(f, feeding: bool, dt: float) -> float:
	var burned_kg := 0.0
	f.line_flow_lps = 0.0
	if f.line_source == &"" and f.fire <= 0.0: return 0.0
	var previous: float = f.fire
	var point: Vector3 = f.position - f.basis.z * 1.65
	if f.in_water or f.detached.engine:
		f.film_kg = 0.0
		f.fire = 0.0
		f.ignition_s = 0.0
	else:
		# Linha a jusante do controle de mistura. A bomba mecânica precisa
		# de rotação. A auxiliar precisa de alimentação elétrica.
		var pump := 1.0 if f.pump and f.volts > 0.0 else smoothstep(100.0, 700.0, f.rpm)
		if feeding and f.line_source != &"":
			var flow := LEAK_L_S * pump * smoothstep(0.075,0.73,f.mixture)
			f.line_flow_lps = minf(flow, f.fuel_l / dt)
		f.film_kg += dt * FUEL_KG_L * f.line_flow_lps
		var wash := 0.39 + 0.008 * float(f.air_local.length())
		f.film_kg *= exp(-dt * wash)
		var oxygen := smoothstep(0.22,0.70,f.rho)
		# Se a película secou, a luminosidade residual sozinha não pode
		# reacender o combustível que chega ao reabrir a válvula.
		if f.ignition_s < IGNITION_S:
			var ignitable: bool = oxygen >= FIRE_SEED and f.line_flow_lps > 0.0 \
					and f.film_kg >= MIN_FILM_KG and f.exhaust_k >= HOT_K
			f.ignition_s = f.ignition_s + dt * oxygen if ignitable else 0.0
			if f.ignition_s >= IGNITION_S:
				f.fire = maxf(f.fire, FIRE_SEED)
				if previous <= 0.0:
					f.failures[&"fire"] = true
					f.events.append(f._event(&"ignition",&"engine",point,f.fire,&"hot_exhaust"))
		if f.fire > 0.0:
			# Uma alimentação residual pode sustentar só parte da chama.
			# Abaixo da intensidade inicial ela se apaga. O decaimento visual
			# não provoca aquecimento nem avaria sem combustível ou oxigênio.
			var full := dt * FULL_BURN_KG_S
			var target := minf(oxygen, f.film_kg / full)
			if target < FIRE_SEED or f.ignition_s < IGNITION_S:
				target = 0.0
			f.fire = move_toward(f.fire, target, dt * (0.43 if target > f.fire else 0.61))
			if f.ignition_s >= IGNITION_S:
				burned_kg = minf(f.film_kg, full * minf(f.fire, oxygen))
				f.film_kg -= burned_kg
				f.strike(&"engine", point, burned_kg * DAMAGE_PER_KG, &"fire")
				if target <= 0.0:
					f.ignition_s = 0.0
	if previous > 0.0 and f.fire <= 0.0:
		f.failures.erase(&"fire")
		f.events.append(f._event(&"extinction",&"engine",point,0.0,&"fire"))
	return burned_kg
