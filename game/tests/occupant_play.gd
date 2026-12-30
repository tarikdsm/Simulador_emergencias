# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Fluxo do relatório pela interface do jogo e retorno ao instante
## gravado. Com --out, também captura as telas em uma janela Vulkan.
const Game := preload("res://main.gd")
const Seat := preload("res://sim/occupant.gd")
const DT := 1./120.
const PAD := 7
var out := ""
var checks := 0
var failures := 0
var app: Game


func _initialize() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if out!="" and DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))!=OK:
		quit(3)
		return
	_run.call_deferred()


func check(ok: bool,msg: String) -> void:
	checks += 1
	if ok: return
	printerr("FAIL ",msg)
	failures += 1


func _tap(id: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = id
	e.pressed = true
	e.device = PAD
	app._input(e)


func _trigger(axis: JoyAxis,x: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = x
	e.device = PAD
	app._input(e)


func _key(id: Key,shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = id
	e.physical_keycode = id
	e.shift_pressed = shift
	e.pressed = true
	app._input(e)


func click(at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	app._input(e)


func show(id: String,advance := true) -> void:
	if advance: app._process(1./60.)
	app.menu.queue_redraw()
	await process_frame
	await process_frame
	if out.is_empty() or DisplayServer.get_name()=="headless": return
	for i in 6: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(id+".png"))==OK,id)


func _modified(button: JoyButton) -> void:
	_trigger(JOY_AXIS_TRIGGER_LEFT,.9)
	_tap(button)
	_trigger(JOY_AXIS_TRIGGER_LEFT,0.)


func _protect_marker() -> void:
	var r := app.recorder
	var d := app.review.telemetry
	var marker := d.delta.mark
	var cursor := r.tick
	var last := r.end
	var tail := r.trace.values(last)
	var live := var_to_bytes(r._live)
	check(d.active and marker>cursor and cursor<last and not app.sortie.f.crashed,"referência em voo antes do desmaio")
	for pilot in [true,false]:
		_trigger(JOY_AXIS_TRIGGER_RIGHT,.9)
		_trigger(JOY_AXIS_TRIGGER_RIGHT,0.)
		_modified(JOY_BUTTON_X)
		check(app.menu.screen=="review" and not app.review.study and not r.practice and not d.active and d.pilot==pilot,
				"L2 e Quadrado fora dos dados mantêm a revisão")
		check(d.delta.mark==marker and r.tick==cursor and r.end==last and r.trace.values(last)==tail
				and var_to_bytes(r._live)==live,"preservar a marca, a amostra final e a sessão ao vivo")
	_tap(JOY_BUTTON_TOUCHPAD)


func _impact_marks() -> void:
	var r := app.recorder
	var m := app.menu
	var d := app.review.telemetry
	var o := app.sortie.f.occupant
	check(r.tick==11536 and d.pilot,"abertura de Impactos sucessivos")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	check(r.tick==11776 and o.state==Seat.State.UNCONSCIOUS,"dois saltos de um segundo")
	_modified(JOY_BUTTON_A)
	check(m.seat.verdict(app.sortie,r)=="Inconsciente  ·  Impacto","desfecho indefinido após o choque")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_tap(JOY_BUTTON_A)
	check(m.screen=="review" and r.tick==11770 and d.focus==Seat.NECK,"rever o desmaio")
	_modified(JOY_BUTTON_A)
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_A)
	check(m.screen=="review" and r.tick==11765 and o.state==Seat.State.INJURED,"rever a lesão anterior")
	_tap(JOY_BUTTON_TOUCHPAD)
	_modified(JOY_BUTTON_A)
	for step in 5: _modified(JOY_BUTTON_DPAD_RIGHT)
	check(d.active and d.delta.mark==11765 and r.tick==11770,"comparar os dois choques no controle")
	_modified(JOY_BUTTON_X)
	await _wait_for_study()
	check(d.forces.get("phase")=="ready" and r.tick==11770 and m.screen=="review","forças durante o acidente")
	_tap(JOY_BUTTON_B)
	check(not app.review.study and d.active and d.delta.mark==11765,"retornar à comparação dos choques")
	_trigger(JOY_AXIS_TRIGGER_RIGHT,.9)
	_trigger(JOY_AXIS_TRIGGER_RIGHT,0.)
	for i in 4: _tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(r.tick==r.end and o.state==Seat.State.INJURED,"recuperação no fim do trecho")
	_modified(JOY_BUTTON_DPAD_LEFT)
	_modified(JOY_BUTTON_A)
	check(m.seat.verdict(app.sortie,r)=="Ferido  ·  Impacto","sem antecipar sobrevivência na revisão")
	_tap(JOY_BUTTON_B)
	_modified(JOY_BUTTON_DPAD_RIGHT)
	_modified(JOY_BUTTON_A)
	check(m.screen=="occupant" and m.seat.verdict(app.sortie,r)=="Sobreviveu  ·  Ferido  ·  Impacto",
			"desfecho após a parada e a recuperação")
	_tap(JOY_BUTTON_B)


func _wait_for_study() -> void:
	var deadline := Time.get_ticks_msec()+15000
	while app.review.study and app.review.study.view.phase in ["running","saving"] and Time.get_ticks_msec()<deadline:
		app._process(1./60.)
		if DisplayServer.get_name()=="headless": OS.delay_msec(5)
		await process_frame


func _forces() -> void:
	var view := app.review
	var data := view.telemetry
	var rec := app.recorder
	var before := var_to_bytes([rec.tick,rec.current,rec._frame.capture(),rec._live])
	view.study_folder = out if out!="" else "res://../.cache/interval-%d" % OS.get_process_id()
	check(data.inspect_forces.has_area(),"área do botão de forças")
	_trigger(JOY_AXIS_TRIGGER_LEFT,.9)
	_tap(JOY_BUTTON_X)
	_trigger(JOY_AXIS_TRIGGER_LEFT,0.)
	check(view.study and app.menu.screen=="review" and not rec.playing,"L2 com Quadrado analisa sem retomar o controle")
	await _wait_for_study()
	check(data.forces.get("phase")=="ready","reprodução independente "+str(data.forces.get("message","")))
	if data.forces.get("phase")!="ready": return
	await show("forcas")
	check(absf(data.delta.horizontal-data.forces.total)<.00001,"mesma variação nos dois painéis")
	click(data.inspect_forces.get_center())
	await _wait_for_study()
	check(data.forces.get("phase")=="saved" and FileAccess.file_exists(view.study.path),"salvar parcelas no arquivo")
	var saved := view.study.path
	await show("forcas_salvas")
	_key(KEY_X)
	_key(KEY_ESCAPE)
	check(not view.study and data.forces.is_empty() and data.delta.mark>=0 and app.menu.screen=="review","voltar à comparação")
	# Um arquivo existente no lugar da pasta provoca uma falha de escrita.
	# A nova tentativa deve preservar a análise e o primeiro arquivo.
	_key(KEY_X)
	await _wait_for_study()
	var study := view.study
	var folder := view.study_folder
	view.study_folder = saved
	_key(KEY_X)
	await _wait_for_study()
	check(data.forces.get("phase")=="error" and data.forces.has("total") and not study.error.is_empty(),"distinguir falha de gravação")
	await show("erro_csv")
	view.study_folder = folder
	_trigger(JOY_AXIS_TRIGGER_LEFT,.9)
	_tap(JOY_BUTTON_X)
	_trigger(JOY_AXIS_TRIGGER_LEFT,0.)
	check(view.study==study and data.forces.get("phase")=="saving","repetir a gravação sem recalcular")
	await _wait_for_study()
	check(data.forces.get("phase")=="saved" and study.error.is_empty() and data.forces.message.is_empty()
		and study.path!=saved and FileAccess.file_exists(saved) and FileAccess.file_exists(study.path),"recuperar a gravação")
	_key(KEY_ENTER)
	_key(KEY_X)
	check(view.study!=null,"tentar nova consulta")
	_key(KEY_ENTER)
	check(not view.study and data.delta.mark>=0,"interromper mantendo a referência")
	view.poll_forces(true)
	check(view._pending.is_empty() and var_to_bytes([rec.tick,rec.current,rec._frame.capture(),rec._live])==before,"estudo não move o cursor")
	_key(KEY_X)
	_key(KEY_RIGHT,true)
	check(not view.study and data.delta.mark>=0,"avanço fino fecha a análise")
	_key(KEY_LEFT,true)
	await show("retorno_forcas")


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.pilot.pad = PAD
	app.depart(6)
	var rec := app.recorder
	var m := app.menu
	var data := app.review.telemetry
	var f := app.sortie.f
	for tick in 120*44: app._physics_process(DT)
	check(f.occupant.blackout_count>=1 and f.occupant.burn_mask>0,"incêndio mantido sem intervenção")
	var snapshot := var_to_bytes(rec._frame.capture())
	_tap(JOY_BUTTON_START)
	m.cursor = 3
	await show("pausa-piloto")
	click(Vector2(m.left+520.,m.top+1012.))
	check(m.screen=="occupant","clique em Piloto no rodapé da pausa")
	_tap(JOY_BUTTON_B)
	check(m.screen=="pause" and m.cursor==3,"volta à posição da pausa")
	_tap(JOY_BUTTON_A)
	await show("relatorio")
	check(m.screen=="report" and m.seat.button.has_area(),"botão no relatório")
	click(Vector2(m.left+586.,m.top+1012.))
	check(m.screen=="occupant","clique em Piloto no rodapé do relatório")
	_key(KEY_ESCAPE)
	check(m.screen=="report","volta ao relatório")
	click(m.seat.button.get_center())
	await show("piloto")
	check(m.screen=="occupant" and m.seat.page==0 and m.seat._hits.size()==6,"sensores no relatório")
	click(m.seat._spots[1].get_center())
	check(m.seat.region==1,"selecionar no manequim")
	_key(KEY_DOWN)
	check(m.seat.region==Seat.CHEST,"selecionar por teclado")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await show("cabine-piloto")
	check(m.seat.page==1 and m.seat._hits.is_empty(),"condições da cabine")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	await show("ocorrencias")
	check(m.seat.page==2 and m.seat._hits.size()>=2,"linha do tempo")
	var at := -1
	for i in f.occupant.history.size():
		if int(f.occupant.history[i].y)==Seat.Event.LOST:
			at = roundi(f.occupant.history[i].x*120.)
			m.seat.selected = i
	check(at>0 and snapshot==var_to_bytes(rec._frame.capture()),"relatório não altera voo")
	_tap(JOY_BUTTON_A)
	await show("desmaio")
	check(m.screen=="review" and data.pilot and not data.active and at==rec.tick,"ir ao instante do desmaio")
	check(f.occupant.state==Seat.State.UNCONSCIOUS and data.pilot_plot.has_area(),"condição na caixa-preta")
	_key(KEY_LEFT,true)
	check(rec.tick==at-1 and f.occupant.state!=Seat.State.UNCONSCIOUS,"um passo antes do desmaio")
	_trigger(JOY_AXIS_TRIGGER_LEFT,.7)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	var rate := rec.rate
	_tap(JOY_BUTTON_DPAD_UP)
	check(data.focus==Seat.RIGHT and rec.rate==rate,"trocar região pelo direcional")
	_trigger(JOY_AXIS_TRIGGER_LEFT,0.)
	check(rec.tick==at,"um passo no controle")
	_key(KEY_DOWN,true)
	check(data.focus==Seat.HEAD and rec.rate==rate,"trocar região pelo teclado")
	click(data.pilot_region.get_center())
	check(data.focus==Seat.NECK and rec.tick==at,"trocar região pelo mouse")
	_trigger(JOY_AXIS_TRIGGER_RIGHT,.9)
	_trigger(JOY_AXIS_TRIGGER_RIGHT,.95)
	check(not data.pilot,"sem repetição do gatilho direito")
	_trigger(JOY_AXIS_TRIGGER_RIGHT,0.)
	_key(KEY_T)
	check(data.active and not data.pilot,"dados da aeronave")
	var here := f.cg_velocity()
	var prev := rec._frame.capture()
	_key(KEY_ENTER)
	_key(KEY_LEFT,true)
	check(data.delta.mark==at and data.delta.reference==here and rec.tick==at-1,"marcar e recuar um passo")
	_protect_marker()
	await show("comparacao-inversa")
	check(data.delta.first==at-1 and data.delta.last==at,"ordem temporal ao recuar")
	_trigger(JOY_AXIS_TRIGGER_LEFT,.9)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	check(data.delta.mark<0 and rec.tick==at and not rec.playing and prev==rec._frame.capture(),"encerrar pelo controle sem alterar o voo")
	_tap(JOY_BUTTON_A)
	_trigger(JOY_AXIS_TRIGGER_LEFT,0.)
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	await show("comparar")
	check(data.delta.first==at-5*rec.HZ and data.delta.last==at and data.delta.reference==here,"comparação no controle")
	check(absf(data.delta.by_speed+data.delta.by_slope-data.delta.horizontal)<.000001,"separar rapidez e inclinação")
	await _forces()
	click(data.speed_plot.get_center())
	check(rec.tick==roundi((data.plot_start+data.plot_span*.5)*rec.HZ) and not rec.playing,"selecionar ponto do histórico")
	click(data.compare.get_center())
	check(data.delta.mark<0 and data.active,"fechar comparação com o mouse")
	app.review._jump(app,at)
	check(prev==rec._frame.capture(),"mesma amostra após a análise")
	_key(KEY_P)
	check(data.pilot and not data.active,"alternar para o piloto")
	await show("registro-piloto")
	check(app.review.seat_events.size()>=5,"marcas do piloto na caixa-preta")
	_trigger(JOY_AXIS_TRIGGER_LEFT,.8)
	_tap(JOY_BUTTON_A)
	_trigger(JOY_AXIS_TRIGGER_LEFT,0.)
	check(m.screen=="occupant" and rec.tick==at and not rec.playing,"relatório do instante no controle")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_tap(JOY_BUTTON_B)
	check(m.screen=="review" and rec.tick==at and m.seat.page==2,"voltar preservando relatório original")
	_key(KEY_ENTER)
	_key(KEY_UP)
	_key(KEY_ENTER)
	check(m.screen=="review" and data.focus==Seat.RIGHT and rec.tick<at,"rever outro sensor sem empilhar revisões")
	app.review._jump(app,at)
	data.focus = Seat.HEAD
	click(data.pilot_plot.position+Vector2(0.,15.))
	check(rec.tick==data.first_tick,"escolher amostra do gráfico")
	_key(KEY_P)
	rec.playing = true
	for i in 185: app.review.update(1./60.,app)
	await show("revisao-limpa")
	check(app.review.compact(rec) and app.review._keys.is_empty() and not app.review._timeline.has_area(),"ocultar sobreposição")
	_key(KEY_SPACE)
	await show("revisao-pausa")
	check(not rec.playing and app.review._keys.size()==4,"voltar ao controle imediatamente")
	_key(KEY_ESCAPE)
	check(m.screen=="occupant" and snapshot==var_to_bytes(rec._frame.capture()),"retorno ao relatório exato")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	check(m.screen=="review" and data.pilot and data.focus==Seat.CHEST,"abrir o pico do tórax")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	check(m.screen=="pause","pilha de telas")
	_tap(JOY_BUTTON_TOUCHPAD)
	check(m.screen=="occupant","atalho no controle")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	check(m.screen=="flight","retomar voo")
	var observed := false
	for tick in 120*14:
		app._physics_process(DT)
		if rec.end==rec._crash:
			observed = true
			check(f.agl_m>100. and m.seat.verdict(app.sortie,rec)=="Inconsciente  ·  Fumaça",
					"ruptura em voo ainda sem desfecho")
	_key(KEY_ESCAPE)
	_key(KEY_P)
	await show("desfecho")
	check(observed and f.occupant.state==Seat.State.DEAD and m.screen=="occupant"
			and m.seat.verdict(app.sortie,rec)=="Morto  ·  Calor","desfecho e causa")
	app.depart(1)
	for i in 240: app._physics_process(DT)
	app.pause_game()
	_key(KEY_P)
	await show("normal")
	check(f.occupant.state==Seat.State.WELL and f.occupant.history.is_empty(),"reinício")
	app.home()
	m.library.open(m,false)
	m.accept()
	m.library.finish(m,true)
	check(m.screen=="review" and app.review.from_library,"abrir voo salvo")
	_key(KEY_P)
	await show("arquivo")
	click(data.pilot_details.get_center())
	check(m.screen=="occupant" and m.seat._review,"relatório do trecho gravado")
	_key(KEY_ENTER)
	check(m.screen=="review" and app.review.from_library and rec.tick==roundi(f.occupant.peaks[0].y*120.),"pico da caixa-preta")
	_key(KEY_ESCAPE)
	check(m.screen=="archive","voltar à biblioteca do voo salvo")
	_key(KEY_LEFT)
	_key(KEY_ENTER)
	m.library.finish(m,true)
	check(m.screen=="review" and rec._crash>rec.start,"estudo de impactos sucessivos")
	if m.screen=="review" and rec._crash>rec.start:
		await _impact_marks()
		app.review._jump(app,rec._crash)
		await show("instante-acidente")
		check(f.crashed and app.review._keys.size()==4 and not app.review._keys[2].has_area(),"retomada indisponível após o acidente")
		_key(KEY_F5)
		_tap(JOY_BUTTON_X)
		check(m.screen=="review" and rec.tick==rec._crash,"F5 e Quadrado preservam o instante da queda")
		_tap(JOY_BUTTON_DPAD_LEFT)
		await show("recuar-acidente")
		check(not f.crashed and rec.tick==rec._crash-rec.HZ and app.review._keys[2].has_area(),"recuar um segundo reativa Assumir daqui")
		_tap(JOY_BUTTON_B)
	print("OCCUPANT_PLAY checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))
