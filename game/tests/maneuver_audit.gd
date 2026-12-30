# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Manobras em ar livre, sem cena. Protocolo, sinais e limites em docs/manobras.md.
const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const HZ := 120
const DT := 1.0 / HZ
const SPAWN := Vector3(0, 1400, 0)
# Nome, comando normalizado de arfagem, rolagem e guinada, duração em s.
const CASES := [
	["usual", Vector3(.16, .33, .04), 1.5],
	["banco", Vector3(.05, .58, 0.), 2.5],
	["cabra", Vector3(1., 0., 0.), 10.],
	["pica", Vector3(-1., 0., 0.), 6.],
	["espiral", Vector3(.83, .5, 0.), 7.],
	["cruzado", Vector3(.77, .68, -.7), 7.],
	["extremo", Vector3.ONE, 7.],
	["negativo", Vector3(-1., -1., -.75), 5.],
]
var checks := 0
var failures := 0


func _init() -> void:
	_pulses()
	_polar()
	_mirror()
	_crosswind()
	var full := "completo" in OS.get_cmdline_user_args()
	_transitions(full)
	_matrix(false, full)
	_matrix(true, full)
	print("MANEUVERS checks=%d failures=%d completo=%s" % [checks, failures, full])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		return
	failures += 1
	if failures <= 10:
		printerr("FAIL ", label)


func _aircraft(kt: float, wind := 0.) -> Flight:
	var env := Env.new()
	env.air.x = wind
	var f := Flight.new(env)
	f.reset(SPAWN, kt)
	return f


func _pulses() -> void:
	# As taxas locais são contínuas mesmo quando os ângulos de Euler mudam de ramo.
	for assisted: bool in [false, true]:
		for kt: int in [65, 85, 120]:
			for axis: String in ["pitch", "roll", "yaw"]:
				for side: float in [-1., 1.]:
					var f := _aircraft(kt)
					var cmd := {"assisted":assisted}
					cmd[axis] = .4 * side
					for tick in 60:
						f.step(DT, cmd)
					var rate := f.omega.x
					if axis == "roll":
						rate = -f.omega.z
					if axis == "yaw":
						rate = -f.omega.y
					_check(side * rad_to_deg(rate) > .5,
							"pulso %s %d KIAS sinal %d assistido %s" % [axis, kt, side, assisted])


func _polar() -> void:
	# O estol pode liberar uma autorrotação. A prova de dissipação aqui
	# usa apenas translação pura e exclui a hélice, inclusive seu sopro.
	var f := _aircraft(85.)
	for alpha: int in [-90, -55, -28, -18, -12, 0, 12, 18, 28, 55, 90]:
		f.air_local = (45. * Vector3.FORWARD).rotated(Vector3.RIGHT, -deg_to_rad(alpha))
		for elevator: float in [-1., 0., 1.]:
			f.elevator = elevator
			f._aero.evaluate(f, null, false)
			_check(f._aero.force.dot(f.air_local) < 0., "trabalho da célula %d°" % alpha)
			if absi(alpha) >= 28:
				_check(f._aero.moment.x * alpha < 0., "momento de saída do estol %d°" % alpha)
			if absi(alpha) >= 18:
				_check(f._aero.peak_alpha >= 0., "limite de sustentação %d°" % alpha)


func _mirror() -> void:
	# Controle de simetria da célula. Arrasto da hélice legada em molinete,
	# sem reação do motor nem momento giroscópico, para comparar os lados.
	var a := Flight.new(Env.new())
	var b := Flight.new(Env.new())
	for f: Flight in [a, b]:
		f.dynamic_propulsion = false
		f.reset(SPAWN, 85.)
		f.fail(&"engine")
		f.power = 0.
		f._aero.evaluate(f)
	var left := {"assisted":false, "pitch":.83, "roll":-.5, "throttle":0.}
	var right := {"assisted":false, "pitch":.83, "roll":.5, "throttle":0.}
	var mirror := Vector3(-1., 1., 1.)
	var dv := 0.
	var dw := 0.
	var stalled := false
	for tick in 10 * HZ:
		if tick == 7 * HZ:
			left = {"assisted":false}
			right = {"assisted":false}
		a.step(DT, left)
		b.step(DT, right)
		dv = maxf(dv, a.velocity.distance_to(mirror * b.velocity))
		# A velocidade angular é um pseudovetor, com paridade oposta à linear.
		dw = maxf(dw, a.omega.distance_to(-mirror * b.omega))
		stalled = stalled or (a.stalled and b.stalled)
	_check(stalled and not a.stalled and not b.stalled, "estol e alívio nos dois lados")
	_check(dv < .005 and dw < .0005, "manobras espelhadas sem torque de hélice")
	print("MIRROR dv=%.7f m/s dw=%.7f rad/s" % [dv, dw])


func _crosswind() -> void:
	var calm := _aircraft(85.)
	var east := _aircraft(85., 12.)
	var west := _aircraft(85., -12.)
	var cmd := {"assisted":false, "pitch":.77, "roll":.68, "yaw":-.7, "throttle":1.}
	var dv := 0.
	var dr := 0.
	var vertical := false
	for tick in 15 * HZ:
		if tick == 7 * HZ:
			_check(absf(calm.bank_deg) > 120., "entrada de dorso com comandos cruzados")
			cmd = {"assisted":false}
		calm.step(DT, cmd)
		if tick >= 7 * HZ and Vector2(calm.velocity.x, calm.velocity.z).length() < 2.:
			vertical = vertical or (calm.velocity.y < -55. and not calm.stalled)
		for f: Flight in [east, west]:
			f.step(DT, cmd)
			dv = maxf(dv, calm.velocity.distance_to(f.velocity - f.wind))
			dr = maxf(dr, calm.position.distance_to(f.position - f.wind * f.time_s))
	_check(dv < .01 and dr < .03, "invariância com vento lateral constante")
	_check(vertical and calm.damage.wing_l == 0. and calm.damage.wing_r == 0.,
			"mergulho quase vertical sem avaria após o estol")
	print("WIND dv=%.7f m/s dr=%.7f m" % [dv, dr])


func _transitions(full: bool) -> void:
	# O comando anterior pode estar saturado ou o avião ainda invertido ao
	# ativar a assistência. Não substituir o estado nem antecipar os atuadores.
	_takeover(85., Vector3(.60, .67, 1.), 7, false)
	_takeover(105., Vector3.RIGHT, 2, false)
	var pull := _takeover(120., Vector3.RIGHT, 2, true, 1.)
	var push := _takeover(120., Vector3.RIGHT, 2, true, -1.)
	_check(pull - push > 3., "autoridade de arfagem ao assumir a subida")
	_takeover(120., Vector3.RIGHT, 4., false)
	if full:
		_apex()
		_takeover(120., Vector3.RIGHT, 5., false)
		var pull_inv := _takeover(120., Vector3.RIGHT, 4., false, 1.)
		var push_inv := _takeover(120., Vector3.RIGHT, 4., false, -1.)
		_check(push_inv - pull_inv > 8., "cabrar de dorso abaixa o nariz")
		_takeover(105., Vector3(.77, .68, -.70), 3.5, true)
		_takeover(120., Vector3(.77, .68, -.70), 3.5, false)
		_takeover(120., Vector3.RIGHT, 3, false, 1., 3)
		_takeover(105., Vector3.RIGHT, 2, true)
		_takeover(120., Vector3.RIGHT, 2, false)
		_takeover(120., Vector3.RIGHT, 2, true)
		_takeover(85., Vector3(.60, .67, 1.), 7, true)
		for off: bool in [false, true]:
			for spec: Array in CASES:
				if spec[0] in ["cabra", "pica", "espiral", "cruzado", "extremo"]:
					_takeover(65. if spec[0] == "cabra" else 85., spec[1], int(spec[2]), off)


func _apex() -> void:
	# O avião entra na vertical com pouca velocidade. No topo, o sinal
	# aerodinâmico local pode preceder o retorno do aviso de estol.
	var f := _aircraft(105.)
	var cmd := {"assisted":false, "pitch":1., "throttle":1.}
	for tick in 4 * HZ:
		f.step(DT, cmd)
	_check(f.stalled and absf(f.bank_deg) > 90. and f.velocity.y > 30., "cabrada de 105 KIAS")
	cmd = {"assisted":true}
	var slow := INF
	var lowest := INF
	var peak := -INF
	var max_step := 0.
	var entries := 0
	var at_threshold := false
	for tick in 12 * HZ:
		var previous := f.elevator
		var stalled := f.stalled
		var below := f.cas_kt <= 18. and f._aero.peak_alpha > 0.
		f.step(DT, cmd)
		if f.stalled and not stalled:
			entries += 1
			at_threshold = below and f.cas_kt > 18. and f.aoa_deg > 30.
		slow = minf(slow, f.ias_kt)
		lowest = minf(lowest, f.aoa_deg)
		peak = maxf(peak, f.aoa_deg)
		max_step = maxf(max_step, absf(f.elevator - previous))
	_check(entries == 1 and at_threshold, "estol positivo ao voltar a cruzar 18 KCAS")
	_check(slow > 7. and lowest > -16. and peak < 70., "velocidade e incidência no topo")
	_check(max_step <= 2.7 * DT + 1.e-6, "curso do profundor no topo")
	_check(not f.crashed and not f.offset_mass and not f.stalled and absf(f.bank_deg) < 3.
			and f.ias_kt > 85., "recuperação após o topo")
	print("APEX KIAS=%.3f alpha=%.2f..%.2f entries=%d" % [slow, lowest, peak, entries])
	var pull := _apex_response(1.)
	var push := _apex_response(-1.)
	_check(pull - push > 1.3, "autoridade ao sair do dorso no topo")


func _apex_response(pitch: float) -> float:
	var f := _aircraft(105.)
	var cmd := {"assisted":false, "pitch":1., "throttle":1.}
	for tick in 4 * HZ:
		f.step(DT, cmd)
	cmd = {"assisted":true, "pitch":pitch}
	for tick in HZ:
		f.step(DT, cmd)
	return f.pitch_deg


func _takeover(kt: float, c: Vector3, seconds: float, off: bool, pulse := 0., duration := 1) -> float:
	var f := _aircraft(kt)
	if off:
		f.fail(&"engine")
	var cmd := {"assisted":false, "pitch":c.x, "roll":c.y, "yaw":c.z, "throttle":0. if off else 1.}
	for tick in roundi(seconds * HZ):
		f.step(DT, cmd)
	var label := "%d KIAS %s pane %s" % [kt, c, off]
	var upward := c == Vector3.RIGHT and seconds in [2., 3.]
	if upward:
		label += " subida %ds, pulso %.1f por %ds" % [seconds, pulse, duration]
		_check(f.stalled and f.pitch_deg > 50. and f.velocity.y > 25., "entrada em subida")
	var inverted := seconds in [3.5, 4., 5.] and (c == Vector3.RIGHT or c == Vector3(.77, .68, -.70))
	if inverted:
		label += " invertido %.1fs, pulso %.1f" % [seconds, pulse]
		_check(f.stalled and absf(f.bank_deg) > 90. and f.velocity.y > 15., "entrada invertida em " + label)
	var pedal := c == Vector3(.60, .67, 1.)
	if pedal and not off:
		_check(not f.stalled and f.velocity.y < -40. and f.pitch_deg < -70., "entrada em mergulho")
	var last_stall := 0.
	var climb := INF
	var entries := 0
	var max_step := 0.
	var peak := 0.
	var fast := 0.
	var travel := 0.
	var peak_pitch_rate := 0.
	var min_load := INF
	var min_alpha := INF
	var response := 0.
	cmd = {"assisted":true, "pitch":pulse}
	for tick in 12 * HZ:
		if tick == duration * HZ:
			response = f.pitch_deg
			cmd.pitch = 0.
		var previous := f.elevator
		var stalled := f.stalled
		f.step(DT, cmd)
		var time := (tick + 1) * DT
		if f.stalled:
			entries += int(not stalled)
			last_stall = time
		if f.velocity.y >= 0.:
			climb = minf(climb, time)
		peak = maxf(peak, f.load_g)
		min_load = minf(min_load, f.load_g)
		min_alpha = minf(min_alpha, f.aoa_deg)
		fast = maxf(fast, f.ias_kt)
		peak_pitch_rate = maxf(peak_pitch_rate, absf(f.omega.x))
		travel += absf(f.elevator - previous)
		max_step = maxf(max_step, absf(f.elevator - previous))
	_check(entries == 0 and last_stall < 1.75, "sem reestol em " + label)
	_check(peak < 3.9 and fast < 163., "carga e velocidade em " + label)
	_check(max_step <= 2.7 * DT + 1.e-6, "curso contínuo do profundor em " + label)
	_check(not f.crashed and not f.offset_mass and absf(f.bank_deg) < 3., "recuperação em " + label)
	if upward or inverted:
		_check(min_alpha > -16. and min_load > -1.5, "margem negativa em " + label)
	if pedal:
		_check(climb < 7. and travel < 2., "saída do mergulho sem oscilar em " + label)
		_check(f.damage.wing_l == 0. and f.damage.wing_r == 0., "asas íntegras em " + label)
	print("TAKEOVER %s entries=%d exit_s=%.3f climb_s=%.3f peak=%.3f g KIAS=%.2f q=%.2f travel=%.3f" % [
			label, entries, last_stall, climb, peak, fast, rad_to_deg(peak_pitch_rate), travel])
	return response


func _specific_energy(f: Flight) -> float:
	# Célula íntegra com CG na origem. A frequência da hélice é relativa à
	# fuselagem e a componente de rotação rígida já está no tensor.
	var n := TAU * f.rpm / 60.
	var rotor := .5 * f.rotor.inertia * n * (n - 2. * f.omega.z)
	var spin := .5 * f.omega.dot(f.tensor * f.omega)
	return .5 * f.velocity.length_squared() + f.gravity * f.position.y + (spin + rotor) / f.mass


func _matrix(assisted: bool, full: bool) -> void:
	var cases := 0
	var ticks := 0
	var stalls := 0
	var damaged := 0
	var overspeeds := 0
	var min_vh := INF
	var max_dvh := 0.
	var max_res := 0.
	var max_angular := 0.
	var max_recovery := 0.
	var max_gain := -INF
	var min_alpha := INF
	var max_alpha := -INF
	for off: bool in [false, true]:
		for kt: int in [65, 85, 105, 120]:
			for spec: Array in CASES:
				var name_: String = spec[0]
				if not full:
					var short := (name_ == "cabra" and kt == 65 and not off) \
							or (name_ == "pica" and kt == 105 and off) \
							or (name_ == "extremo" and kt == 105 and off) \
							or (name_ == "negativo" and kt == 120 and not off)
					if not short:
						continue
				var f := _aircraft(kt)
				if off:
					f.fail(&"engine")
				var c: Vector3 = spec[1]
				var cmd := {"assisted":assisted, "pitch":c.x, "roll":c.y, "yaw":c.z,
						"throttle":0. if off else 1.}
				var hold := roundi(spec[2] * HZ)
				var last_stall := -1
				var negative := false
				var over := false
				var vh := INF
				var vy := 0.
				var peak_step := -1
				var low_steps := 0
				var crossing := Vector2.ZERO
				var track := not assisted and ((kt==105 and off and name_=="pica") or (kt==85 and not off and name_=="cruzado"))
				var peak_last := 0.
				var label := "%s %d KIAS pane %s assistido %s" % [name_, kt, off, assisted]
				for tick in hold + 8 * HZ:
					if tick == hold:
						cmd = {"assisted":assisted}
					var v := f.velocity
					var pose := f.basis
					var w := f.omega
					var e := _specific_energy(f) if off and tick >= hold else 0.
					f.step(DT, cmd)
					if f.on_ground or f.offset_mass or f.crashed:
						_check(false, "contato ou ruptura em " + label)
						break
					ticks += 1
					if off and tick >= hold:
						max_gain = maxf(max_gain, _specific_energy(f) - e)
					var delta := (pose * f._aero.force / f.mass + Vector3.DOWN * f.gravity) * DT
					var angular := (f._aero.moment - w.cross(w * f.inertia)) / f.inertia * DT
					var dv := f.velocity - v
					max_res = maxf(max_res, (dv - delta).length())
					max_angular = maxf(max_angular, (f.omega - w - angular).length())
					max_dvh = maxf(max_dvh, Vector2(dv.x, dv.z).length())
					var horizontal := Vector2(f.velocity.x, f.velocity.z).length()
					if horizontal < vh:
						vh = horizontal
						vy = f.velocity.y
						if track:
							peak_step = tick+1
							crossing = Vector2(f.aoa_deg,f.ias_kt)
					if track:
						if horizontal<1.: low_steps += 1
						if tick==hold-1 or tick==13*HZ:
							print("PASS ",name_," t=",(tick+1)*DT," h=",horizontal," bank=",f.bank_deg)
					if f.stalled:
						last_stall = tick
						negative = negative or f.aoa_deg < 0.
					over = over or f.overspeed
					if tick >= hold + 7 * HZ:
						peak_last = maxf(peak_last, f.omega.length())
					min_alpha = minf(min_alpha, f.aoa_deg)
					max_alpha = maxf(max_alpha, f.aoa_deg)
				if track:
					print("CROSS ",name_," t=",peak_step*DT," h=",vh," vy=",vy," slope=",rad_to_deg(atan2(vy,vh)),
							" AoA=",crossing.x," KIAS=",crossing.y," t_low=",low_steps*DT," exit=",(last_stall+1)*DT)
				cases += 1
				min_vh = minf(min_vh, vh)
				max_recovery = maxf(max_recovery, (last_stall + 1 - hold) * DT)
				stalls += int(last_stall >= 0)
				overspeeds += int(over)
				damaged += int(maxf(f.damage.wing_l, f.damage.wing_r) > 0.)
				_check(last_stall < hold + 2 * HZ, "saída do estol em " + label)
				_check(peak_last < deg_to_rad(5. if assisted else 30.), "taxa final em " + label)
				if assisted:
					_check(last_stall < 0 and not over and vh > 22., "assistência em " + label)
				elif name_ == "pica" and kt == 105 and off:
					_check(negative, "indicação de estol negativo")
					_check(vh < 3. and vy < -60., "passagem pela vertical sem piso horizontal")
	_check(max_res < 1.e-5 and max_angular < 2.e-6, "impulso e rotação em voo livre")
	_check(max_dvh < .4, "variação horizontal de velocidade por passo")
	_check(is_finite(max_gain) and max_gain < .01, "balanço de energia após soltar o manche sem motor")
	print("ENERGY assisted=%s max_dE=%.6f J/kg" % [assisted, max_gain])
	print("MATRIX assisted=%s cases=%d ticks=%d stall=%d over=%d damage=%d" % [
			assisted, cases, ticks, stalls, overspeeds, damaged])
	print("RANGE vh_min=%.5f dvh_max=%.5f dv_err=%.8f dw_err=%.9f alpha=%.2f..%.2f exit_s=%.3f" % [
			min_vh, max_dvh, max_res, max_angular, min_alpha, max_alpha, max_recovery])
