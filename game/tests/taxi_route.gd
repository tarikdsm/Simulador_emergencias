# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Percurso completo pelo menu e controle virtual. O próprio jogo avança a simulação.
const Game := preload("res://main.gd")
const Flight := preload("res://sim/flight.gd")
const DT := 1.0 / 120.0
const PERIOD := 12
const LEAD_DEG := 7.  # Soltar o leme um pouco antes de completar a curva.
enum Stage { STAND, APRON, LEFT, SOUTH, RIGHT, WEST, ENTER, ALIGN, ROLL, CLIMB }


class Controls:
	const DEVICE := 7
	var keys := {}
	var axes := {}
	var commands := 0
	var levers := 0

	func press(id: JoyButton, down: bool) -> void:
		if keys.get(id, false) == down: return
		keys[id] = down
		if down and id in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]: commands += 1
		var event := InputEventJoypadButton.new()
		event.device = DEVICE
		event.button_index = id
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

	func tap(id: JoyButton) -> void:
		press(id, true)
		press(id, false)

	func move(id: JoyAxis, value: float) -> void:
		if axes.get(id, 0.) == value: return
		axes[id] = value
		if value > 0. and id in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]: levers += 1
		var event := InputEventJoypadMotion.new()
		event.device = DEVICE
		event.axis = id
		event.axis_value = value
		Input.parse_input_event(event)
		Input.flush_buffered_events()

	func enter_apron(app: Game) -> void:
		app.pilot.pad = DEVICE
		tap(JOY_BUTTON_A)
		tap(JOY_BUTTON_DPAD_DOWN)
		tap(JOY_BUTTON_DPAD_LEFT)
		tap(JOY_BUTTON_START)


var app: Game
var f: Flight
var pad := Controls.new()
var stage := Stage.STAND
var trace := false
var checks := 0
var failures := 0
var first_runway := false
var max_dev := 0.
var max_speed := 0.
var offroad := 0
var wheels_off := 0
var start_roll := 0.
var roll_length := 0.
var start_wait := -1.
var next_tap := 0.
var rudder_delay: Array[int] = []


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FALHA ", reason)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--test" in args:
		printerr("Use -- --test para isolar os ajustes do jogo.")
		quit(2)
		return
	trace = "telemetria" in args
	if "atraso" in args: rudder_delay.assign([0, 0, 0])
	_run.call_deferred()


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	pad.enter_apron(app)
	f = app.sortie.f
	_check(app.menu.screen == "flight" and app.sortie.mission == 0 and app.sortie.origin == 6, "pátio pelo controle")
	_check(f.on_ground and not f.engine_running and f.rpm < 1. and app.pilot.system_index == 4, "partida a frio")
	_check(app.sortie.tip().contains("Partida") and app.pilot.assisted, "ajuda de partida e assistência padrão")
	_check(app.forest.tree_count > 100000, "vegetação")
	_check(app.region.sweep(Vector3(107,1,90), Vector3(115,1,90), .12).get("kind") == &"aircraft", "avião vizinho")
	_check_signs()
	for i in range(210 * 120):
		if i % PERIOD == 0: _decide()
		app._physics_process(DT)
		if trace and i % 120 == 0: _print_pose("táxi")
		if f.on_ground:
			if f.surface != &"paved": offroad += 1
			for gear in Flight.Contacts.GEAR:
				var flex: Vector4 = f.flex[gear[0]][0]
				var wheel: Vector3 = f.position + f.basis * (gear[1] + Vector3(flex.x, flex.y, flex.z))
				if app.region.surface(wheel.x, wheel.z) != &"paved": wheels_off += 1
		if stage < Stage.ROLL:
			max_speed = maxf(max_speed, f.gs_kt)
			if stage == Stage.SOUTH: max_dev = maxf(max_dev, absf(f.position.x - 57.))
			if not first_runway and app.sortie.at_runway():
				first_runway = true
				_print_pose(app.sortie.tip())
				_check(app.sortie.tip().contains("direita") and not app.sortie.tip().contains("Acelere"),
						"terminar a curva da 36 antes de acelerar")
		if f.crashed or f.agl_m >= 50.: break
	_print_pose("fim")
	print("TÁXI desvio=%.2f m  Vmáx=%.2f kt  passos na grama=%d  amostras de rodas na grama=%d" %
		[max_dev, max_speed, offroad, wheels_off])
	print("TÁXI leme=%d aceleração=%d" % [pad.commands, pad.levers])
	_check(first_runway and stage == Stage.CLIMB and f.agl_m >= 50. and not f.crashed, "subida inicial")
	_check(app.sortie.tip().contains("subida"), "ajuda depois da rotação")
	_check(offroad == 0 and wheels_off == 0, "pavimento durante o táxi")
	_check(max_dev < 3. and max_speed < 13., "desvio no trecho reto e velocidade de táxi")
	_check(start_roll > 450. and start_roll < 500., "distância do pátio ao alinhamento")
	_check(roll_length > 300. and roll_length < 450., "corrida de decolagem")
	_check(app.sortie.final_state.is_empty() and app.sortie.flown, "saída sem avaliação prematura")
	for part in f.damage:
		_check(is_zero_approx(f.damage[part]), "danos em " + str(part))
	print("TÁXI verificações=%d falhas=%d" % [checks, failures])
	quit(int(failures > 0))


func _check_signs() -> void:
	# Face frontal das placas, vista da faixa paralela e do acesso à pista.
	for number in ["36", "18"]:
		var side := 1. if number == "36" else -1.
		var readable := false
		for item in app.scenery.get_children():
			if not item is Label3D or item.text != number: continue
			var pos: Vector3 = item.global_position
			var front: Vector3 = item.global_basis.z
			readable = front.dot(pos.direction_to(Vector3(57., 2., side * 480.))) > .7 \
					and front.dot(pos.direction_to(Vector3(44., 2., side * 503.))) > .7
			if readable: break
		_check(readable, "orientação da placa " + number)


func _print_pose(label: String) -> void:
	print("t=%6.2f x=%6.2f z=%7.2f h=%6.1f proa=%6.2f GS=%5.2f kt P=%.2f leme=%+.2f d=%.2f  %s" %
		[f.time_s, f.position.x, f.position.z, f.agl_m, f.heading_deg, f.gs_kt, f.throttle,
		f.rudder, app.sortie.distance_m, label])


func _next(next: Stage) -> void:
	stage = next
	_print_pose(Stage.keys()[stage])
	var tip := app.sortie.tip()
	if trace: print("  ", tip)
	match stage:
		Stage.APRON: _check(tip.contains("esquerda"), "saída à esquerda")
		Stage.LEFT: _check(tip.contains("180°"), "rumo ao sul")
		Stage.SOUTH: _check(tip.contains("direita") and tip.contains("36"), "próxima curva")
		Stage.RIGHT: _check(tip.contains("270°"), "rumo ao acesso")
		Stage.WEST: _check(tip.contains("borda branca"), "referência visual de entrada")
		Stage.ROLL:
			_check(absf(f.position.x) < 2. and absf(wrapf(f.heading_deg,-180.,180.)) < 6., "alinhamento")
			_check(f.gs_kt < .25 and tip.contains("55 nós"), "parada completa e dica de rotação")


func _decide() -> void:
	var x := f.position.x
	var z := f.position.z
	var t := f.time_s
	var heading := deg_to_rad(f.heading_deg)
	var target_heading := -PI / 2.
	var speed := 3.5
	var brake := false
	var pull := false
	var steering := true
	match stage:
		Stage.STAND:
			pad.press(JOY_BUTTON_DPAD_UP, t > 1. and t < 2.3)
			speed = 0.
			if t > 3.:
				_check(f.engine_running and f.rpm > 670., "motor ligado pelo direcional")
				_next(Stage.APRON)
		Stage.APRON:
			if x < 72.: _next(Stage.LEFT)
		Stage.LEFT:
			target_heading = PI
			if f.heading_deg < 180. + LEAD_DEG: _next(Stage.SOUTH)
		Stage.SOUTH:
			target_heading = PI + atan2(x - 57., 16.)
			if z < 410.: speed = 6.
			# Bleed off excess speed on the straight before the 36 A turn.
			elif f.gs_kt > 7.9: brake = true
			if z > 488.: _next(Stage.RIGHT)
		Stage.RIGHT:
			if f.heading_deg > 270. - LEAD_DEG: _next(Stage.WEST)
		Stage.WEST:
			target_heading += atan2(z - 503., 14.)
			if x < 15.: _next(Stage.ENTER)
		Stage.ENTER:
			target_heading = 0.
			if f.heading_deg > 360. - LEAD_DEG or f.heading_deg < 10.: _next(Stage.ALIGN)
		Stage.ALIGN:
			target_heading = -atan2(x, 36.)
			if z < 480.:
				brake = true
				if f.gs_kt < .25:
					if start_wait < 0.: start_wait = t
					if t - start_wait > 2.:
						start_roll = app.sortie.distance_m
						_next(Stage.ROLL)
		Stage.ROLL:
			target_heading = -atan2(x, 80.)
			pull = f.ias_kt > 55.
			if not f.on_ground:
				roll_length = app.sortie.distance_m - start_roll
				print("Decolagem após %.1f m" % roll_length)
				_next(Stage.CLIMB)
		Stage.CLIMB:
			steering = false
	var error := wrapf(target_heading - heading, -PI, PI)
	var rudder := 0
	if stage in [Stage.LEFT, Stage.RIGHT, Stage.ENTER]:
		rudder = int(signf(error))
		next_tap = t + .85
	elif steering and absf(error) > deg_to_rad(1.5) and t >= next_tap:
		rudder = int(signf(error))
		next_tap = t + .85
	# Com "atraso", cada toque e cada soltura de L1/R1 chegam 300 ms depois.
	if not rudder_delay.is_empty():
		rudder_delay.push_back(rudder)
		rudder = rudder_delay.pop_front()
	pad.press(JOY_BUTTON_LEFT_SHOULDER, rudder < 0)
	pad.press(JOY_BUTTON_RIGHT_SHOULDER, rudder > 0)
	pad.press(JOY_BUTTON_A, brake)
	pad.move(JOY_AXIS_LEFT_Y, float(pull))
	var motor := clampf(.052 + (speed - f.velocity.length()) * .12, 0., .33)
	if speed == 0. or brake: motor = 0.
	elif stage >= Stage.ROLL: motor = 1.
	var change := motor - f.throttle
	pad.move(JOY_AXIS_TRIGGER_RIGHT, 1. if change > .021 else 0.)
	pad.move(JOY_AXIS_TRIGGER_LEFT, 1. if change < -.021 else 0.)
