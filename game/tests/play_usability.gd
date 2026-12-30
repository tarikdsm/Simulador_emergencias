# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Controle virtual na cena real, sem editar o estado do avião ou o perfil do jogador.
const Game := preload("res://main.gd")
const Sortie := preload("res://play/sortie.gd")
const Controls := preload("res://tests/taxi_route.gd").Controls
const DT := 1. / 120.
var app: Game
var pad := Controls.new()
var failures := 0
var checks := 0


func _init() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		printerr("Use -- --test para isolar os ajustes do jogo.")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FALHA ", reason)


func _step(ticks: int, render := false) -> void:
	for i in ticks:
		app._physics_process(DT)
		if render and i % 2 == 1: app._process(2. * DT)


func _pause_choice(row: int) -> void:
	pad.tap(JOY_BUTTON_START)
	for i in row: pad.tap(JOY_BUTTON_DPAD_DOWN)
	pad.tap(JOY_BUTTON_A)


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	pad.enter_apron(app)
	_check(not app.cfg.write_enabled and app.sortie.origin == 6, "sessão de teste isolada no pátio")
	_camera_and_hud()
	_fault_list()
	_fault_and_starter(false)
	_pause_choice(app.menu.PAUSE.find("Reiniciar"))
	_fault_and_starter(true)
	_missions()
	print("USABILIDADE verificações=%d falhas=%d" % [checks, failures])
	quit(int(failures > 0))


func _camera_and_hud() -> void:
	_step(2, true)
	_check(app.hud._outside and not app.camera.cockpit, "instrumentos externos iniciais")
	_pause_choice(app.menu.PAUSE.find("Configurações"))
	for i in app.menu.OPTIONS.find("HUD externo"): pad.tap(JOY_BUTTON_DPAD_DOWN)
	_check(app.cfg.hud_mode()==1, "modo essencial inicial")
	for mode in [2,0,1]:
		pad.tap(JOY_BUTTON_DPAD_RIGHT)
		_check(app.cfg.hud_mode()==mode, "seleção do HUD pelo direcional")
	pad.tap(JOY_BUTTON_DPAD_RIGHT)
	pad.tap(JOY_BUTTON_B)
	pad.tap(JOY_BUTTON_B)
	_step(2, true)
	_check(app.cfg.trajectory and app.hud._outside and not app.hud._trajectory, "trajetória aguarda a saída do solo")
	pad.tap(JOY_BUTTON_LEFT_STICK)
	_step(2, true)
	_check(not app.hud._outside and not app.cfg.hud, "L3 oculta os instrumentos externos")
	pad.move(JOY_AXIS_RIGHT_X, .8)
	_step(36, true)
	var look := app.camera.look
	pad.move(JOY_AXIS_RIGHT_X, 0.)
	_step(120, true)
	_check(look.x < -.15 and app.camera.look == look, "a vista externa mantém o olhar por um segundo")
	_step(180, true)
	_check(app.camera.look.length() < .01, "volta gradual da câmera externa")
	pad.tap(JOY_BUTTON_Y)
	pad.move(JOY_AXIS_RIGHT_X, 1.)
	_step(150, true)
	pad.move(JOY_AXIS_RIGHT_X, 0.)
	look = app.camera.look
	_step(270, true)
	_check(app.camera.cockpit and look.x < -2. and app.camera.look == look, "vista lateral permanece na cabine")
	pad.tap(JOY_BUTTON_RIGHT_STICK)
	_check(app.camera.look == Vector2.ZERO, "R3 recentraliza a cabine")
	var clock := app.sortie.elapsed
	pad.tap(JOY_BUTTON_BACK)
	_step(60, true)
	_check(app.hud._chart.visible and not app.hud._outside, "mapa disponível na cabine sem HUD")
	pad.tap(JOY_BUTTON_TOUCHPAD)
	_step(60, true)
	_check(not app.hud._chart.visible and app.hud._overlay == &"help", "ajuda substitui o mapa")
	_check(is_equal_approx(app.sortie.elapsed, clock + 1.), "painéis opcionais mantêm o relógio")
	pad.tap(JOY_BUTTON_TOUCHPAD)
	pad.tap(JOY_BUTTON_Y)
	_step(2, true)
	_check(not app.camera.cockpit and not app.hud._outside and app.hud._overlay == &"", "retorno sem HUD")
	pad.tap(JOY_BUTTON_DPAD_LEFT)
	_step(2, true)
	_check(app.hud._overlay == &"systems" and app.pilot.system_index == 4, "primeiro toque revela Partida")
	pad.tap(JOY_BUTTON_DPAD_RIGHT)
	_check(app.pilot.system_index == 5, "segundo toque seleciona Mistura")
	pad.tap(JOY_BUTTON_DPAD_LEFT)
	_step(500, true)
	_check(app.hud._overlay == &"" and app.pilot.system_index == 4, "a seleção persiste ao desaparecer o painel")


func _engage(keyboard: bool, down: bool) -> void:
	if not keyboard:
		pad.press(JOY_BUTTON_DPAD_UP, down)
		return
	var key := InputEventKey.new()
	key.keycode = KEY_I
	key.physical_keycode = KEY_I
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _fault_list() -> void:
	pad.tap(JOY_BUTTON_DPAD_DOWN)
	for i in Sortie.FAULTS.size():
		_step(2, true)
		_check(app.hud._overlay == &"faults" and app.hud._fault_index == i
				and not Sortie.NAMES.get(Sortie.FAULTS[i], "").is_empty(), "nome e posição da pane %d" % (i+1))
		pad.tap(JOY_BUTTON_DPAD_RIGHT)
	_check(app.controls.fault == 0, "após a última pane, volta à primeira")
	pad.tap(JOY_BUTTON_DPAD_LEFT)
	_check(app.controls.fault == Sortie.FAULTS.size()-1, "a partir da primeira, alcança a última pane")
	pad.tap(JOY_BUTTON_DPAD_RIGHT)
	pad.tap(JOY_BUTTON_DPAD_DOWN)
	_check(app.controls.overlay == &"" and app.sortie.events.is_empty(), "navegar pelas panes não as aciona")


func _fault_and_starter(keyboard: bool) -> void:
	var f := app.sortie.f
	_check(not f.engine_running and app.pilot.system_index == 4, "antes da pane, motor desligado e Partida selecionada")
	pad.tap(JOY_BUTTON_DPAD_DOWN)
	for i in Sortie.FAULTS.find(&"pitot"): pad.tap(JOY_BUTTON_DPAD_RIGHT)
	_engage(keyboard, true)
	_step(140)
	_check(f.failures.has(&"pitot") and app.sortie.events.size() == 1, "uma única pane confirmada")
	_check(not app.pilot.command.starter and not f.engine_running and f.rpm < 1., "confirmar pane não liga o motor")
	_engage(keyboard, false)
	# A nova pressão pode chegar antes do passo seguinte de física.
	_engage(keyboard, true)
	_step(120)
	_check(f.engine_running and app.pilot.command.starter, "segunda pressão aciona a partida")
	_engage(keyboard, false)
	_step(24)
	_check(f.engine_running and not app.pilot.command.starter, "soltura desliga só o motor de partida")


func _missions() -> void:
	_check(Sortie.MISSION.size() == Sortie.EVENT_BY_MISSION.size(), "cada missão tem uma regra de evento")
	for id in range(1, Sortie.MISSION.size()):
		_pause_choice(app.menu.PAUSE.find("Menu inicial"))
		pad.tap(JOY_BUTTON_DPAD_DOWN)
		pad.tap(JOY_BUTTON_A)
		for i in id - 1: pad.tap(JOY_BUTTON_DPAD_DOWN)
		pad.tap(JOY_BUTTON_START)
		var s := app.sortie
		_check(app.menu.screen == "flight" and s.mission == id and s.title() == Sortie.MISSION[id][0],
				"entrada pelo menu na missão %d" % id)
		var fault: StringName = Sortie.EVENT_BY_MISSION[id]
		_check(fault == &"" or Sortie.FAULTS.has(fault), "evento cadastrado para a missão %d" % id)
		pad.tap(JOY_BUTTON_DPAD_DOWN)
		_check(app.controls.overlay != &"faults" and s.events.is_empty(), "bloqueio de pane manual em %d" % id)
		pad.tap(JOY_BUTTON_TOUCHPAD)
		_step(720)
		_step(2, true)
		_check(not app.hud._outside and app.hud._overlay == &"help" and not s.tip().is_empty(),
				"ajuda com HUD desligado em %d" % id)
		var scheduled := fault != &"" and s.scheduled <= s.elapsed and id != Sortie.ABORT
		var event_count := 2 if fault == &"fire" and scheduled else int(scheduled)
		if fault == &"fire":
			_check(s.f.line_source == &"mission" and s.f.fire > 0., "avaria e ignição na missão 6")
		_check(s.first_event == scheduled and s.events.size() == event_count and s.final_state.is_empty(),
				"primeiros seis segundos de %d" % id)
		pad.tap(JOY_BUTTON_TOUCHPAD)
		if id == 4:
			pad.tap(JOY_BUTTON_LEFT_STICK)
			_step(2, true)
			_check(app.hud._trajectory and app.hud._path_mark.is_finite() and app.hud._nose_mark.is_finite(),
					"L3 restaura trajetória em voo com a câmera externa")
			pad.tap(JOY_BUTTON_LEFT_STICK)
		if id == Sortie.ABORT: _abort_and_replay()


func _brake_after_failure(delay: int, reduce: bool) -> void:
	var s := app.sortie
	pad.move(JOY_AXIS_TRIGGER_RIGHT, 1.)
	for i in 30 * 120:
		if s.first_event: break
		_step(1)
	_check(s.first_event and s.f.gs_kt >= 43. and s.tip().contains("freio"), "pane da corrida na grama")
	_step(delay)
	pad.move(JOY_AXIS_TRIGGER_RIGHT, 0.)
	if reduce: pad.move(JOY_AXIS_TRIGGER_LEFT, 1.)
	pad.press(JOY_BUTTON_A, true)
	for i in 30 * 120:
		if not s.final_state.is_empty(): break
		_step(1)
	pad.press(JOY_BUTTON_A, false)
	pad.move(JOY_AXIS_TRIGGER_LEFT, 0.)
	print("CORRIDA %s  %.1f m  treino=%s" % [s.final_state, s.distance_m, app.recorder.practice])


func _abort_and_replay() -> void:
	var s := app.sortie
	_brake_after_failure(120, false)
	_check(s.final_state == "Objetivo pendente" and not app.cfg.best.has(s.score_key()),
			"frear sem reduzir mantém o objetivo pendente")
	_pause_choice(app.menu.PAUSE.find("Reiniciar"))
	_brake_after_failure(120, true)
	var record := s.score()
	_check(s.final_state == "Missão cumprida" and app.cfg.best.get(s.score_key()) == record, "menor corrida registrada")
	_pause_choice(4)
	_check(app.menu.screen == "review", "revisão da missão concluída")
	for i in 6: pad.tap(JOY_BUTTON_LEFT_SHOULDER)
	pad.tap(JOY_BUTTON_X)
	_check(app.recorder.practice and not s.first_event and app.menu.screen == "flight", "retomada antes da pane")
	_brake_after_failure(24, true)
	_check(s.final_state == "Missão cumprida" and s.score() < record, "segunda parada mais curta")
	_check(app.cfg.best.get(s.score_key()) == record, "uma retomada de treino não altera o recorde")
