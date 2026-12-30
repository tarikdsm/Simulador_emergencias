# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/tunnel_play.gd"
## Modo da sequência da caixa-preta. Testar a navegação real, a captura
## de gesto e as alternativas de saída sem tocar no perfil pessoal.
const Files := preload("res://play/archive.gd")
var folder := ""
var shots := false


func _shot(label: String) -> void:
	await _render()
	if not shots: return
	for i in 5: await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK,label)


func _sequence_pad() -> void:
	_button(JOY_BUTTON_LEFT_SHOULDER,true)
	_tap(JOY_BUTTON_BACK)
	_button(JOY_BUTTON_LEFT_SHOULDER,false)


func _move(to: Vector2,delta := Vector2(-31.,14.)) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to+ui.offset()
	e.relative = delta
	app._input(e)


func _run() -> void:
	folder = "res://../.cache/seq-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
			shots = DisplayServer.get_name()!="headless"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.pilot.pad = PAD
	app.open_tunnel()
	ui = app.tunnel
	_key(KEY_F3)
	await _render()
	_check(not ui.sequence.active and not _button_area("sequence").has_area(),"só existe na revisão")
	app.close_tunnel()
	var menu := app.menu
	menu.library.open(menu,false)
	menu._nav(1,0)
	menu.accept()
	menu.library.finish(menu,true)
	_check(menu.screen=="review" and menu.library.files.demo==Files.Demo.DIVE,"exemplo de mergulho")
	if menu.screen!="review":
		quit(1)
		return
	var rec := app.recorder
	var checkpoint := rec._frame.capture()
	_key(KEY_F2)
	ui = app.tunnel
	ui.slot_folder = folder
	var base := ui.reference.duplicate()
	var seq := ui.sequence
	var old := ui.bench
	ui._tab(0)
	ui._set_value(0,28.)
	_key(KEY_F2)
	_check(ui.panel.group==6,"sonda preservada ao entrar")
	ui.panel.probe.name_ = "Livre"
	ui.panel.probe.point = Vector3(-1.3,.51,.18)
	var here := ui.panel.probe.point
	var prior := old.snapshot()
	var yaw := ui.stage.yaw
	var mode := ui.stage.vector_mode
	_sequence_pad()
	_check(seq.active and not seq.playing and ui.wide and seq.bench!=old and ui.stage.bench==seq.bench,"entrar em pausa com outro suporte")
	_check(seq.origin==Files.DIVE_MINIMUM and seq.mark==Files.DIVE_REFERENCE and seq.tick==seq.origin,"instantes da análise")
	_check(seq.velocity.y< -62. and Vector2(seq.velocity.x,seq.velocity.z).length()<.03,"mergulho nos eixos do mundo")
	_key(KEY_I)
	var reading := ui.sequence_ui._reading(ui,seq)
	_check(ui.sequence_ui.trajectory and "0,028 m/s" in reading and "89,974°" in reading,"trajetória precisa no mergulho")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_check(not ui.sequence_ui.trajectory and "Vento" in ui.sequence_ui._reading(ui,seq),"voltar ao vento pelo controle")
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(seq.tick==seq.origin-121,"recuo por segundo e por passo")
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_tap(JOY_BUTTON_A)
	for i in 240: app._physics_process(DT)
	_check(seq.tick==seq.origin and seq.playing and not ui.paused,"meio ritmo no mesmo instante de referência")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_X)
	_tap(JOY_BUTTON_Y)
	_check(not seq.playing and ui.paused and ui.stage.vector_mode!=mode and ui.stage.yaw!=yaw,"visão independente")
	await _shot("sequencia_mergulho")
	for k in [KEY_E,KEY_1,KEY_F2,KEY_M,KEY_L,KEY_TAB,KEY_ENTER,KEY_P,KEY_B,KEY_Z]: _key(k)
	ui._drop(PackedStringArray(["res://art/plane/visitante.glb"]))
	_check(seq.active and ui.panel.group==6 and ui.panel.probe.point==here and seq.tick==seq.origin and
		not ui.scan and not ui.cut and ui.wide and not ui.series.active and not ui.bench.generic,"isolar atalhos de edição")
	_tap(JOY_BUTTON_BACK)
	_check(not seq.active and not ui.wide and ui.paused and ui.stage.bench==old and ui.bench==old and ui.panel.b==old,"cancelar mantém bancada anterior")
	_check(ui.panel.group==6 and ui.panel.probe.point==here and ui.stage.yaw==yaw and ui.stage.vector_mode==mode and old.snapshot()==prior,"ajustes, sonda livre e câmera ao cancelar")
	_check(ui.modified and ui.reference==base,"a marca da bancada não muda")
	_key(KEY_F2)
	await _render()
	var begin := _button_area("sequence")
	_check(begin.has_area(),"entrada clicável")
	_click(begin.get_center())
	await _render()
	var track := ui.sequence_ui.track
	_check(seq.active and track.has_area(),"faixa de tempo")
	if not seq.active:
		quit(1)
		return
	_click(ui.sequence_ui.reading.get_center())
	_check(ui.sequence_ui.trajectory,"trocar a leitura com o mouse")
	await _shot("sequencia_trajetoria")
	_click(Vector2(ui.sequence_ui._x(seq,seq.mark),track.get_center().y+15.))
	_check(seq.tick==seq.mark and not seq.playing,"triângulo da marca exata")
	_click(Vector2(ui.sequence_ui._x(seq,seq.origin),track.get_center().y-15.))
	_check(seq.tick==seq.origin and not seq.playing,"triângulo da origem exata")
	_click(_button_area("seq_pause").get_center())
	_check(seq.playing,"reproduzir pelo mouse")
	_mouse(track.get_center())
	_check(not seq.playing and seq.tick==roundi(.5*seq.last),"arrastar pausa a reprodução")
	_move(Vector2(track.end.x+10.,450.))
	_mouse(Vector2(track.end.x+10.,450.),MOUSE_BUTTON_LEFT,false)
	_check(seq.tick==seq.last and ui.stage.yaw==yaw,"tempo não orbita quando sai do trilho")
	_mouse(Vector2(960.,400.))
	_move(track.get_center())
	_mouse(track.get_center(),MOUSE_BUTTON_LEFT,false)
	_check(seq.tick==seq.last and ui.stage.yaw!=yaw,"órbita não muda o tempo")
	_mouse(track.get_center())
	root.focus_exited.emit()
	_move(Vector2(track.position.x,450.))
	_check(seq.tick==roundi(.5*seq.last),"interromper o arraste ao perder o foco")
	_key(KEY_UP)
	var chosen := seq.tick
	var target := seq.bench.snapshot()
	_key(KEY_ESCAPE)
	_check(not seq.active and ui.paused and ui.bench.snapshot()==target and ui.bench==ui.stage.bench and ui.panel.b==ui.bench,"congelar e instalar amostra")
	_check(absf(ui.sample_s-chosen*DT)<1.e-8 and not ui.modified and ui.reference==base,"ponto selecionado e comparação preservados")
	_check(ui._save_slot(0)=="","salvar ponto da sequência")
	ui._record_series(folder)
	_key(KEY_F3)
	_check(not seq.active and ui.series.active and ui.bench.snapshot()==target,"preservar série ativa")
	_check(ui.series.stop(),"encerrar série")
	_key(KEY_F3)
	_check(seq.active and seq.tick==chosen,"retomar a partir do novo ponto")
	_key(KEY_F3)
	_check(not seq.active and ui.bench.snapshot()==target,"cancelar pelo teclado")
	_key(KEY_ESCAPE)
	_check(menu.screen=="review" and rec.tick==Files.DIVE_MINIMUM and checkpoint==rec._frame.capture(),"voltar à revisão sem deslocamento")
	_check(app.review.telemetry.delta.mark==Files.DIVE_REFERENCE and not rec.playing,"comparação original intacta")
	_key(KEY_ESCAPE)
	for study in [Files.Demo.SMOKE,Files.Demo.CRASH]:
		menu._nav(1,0)
		menu.accept()
		menu.library.finish(menu,true)
		_check(menu.screen=="review" and menu.library.files.demo==study,"abrir estudo "+str(study))
		if menu.screen!="review": break
		var from := 636 if study==Files.Demo.SMOKE else 642
		app.review._jump(app,from)
		checkpoint = rec._frame.capture()
		_key(KEY_T)
		_key(KEY_F2)
		ui = app.tunnel
		_key(KEY_F3)
		_key(KEY_SPACE)
		for i in 2: app._physics_process(DT)
		_check(ui.sequence.tick==from+2,"progresso de dois passos")
		_key(KEY_SPACE)
		if study==Files.Demo.SMOKE:
			_check(ui.bench.f.fire>0. and app.sortie.f.fire==0.,"chama somente na réplica")
			ui._sequence_action("seek",1200)
			await _shot("sequencia_fogo")
			if shots:
				_check(ui.stage._fire.flames.emitting and ui.stage._fire.flames.speed_scale==0.,"chama em pausa")
				ui._sequence_action("seek",636)
				await _shot("antes_da_ignicao")
				_check(not ui.stage._fire.flames.emitting and not ui.stage._fire.smoke.emitting,"recuar limpa a pluma")
				ui._sequence_action("seek",1200)
		else:
			_check(ui.bench.bore_diameter>.49 and app.sortie.f.perforation.w==0.,"a abertura surge no suporte")
			_tap(JOY_BUTTON_Y)
			await _shot("sequencia_furo")
			ui._sequence_action("seek",11770)
			_check(ui.bench.drive==T.BARE and ui.bench.thrust==0. and ui.sequence.broken,"sem o propulsor destacado")
			ui._sequence_action("seek",640)
			_check(ui.bench.drive==T.PISTON and ui.bench.bore_diameter==0. and not ui.sequence.broken,"recuar à condição intacta")
		_tap(JOY_BUTTON_B)
		_check(not ui.sequence.active and ui.paused,"congelar no controle")
		_key(KEY_ESCAPE)
		_check(not app.tunnel and rec.tick==from and rec._frame.capture()==checkpoint,"evento não vaza para o voo")
		_key(KEY_ESCAPE)
	app.queue_free()
	await process_frame
	print("SEQUENCE_UI checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))
