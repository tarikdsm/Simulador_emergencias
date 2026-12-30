# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Balanço do cofre e do eixo. O suporte mantém fixas a altura e a velocidade
## relativa ao ar, sem repor combustível. Hipóteses e unidades em docs/motores.md.
const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const Bay := Flight.EngineBay
const Propeller := Flight.Propeller
const HZ := 120
const DT := 1.0 / HZ
var checks := 0
var failures := 0


func _init() -> void:
	_tank()
	_dry()
	for mixture: float in [0., .075001, .08, .15, .30, 1.]:
		_flame(mixture)
	_feed()
	_reopen()
	print("THERMAL checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		return
	failures += 1
	if failures <= 10:
		printerr("FAIL ", label)


func _aircraft() -> Flight:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP * 1000., 88.)
	return f


func _step(f: Flight, cmd: Dictionary) -> void:
	f.time_s += DT
	f.events.clear()
	f._systems(DT, cmd)


func _tank() -> void:
	var max_error := 0.
	var max_efficiency := 0.
	for line: bool in [false, true]:
		for leak: bool in [false, true]:
			var prev_rpm := 0.
			for amount: float in [0., 1.e-12, .00001, .00005, .00008, .00010, .001, .011]:
				var f := _aircraft()
				f.fuel_l = amount
				if line:
					f.fail(&"fire")
				if leak:
					f.fail(&"fuel_leak")
				var n := f.rpm / 60.
				var s := -f.air_local.z / f.rotor.diameter
				var drag := Propeller.loads(n, s, f.rho, f.rotor).y
				_step(f, {"throttle":1.})
				var engine_l := DT * f.fuel_flow_lph / 3600.
				var line_l := DT * f.line_flow_lps
				var lost := minf(1.25 * DT, maxf(0., amount - line_l)) if leak else 0.
				var error := absf(amount - f.fuel_l - engine_l - line_l - lost)
				max_error = maxf(max_error, error)
				_check(f.fuel_l >= 0. and engine_l >= 0. and error < 1.e-12, "última fração do tanque")
				# Trabalho líquido estimado no eixo por impulso, descontando
				# o torque das pás. Não contar como motor a energia do molinete.
				var torque := f.rotor.inertia * TAU * (f.rpm / 60. - n) / DT + drag
				var work := maxf(0., TAU * n * torque * DT)
				var chemical := engine_l * Bay.FUEL_KG_L * Bay.HEAT_VALUE
				_check(work <= chemical * Propeller.BRAKE_EFFICIENCY + 1.e-6, "trabalho do último passo")
				if chemical > 0.:
					max_efficiency = maxf(max_efficiency, work / chemical)
				_check(f.rpm >= prev_rpm - 1.e-6, "resposta contínua ao combustível restante")
				prev_rpm = f.rpm
	print("TANK max_error_l=%.14f max_work_ratio=%.5f" % [max_error, max_efficiency])


func _dry() -> void:
	# Inverso do desprendimento por fogo no ensaio sim_inertia.
	var f := _aircraft()
	f.fail(&"fire")
	f.damage.engine = .99999
	f.ignition_s = Bay.IGNITION_S
	f.fire = .99
	f.exhaust_k = f.air_temperature()
	var initial := f.exhaust_k
	f.step(DT, {"fuel":false})
	_check(f.fire > 0. and f.fire < .99 and f.film_kg == 0., "decaimento visual a seco")
	_check(f.damage.engine == .99999 and not f.detached.engine, "sem ruptura a seco")
	_check(f.exhaust_k == initial, "sem fonte térmica a seco")
	_check(Bay.active_fraction(f)==0., "sem indicação de chama na dissipação")


func _lit() -> Flight:
	var f := _aircraft()
	f.fail(&"fire")
	for tick in 4 * HZ:
		_step(f, {})
	_check(f.fire > .99 and f.film_kg > 0., "ruptura a quente")
	_check(Bay.active_fraction(f)>.99,"chama ativa com alimentação")
	return f


func _flame(mixture: float) -> void:
	# Cortar os magnetos isola a fonte de calor da película. A hélice
	# continua girando e aciona a bomba mecânica se a linha estiver aberta.
	var f := _lit()
	var cmd := {"ignition":false, "mixture":mixture}
	var ambient := f.air_temperature()
	var ventilation := exp(-DT * (.39 + .008 * f.air_local.length()))
	var heat_j := 0.
	var burned_kg := 0.
	var damage := float(f.damage.engine)
	var fuel := f.fuel_l
	var line_l := 0.
	var max_error := 0.
	var extinction := 0
	for tick in 6 * HZ:
		var before := f.film_kg
		var temperature := f.exhaust_k
		_step(f, cmd)
		for event in f.events:
			extinction += int(event.type == &"extinction")
		line_l += DT * f.line_flow_lps
		var wet := before + DT * f.line_flow_lps * Bay.FUEL_KG_L
		var burned := maxf(0., wet * ventilation - f.film_kg)
		burned_kg += burned
		# Inverter a troca térmica do metal com o ar para medir o calor
		# recebido, independentemente da intensidade desenhada das chamas.
		var slip := maxf(0., -f.air_local.z) + .004 * f.rpm
		var cooling := 18. + 4.6 * sqrt(slip * f.rho / 1.225)
		var gain := 1. - exp(-DT * cooling / Bay.CAPACITY)
		var energy := DT * cooling * ((f.exhaust_k - temperature) / gain + temperature - ambient)
		heat_j += energy
		max_error = maxf(max_error, absf(energy - burned * Bay.HEAT_VALUE * Bay.FIRE_TRANSFER))
	_check(not f.engine_running and f.rpm > 700. and f.fuel_flow_lph == 0., "hélice em molinete")
	_check(max_error < 1.e-6 and heat_j <= burned_kg * Bay.HEAT_VALUE, "energia por massa queimada")
	_check(absf(f.damage.engine - damage - burned_kg * Bay.DAMAGE_PER_KG) < 1.e-10, "avaria por massa")
	_check(absf(fuel - f.fuel_l - line_l) < 1.e-9, "vazamento com ignição desligada")
	if mixture <= .08:
		_check(extinction == 1 and f.fire == 0. and not f.failures.has(&"fire"), "extinção com mistura residual")
	elif mixture < 1.:
		_check(extinction == 0 and f.fire > 0. and f.fire < .4, "chama limitada pela vazão")
	else:
		_check(f.fire == 1. and f.line_flow_lps == Bay.LEAK_L_S, "chama alimentada pelo molinete")
	print("BAY mix=%.6f fire=%.4f burned_g=%.5f heat_j=%.3f max_error_j=%.10f" % [
			mixture, f.fire, burned_kg * 1000., heat_j, max_error])


func _feed() -> void:
	for pump: bool in [false, true]:
		var f := _lit()
		f.air_local = Vector3.ZERO
		f.rpm = 0.
		var cmd := {"ignition":false, "pump":pump}
		for tick in 4 * HZ:
			_step(f, cmd)
		_check(f.rpm == 0. and (f.fire > 0.) == pump, "eixo parado e bomba elétrica")
		f.battery = 0.
		for tick in 4 * HZ:
			_step(f, cmd)
		_check(f.line_flow_lps == 0. and f.fire == 0., "bomba sem energia")


func _reopen() -> void:
	for cold: bool in [true, false]:
		var f := _lit()
		for tick in 96:
			_step(f, {"fuel":false, "ignition":false})
		_check(f.fire > 0. and f.film_kg == 0. and f.ignition_s == 0., "película seca durante o decaimento")
		if cold:
			f.exhaust_k = Bay.HOT_K - 1.
		var damage := float(f.damage.engine)
		for tick in 30:
			_step(f, {"fuel":true})
		_check(f.damage.engine == damage and f.film_kg > 0., "sem reacender antes da exposição")
		_check(Bay.active_fraction(f)==0., "nova exposição ainda insuficiente")
		for tick in 2 * HZ:
			_step(f, {})
		_check((f.damage.engine == damage) == cold and (f.fire == 0.) == cold, "reabertura com e sem fonte quente")
