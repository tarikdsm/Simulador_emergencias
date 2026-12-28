# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Ensaio de jogabilidade do caso brasileiro. As medidas se aplicam ao PT-SDV do jogo.
const Sortie := preload("res://play/sortie.gd")
const Region := preload("res://world/region.gd")
const Cases := preload("res://play/cases.gd")
const Recorder := preload("res://play/recorder.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const DT := 1. / 120.
const PERIOD := 12
const THRESHOLD := Region.AUX_EAST.y + 385.
const END := Region.AUX_EAST.y - 385.
enum Run { DIRECT, REJECT, LATE }
var env := Region.new()
var s := Sortie.new(env)
var f := s.f
var checks := 0
var failures := 0
var report := -1
var trace := false
var direct_stop := Vector3.ZERO


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FALHA ", why)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	trace = "telemetria" in args
	if "populated" in args:
		var forest = load("res://world/forest.gd").new()
		var scenery = load("res://world/scenery.gd").new()
		scenery.build(env, null, forest)
		forest.build(env)
		_check(forest.tree_count > 100000,"vegetação da região")
		_check(env.sweep(Vector3(107,1,90),Vector3(115,1,90),.12).get("kind") == &"aircraft",
				"colisões da região carregadas")
		print("Árvores ",forest.tree_count)
		scenery.free()
		forest.free()
	for i in Cases.REPORTS.size():
		if Cases.REPORTS[i].get("touch_and_go",false): report = i
	_check(report >= 0, "estudo brasileiro na biblioteca")
	if report >= 0:
		s.cases.select(report)
		_check(s.cases.valid(s.cases.active), "plano de aproximação válido")
		for run in [Run.DIRECT, Run.REJECT, Run.LATE]: _fly(run)
		s.cases.select(Cases.REPORTS.size())
		s.begin(Sortie.CASE)
		_check(not s.cases.touch_and_go and s.cases.limit == 1. and f.flaps == 0., "editor independente")
	print("BRASIL verificações=%d falhas=%d" % [checks,failures])
	quit(int(failures > 0))


func _full_power_in_air(r: Recorder, touch: int) -> void:
	# Mesma final, mas com potência solicitada oito segundos antes do toque de referência.
	r.open()
	r.seek(touch - 8 * 120)
	var p := Pad.new()
	p.reset(f)
	p.command = r.take_over()
	p.trigger = 1
	for i in 8 * 120: s.step(DT, p.sample(DT))
	_check(f.touchdowns == 0 and not f.on_ground and f.vsi_fpm > 0., "subida sem tocar a pista")
	_check(f.throttle > .99 and f.power > .99, "potência disponível antes do toque")
	_check(s.events.is_empty() and not s.first_event and s.cases.limit == 1., "arremetida em voo sem restrição")


func _decide(p: Pad, run: Run, since_touch: int) -> void:
	p.analog = Vector2.ZERO
	p.trigger = 0
	if since_touch < 0:
		if f.agl_m < 4.:
			p.analog.y = 75. / 127.
			p.trigger = -1
		return
	var attempt := run != Run.DIRECT
	var stop := not attempt or since_touch >= (18 if run == Run.LATE else 4) * 120
	p.braking = stop
	if attempt and p.command.flaps > 20.: p.flaps(-1)
	p.trigger = 1 if not stop and since_touch >= 60 else -1


func _fly(run: Run) -> void:
	s.begin(Sortie.CASE)
	var p := Pad.new()
	p.reset(f)
	var recorder := Recorder.new()
	recorder.begin(s,p.command)
	var poses: Array[Transform3D] = []
	var power := PackedFloat64Array()
	_check(f.flaps == 30. and not f.on_ground and not s.first_event and s.cases.limit == 1., "início da final")
	var touch := -1
	var touchdown := Vector3.ZERO
	var at_event := -1
	var brake := Vector3.ZERO
	var max_power := 0.
	var max_lever := 0.
	var lever_error := 0.
	var runway_exit := false
	for i in 120 * 115:
		if i % PERIOD == 0: _decide(p, run, -1 if touch < 0 else i - touch)
		s.step(DT, p.sample(DT))
		recorder.record(p.command)
		poses.append(Transform3D(f.basis, f.position))
		power.append(f.power)
		lever_error = maxf(lever_error, absf(f.throttle - p.command.throttle))
		if touch < 0 and f.touchdowns > 0:
			touch = i+1
			touchdown = f.position
		if at_event < 0 and s.first_event:
			at_event = i+1
			_check(f.on_ground and f.throttle > Cases.GO_AROUND_POWER, "evento ao avançar a manete no solo")
			_check(s.tip().contains("freie"), "dica de interrupção")
		if f.brake_l > .5 and brake == Vector3.ZERO: brake = f.position
		if touch >= 0:
			if absf(f.position.x - Region.AUX_EAST.x) > 14. or f.position.z < END: runway_exit = true
			max_power = maxf(max_power, f.power)
			max_lever = maxf(max_lever, f.throttle)
		if trace and (i % 240 == 0 or i+1 == touch or i+1 == at_event):
			print("t=%4.2f z=%7.1f y=%5.1f AGL=%5.1f IAS=%4.1f GS=%4.1f VSI=%4.0f M=%.2f P=%.2f" %
					[f.time_s,f.position.z,f.position.y,f.agl_m,f.ias_kt,f.gs_kt,f.vsi_fpm,f.throttle,f.power])
		if not s.final_state.is_empty(): break
	var event_time := "%.2f" % s.events[0].t if not s.events.is_empty() else "nenhum"
	print("%s  %s  tempo=%.2f  toque=%.2f %s  descida=%.1f  evento=%s  máx. manete=%.3f potência=%.3f  freio=%s fim=%s  margem=%.1f" %
			[Run.keys()[run],s.final_state,s.elapsed,touch*DT,touchdown,f.worst_fpm,event_time,max_lever,
			max_power,brake,f.position,f.position.z-END])
	_check(touch > 0 and touchdown.z < THRESHOLD and touchdown.z > THRESHOLD - 770. / 3., "primeiro terço")
	_check(f.touchdowns == 1 and f.worst_fpm < 500. and f.gs_kt < 1., "toque único e parada")
	_check(f.engine_running and f.failures.is_empty() and not f.crashed, "nenhuma falha mecânica atribuída")
	_check(lever_error == 0. and f.throttle == 0. and s.cases.limit == 1., "manete livre e limite desativado")
	if run == Run.DIRECT:
		direct_stop = f.position
		_check(at_event < 0 and s.events.is_empty() and max_lever == 0., "pouso direto sem evento")
	else:
		_check(at_event > touch and s.events.size() == 1 and s.events[0].what == Cases.GO_AROUND_NOTICE,
				"um único evento após o toque")
		_check(max_lever > .99 and absf(max_power - Cases.GO_AROUND_POWER) < .001, "manete e potência distintas")
		_check(f.flaps == 20., "recolhimento de uma posição de flap")
	_check(runway_exit == (run == Run.LATE), "excursão só na reação tardia")
	if run == Run.LATE:
		_check(s.final_state == "Objetivo pendente" and f.position.z < END, "parada depois do fim da pista")
	else:
		_check(s.final_state == "Missão cumprida" and f.position.z - END > 200., "parada dentro da pista")
	_replay(recorder, poses, power, touch, at_event)
	if run == Run.DIRECT and touch > 8 * 120: _full_power_in_air(recorder, touch)
	if run == Run.REJECT and touch > 120: _change_decision(recorder, touch)


func _replay(r: Recorder, poses: Array[Transform3D], power: PackedFloat64Array, touch: int, event: int) -> void:
	var outcome := s.final_state
	var events := s.events.duplicate(true)
	r.open()
	r.seek(0)
	var same := true
	for i in r.end:
		r._step()
		if poses[i] != Transform3D(f.basis, f.position) or power[i] != f.power:
			same = false
			break
	_check(same and s.final_state == outcome and s.events == events, "trajetória, potência e eventos da caixa-preta")
	r.seek(touch - 1)
	_check(not s.first_event and f.touchdowns == 0 and s.cases.limit == 1., "antes do toque")
	if event > 0:
		r.seek(event - 1)
		_check(not s.first_event and s.cases.limit == 1. and f.on_ground, "antes do comando")
		r.seek(event)
		_check(s.first_event and s.cases.limit == Cases.GO_AROUND_POWER and s.events == events, "passo do evento")
		r.seek(event + 240)
		_check(f.throttle > .99 and f.power <= Cases.GO_AROUND_POWER and s.events == events, "durante a tentativa")
	r.exit()
	_check(f.position == poses.back().origin and s.final_state == outcome and s.events == events, "saída da revisão")


func _change_decision(r: Recorder, touch: int) -> void:
	# Retomar um segundo antes do toque e trocar a tentativa de arremetida por um pouso direto.
	r.open()
	r.seek(touch - touch % PERIOD - 120)
	var p := Pad.new()
	p.reset(f)
	p.command = r.take_over()
	for i in 30 * 120:
		if i % PERIOD == 0: _decide(p, Run.DIRECT, 0 if f.touchdowns else -1)
		s.step(DT, p.sample(DT))
		r.record(p.command)
		if not s.final_state.is_empty(): break
	_check(r.practice and s.final_state == "Missão cumprida" and s.events.is_empty(), "retomada sem arremetida")
	_check(f.position == direct_stop, "retomada coincide com a parada direta")
