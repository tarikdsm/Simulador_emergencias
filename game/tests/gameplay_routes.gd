# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Voa cada missão com um controle virtual e reproduz as entradas sem realimentação.
## Opções após "--": populated para obstáculos e 1 a 9 ou report-0/1 para telemetria.
## margens-8 repete o pouso com a asa avariada em 30 combinações de comando e tempo.
const Sortie := preload("res://play/sortie.gd")
const Pilot := preload("res://play/pilot.gd")
const Commands := preload("res://play/commands.gd")
const Region := preload("res://world/region.gd")
const DT := 1.0 / 120.0
const PERIOD := 12  # Uma decisão a cada 0,1 s, mantida por doze passos.
const VECTORS_PER_STEP := 6  # posição, três eixos da base e velocidades linear e angular
const SYSTEM_PRESSES := {"4": 1, "6": 2, "7": 3}
const ROUTES := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "report-0", "report-1"]
const EXPECTED := {
	"1": [], "2": [[5., &"empty"]], "3": [[5., &"engine"]], "4": [[5., &"pump"]],
	"5": [], "7": [[5., &"pitot"]], "8": [[5., &"bird"]], "9": [[5., &"brake_l"]],
	"report-0": [[9., &"power_5"]],
	"report-1": [[6., &"rough"], [14., &"dry_line"], [36., &"return_flow"], [58., &"empty"]]
}


# Só substitui a leitura do dispositivo. As curvas e os limites são os do jogo.
class Pad extends Pilot:
	var analog := Vector2.ZERO
	var trigger := 0
	var shoulder := 0
	var braking := false
	var button := JOY_BUTTON_INVALID

	func axis(id: int) -> float:
		match id:
			JOY_AXIS_LEFT_X: return analog.x
			JOY_AXIS_LEFT_Y: return analog.y
			JOY_AXIS_TRIGGER_LEFT: return float(trigger == -1)
			JOY_AXIS_TRIGGER_RIGHT: return float(trigger == 1)
		return 0.0

	func held(id: int) -> bool:
		match id:
			JOY_BUTTON_LEFT_SHOULDER: return shoulder == -1
			JOY_BUTTON_RIGHT_SHOULDER: return shoulder == 1
			JOY_BUTTON_A: return braking
		return false

	func key(_id: int) -> bool:
		return false

	func capture() -> Array:
		return [analog, trigger, shoulder, braking, button]

	func restore(frame: Array) -> void:
		analog = frame[0]
		trigger = frame[1]
		shoulder = frame[2]
		braking = frame[3]
		button = frame[4]


var env := Region.new()
var sortie := Sortie.new(env)
var f := sortie.f
var pad := Pad.new()
var controls := Commands.new()
var opts := OS.get_cmdline_user_args()
var tracing := false
var failures := 0
var stage := 0
var flare := false
var touched := false
var touch := Vector3.ZERO
var max_dev := 0.0
var phase := 0
var route := ""
var omit_input := false
var bird_flare_m := 7.5
var bird_pitch := .48
var grass := false
var tape: Array[Array] = []
var path := PackedVector3Array()
var airframe_events := {}


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FALHA ", route, " ", message)


func _init() -> void:
	if f == null:
		printerr("Simulação indisponível")
		quit(1)
		return
	if opts.has("populated"):
		var forest = load("res://world/forest.gd").new()
		var scenery = load("res://world/scenery.gd").new()
		scenery.build(env,null,forest)
		forest.build(env)
		print("Árvores ", forest.tree_count)
		_check(forest.tree_count > 0, "floresta vazia")
		_check(not env.sweep(Vector3(-91, 1, 0), Vector3(-87, 1, 0), .15).is_empty(), "cerca oeste ausente")
		forest.free()
		scenery.free()
		opts.remove_at(opts.find("populated"))
	if opts.has("margens-8"):
		_bird_landings()
		quit(1 if failures else 0)
		return
	tracing = not opts.is_empty()
	var n := 0
	for opt in opts:
		_check(opt in ROUTES, "rota desconhecida " + opt)
	for key in ROUTES:
		if not tracing or key in opts:
			route = key
			_check(_run(), "execução ou reprodução incompleta")
			if key in ["3", "4", "6", "7", "8", "9", "report-0"]:
				_check(_alternative(), "voo alternativo")
			n += 1
	print("JOGABILIDADE  rotas=%d  falhas=%d" % [n, failures])
	quit(1 if failures > 0 or n == 0 else 0)


func _reset() -> void:
	phase = 0
	flare = false
	touched = false
	touch = Vector3.ZERO
	max_dev = 0
	stage = 0
	if route.begins_with("report"):
		sortie.cases.select(route.right(1).to_int())
		sortie.begin(Sortie.CASE)
	else:
		sortie.begin(route.to_int())
	pad = Pad.new()
	pad.reset(f)
	controls.clear()
	_check(sortie.score_key() == route, "cenário carregado")


func _press() -> void:
	if pad.button == JOY_BUTTON_INVALID: return
	var button := InputEventJoypadButton.new()
	button.button_index = pad.button
	button.pressed = true
	controls.handle(button, {"pilot": pad, "sortie": sortie})


func _run() -> bool:
	omit_input = false
	grass = false
	_reset()
	tape.clear()
	path.clear()
	airframe_events.clear()
	var in_bounds := true
	var unsafe := false
	var engines: Array[bool] = [f.engine_running]
	var saw_fire := false
	var saw_pitot := false
	var lost_brake := false
	var lost_power := false
	var restored_power := false
	var bird_hits := 0
	var distance_at_touch := 0.0
	for i in range(120 * (480 if route == "1" else 250)):
		if i % PERIOD == 0:
			_control()
			tape.append(pad.capture())
			_press()
			phase += 1
		sortie.step(DT, pad.sample(DT))
		path.append(f.position)
		path.append(f.basis.x)
		path.append(f.basis.y)
		path.append(f.basis.z)
		path.append(f.velocity)
		path.append(f.omega)
		if not f.events.is_empty():
			airframe_events[i] = f.events.duplicate(true)
			for event in f.events:
				if event.kind == &"bird":
					bird_hits += 1
					_check(event.type == &"damage" and event.part == &"wing_l" and is_equal_approx(event.severity, .31),
						"dano da ave")
					_check(sortie.events.size() == 1 and is_equal_approx(sortie.events[0].t + DT, f.time_s),
						"aviso da ave fora do passo do impacto")
		if f.engine_running != engines.back(): engines.append(f.engine_running)
		unsafe = unsafe or f.stalled or f.overspeed or not f.assisted or sortie.boundary
		saw_fire = saw_fire or f.fire > 0.0
		saw_pitot = saw_pitot or f.failures.has(&"pitot")
		lost_brake = lost_brake or (f.brake_r > 0.9 and f.brake_l == 0.)
		lost_power = lost_power or (f.time_s > 10. and f.time_s < 12. and f.power < .06 and pad.command.throttle > .45)
		restored_power = restored_power or (f.pump and f.engine_running and f.power > .25)
		if f.on_ground: in_bounds = in_bounds and sortie.at_runway()
		if f.touchdowns > 0 and not touched:
			touched = true
			touch = f.position
			distance_at_touch = sortie.distance_m
			if tracing: print("TOQUE ", f.time_s, " ", touch, " IAS ", f.ias_kt, " VSI ", f.worst_fpm)
		if touched:
			max_dev = maxf(max_dev, absf(f.position.x))
		if tracing and (i % 600 == 0 or (f.agl_m < 10.0 and i % 120 == 0)):
			_trace()
		if not sortie.final_state.is_empty(): break
	print("ROTA %s  %s  passos=%d  t=%.1f  toque X/Z %.1f / %.1f  %.1f pés/min  fim X/Z %.1f / %.1f  corrida=%.1f  desvio=%.2f" %
		[route, sortie.final_state, path.size() / VECTORS_PER_STEP, f.time_s, touch.x, touch.z, f.worst_fpm, f.position.x,
		f.position.z, sortie.distance_m - distance_at_touch, max_dev])
	if tracing: print("Altura máxima ", sortie.maximum_agl, " m  danos ", f.damage)
	_check(sortie.final_state == "Missão cumprida" and not f.crashed and not f.in_water, "resultado " + sortie.detail)
	_check(touched and f.on_ground and f.gs_kt < .5 and f.worst_fpm < 550., "toque ou parada")
	_check(not unsafe and in_bounds and max_dev < 12., "estol, excesso, assistência ou saída da pista")
	_check(bird_hits == (1 if route == "8" else 0), "quantidade de avisos do choque com ave")
	for part in f.damage:
		var allowed := 0.0
		if route == "6" and part == &"engine": allowed = .10
		if route == "8" and part == &"wing_l": allowed = .31
		_check(not f.detached[part] and f.damage[part] <= allowed, "dano em " + str(part))
	_check_events()
	var expected_engines := [true]
	match route:
		"1": _check(stage == 4 and sortie.maximum_agl >= 100., "circuito incompleto")
		"2", "3", "6": expected_engines = [true, false]
		"4": expected_engines = [true, false, true]
		"5": _check(env.weather == 2, "tempestade ausente")
		"7": _check(saw_pitot and not f.failures.has(&"pitot") and f.pitot_heat, "pitot")
		"8": _check(f.damage[&"wing_l"] >= .30, "asa esquerda intacta")
		"9": _check(lost_brake, "freio esquerdo funcional")
		"report-0": _check(lost_power, "potência acima de 5%")
		"report-1": expected_engines = [true, false, true, false]
	_check(engines == expected_engines, "sequência do motor " + str(engines))
	if route in ["2", "report-1"]: _check(f.fuel_l == 0., "pane seca")
	if route == "4": _check(f.pump and f.failures.has(&"pump") and restored_power, "bomba auxiliar")
	if route == "6": _check(saw_fire and not f.fuel and f.fire == 0., "combustível ou incêndio")
	return _replay()


func _trace() -> void:
	var line := "t=%6.2f  x=%8.1f z=%8.1f y=%6.1f AGL=%6.1f IAS=%5.1f VSI=%5.0f "
	line += "atitude=%5.1f/%5.1f/%5.1f rumo=%5.1f motor=%.2f flaps=%2.0f manche=%+.2f/%+.2f leme=%+.2f freio=%d"
	print(line % [f.time_s, f.position.x, f.position.z, f.position.y, f.agl_m, f.ias_kt, f.vsi_fpm,
		f.pitch_deg, f.bank_deg, f.heading_deg, rad_to_deg(atan2(f.velocity.x, -f.velocity.z)),
		f.power, f.flaps, pad.command.roll, pad.command.pitch, pad.command.yaw, int(pad.braking)])


func _check_events() -> void:
	if route == "6":
		_check(sortie.events.size() == 3, "ruptura, ignição e extinção")
		if sortie.events.size() != 3: return
		var e := sortie.events
		_check(e[0].what == Sortie.NAMES[&"fire"] + " · Missão" and absf(e[0].t - 5.) < DT * 2., "linha de combustível")
		_check(e[1].what.contains("Ignição") and e[1].t > e[0].t and e[1].t < 9., "ignição antes do corte")
		_check(e[2].what == "Chamas extintas" and e[2].t > 9. and e[2].t < 14., "extinção após o corte")
		return
	var expected: Array = EXPECTED[route]
	_check(sortie.events.size() == expected.size(), "quantidade de ocorrências")
	for i in mini(expected.size(), sortie.events.size()):
		var id: StringName = expected[i][1]
		var name: String = Sortie.NAMES.get(id, Sortie.Cases.TRANSIENT.get(id, ""))
		var event := sortie.events[i]
		_check(event.what == name and absf(event.t - expected[i][0]) < DT * 2., "evento " + name)


func _replay() -> bool:
	var summary := [sortie.final_state, sortie.detail, sortie.events.duplicate(true), f.time_s,
		f.worst_fpm, f.damage.duplicate(), f.touchdowns, f.fuel_l]
	_reset()
	var ticks := path.size() / VECTORS_PER_STEP
	for i in ticks:
		if i % PERIOD == 0:
			pad.restore(tape[i / PERIOD])
			_press()
		sortie.step(DT, pad.sample(DT))
		if (not f.events.is_empty() or airframe_events.has(i)) and f.events != airframe_events.get(i):
			_check(false, "eventos divergentes no passo %d" % i)
			return false
		var j := i * VECTORS_PER_STEP
		if f.position != path[j] or f.basis.x != path[j+1] or f.basis.y != path[j+2] or f.basis.z != path[j+3] \
				or f.velocity != path[j+4] or f.omega != path[j+5]:
			_check(false, "reprodução divergiu no passo %d" % i)
			return false
	_check(summary == [sortie.final_state, sortie.detail, sortie.events, f.time_s,
		f.worst_fpm, f.damage, f.touchdowns, f.fuel_l], "resumo da reprodução")
	return true


func _bird_landings() -> void:
	route = "8"
	var sink := 0.
	var drift := 0.
	for height in [7.3,7.4,7.5,7.6,7.7]:
		bird_flare_m = height
		for pitch in [.46,.48,.50]:
			bird_pitch = pitch
			for delayed in [false,true]:
				var ok := _alternative(delayed)
				_check(ok and max_dev<2., "arredondamento %.1f m, %.2f, atraso %s" % [height,pitch,delayed])
				sink = maxf(sink,f.worst_fpm)
				drift = maxf(drift,max_dev)
	print("BIRD_LANDING cases=30 sink=%.3f drift=%.3f failures=%d" % [sink,drift,failures])


func _alternative(delayed := true) -> bool:
	# Na 3 e na 6, mirar na mesma faixa de grama. Nas demais, omitir uma ação.
	grass = route in ["3", "6"]
	omit_input = delayed and not grass
	_reset()
	var on_grass := true
	for i in range(180 * 120):
		if i % PERIOD == 0:
			_control()
			_press()
			phase += 1
		sortie.step(DT, pad.sample(DT))
		touched = f.touchdowns > 0
		if touched: max_dev = maxf(max_dev, absf(f.position.x))
		if f.on_ground: on_grass = on_grass and f.surface == &"grass"
		if not sortie.final_state.is_empty(): break
	print("Alternativa %s  %s  %s  x=%.1f z=%.1f" % [
		route, sortie.final_state, sortie.detail, f.position.x, f.position.z])
	if grass:
		if tracing: print("VSI ", f.worst_fpm, " ", f.damage)
		var target := "Missão cumprida" if route == "6" else "Objetivo pendente"
		return on_grass and touched and f.on_ground and not sortie.at_runway() and f.worst_fpm < 550. \
			and sortie.final_state == target
	if route == "report-0":
		if tracing: print("VSI ", f.worst_fpm, " ", f.damage)
		return f.detached[&"prop"] and sortie.final_state == "Pouso com avarias"
	if route == "8":
		if tracing: print("VSI ", f.worst_fpm, " desvio ", max_dev)
		for part in f.damage:
			if f.damage[part] != (.31 if part == &"wing_l" else 0.0): return false
		return sortie.final_state == "Missão cumprida" and touched and sortie.at_runway() \
			and f.worst_fpm < 550. and max_dev < 12.
	if sortie.final_state != "Objetivo pendente": return false
	match route:
		"4": return sortie.at_runway() and not f.engine_running and not f.pump
		"7": return sortie.at_runway() and f.failures.has(&"pitot") and not f.pitot_heat
		"9": return not sortie.at_runway()
	return false


func _track(heading: float) -> float:
	# Erro da trajetória no solo. O primeiro trecho do analógico cobre a zona morta.
	var error := wrapf(heading - atan2(f.velocity.x, -f.velocity.z), -PI, PI)
	return clampf(error * 2.8 + signf(error) * 0.105, -0.7, 0.7)


func _control() -> void:
	var pitch := 0.0
	var roll := 0.0
	var power: float = pad.command.throttle
	var x := f.position.x + (50.0 if grass else 0.0)
	var z := f.position.z
	var y := f.position.y
	var glide := clampf((y - 1.3) / maxf(1.0, z - 380.0), 0.02, 0.18)
	var flaps: int = roundi(pad.command.flaps)
	var direction := -atan2(x, clampf(z - 1000.0, 160.0, 650.0))
	pad.shoulder = 0
	pad.button = JOY_BUTTON_INVALID
	# Percorrer o direcional em passos de 0,3 s e acionar o sistema aos 9 s.
	if route in SYSTEM_PRESSES and phase % 3 == 0:
		var count: int = SYSTEM_PRESSES[route]
		if phase >= 90 - count * 3 and phase < 90: pad.button = JOY_BUTTON_DPAD_RIGHT
		if phase == 90 and not omit_input: pad.button = JOY_BUTTON_DPAD_UP
	match route:
		"1":
			match stage:
				0:
					power = 1.0
					if f.on_ground and f.ias_kt > 55.0: pitch = 1.0
					if y >= 140.0: stage = 1
				1:
					roll = -0.7
					power = 0.60
					if f.heading_deg > 178.0 and f.heading_deg < 188.0: stage = 2
				2:
					roll = _track(PI)
					power = clampf(0.55 + (215.0 - y) * 0.01, 0.30, 0.9)
					if z > 2600.0: stage = 3
				3:
					roll = -0.7
					power = 0.61
					if f.heading_deg < 10.0: stage = 4
				_:
					roll = _track(direction)
					flaps = 20
					power = maxf(0.17, 0.72 - 5.0 * glide)
		"3":
			if grass: roll = _track(direction)
		"4":
			roll = _track(-atan2(x, maxf(250.0, z - 950.0)))
			power = 0.33 if f.time_s < 12.0 else 0.0
			flaps = 10 if f.ias_kt > 82.0 else 30
		"6":
			roll = _track(direction)
			if not pad.command.fuel: flaps = 30
		"7":
			power = 0.16
			flaps = 10 if f.time_s < 20.0 else 20
		"8":
			# Variante com o controle neutro até três segundos depois da colisão.
			if omit_input and f.time_s < 8.0: return
			roll = clampf((direction - atan2(f.velocity.x, -f.velocity.z)) * 1.8, -0.4, 0.4)
			if sortie.first_event: roll += 0.56
			if f.ias_kt < 80.0: pitch = -0.40
			power = 0.10
		"report-0":
			roll = _track(direction)
			if f.time_s >= 10.0:
				flaps = 10 if f.ias_kt > 82.0 else 30
			if y < 110.0 and not omit_input: power = 0.0
		"report-1":
			roll = _track(direction)
			power = 0.68
			if f.time_s > 65.0: flaps = 10 if f.ias_kt > 82.0 else 30
	var height := 8.0
	if flaps == 30: height = 10.0
	if route == "8": height = bird_flare_m
	if route == "report-0" and omit_input: height = 6.0
	if route in ["1", "7", "9"]: height = 5.5
	if (route != "1" or stage == 4) and f.agl_m < height and z < 1500.0:
		flare = true
	if flare:
		power = 0.0
		pitch = 0.88 if route == "5" else 0.81
		if route in ["1", "7", "9"]: pitch = 0.72
		if route == "8":
			power = 0.10
			roll = 0.85
			pitch = bird_pitch
	if route == "5" and f.agl_m <= 3.0:
		if f.heading_deg > 185.0 and f.heading_deg < 355.0: pad.shoulder = 1
	if touched:
		pitch = 0.0
		roll = 0.0
		power = 0.0
		pad.braking = true
		if route == "8" and f.gs_kt > 10.:
			# A asa avariada mantém o desvio após o toque. O piloto de
			# ensaio dá toques nos botões de leme enquanto desacelera.
			var heading := wrapf(f.heading_deg,-180.,180.)
			var target := clampf(-x*.8,-5.,5.)
			if absf(target-heading)>1.5: pad.shoulder = signi(roundi(target-heading))
		if route == "9" and not omit_input:
			pad.braking = phase % 10 < 7
			pad.shoulder = -1 if wrapf(f.heading_deg, -180.0, 180.0) + x * 0.3 > 1.0 else 0
	if flaps != pad.command.flaps and phase % 3 == 0 and pad.button == JOY_BUTTON_INVALID:
		pad.button = JOY_BUTTON_X if flaps > pad.command.flaps else JOY_BUTTON_B
	pad.trigger = 0 if absf(power - pad.command.throttle) < 0.021 else int(signf(power - pad.command.throttle))
	pad.analog = (Vector2(roll, pitch).limit_length() * 127.0).round() / 127.0
