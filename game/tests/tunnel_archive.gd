# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/tunnel_play.gd"
## Entradas reais do túnel com armazenamento isolado em .cache.
var folder := ""


func _open() -> void:
	app.open_tunnel()
	ui = app.tunnel
	ui.slot_folder = folder


func _finish() -> void:
	app.queue_free()
	await process_frame
	print("CONDITIONS_UI checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.pilot.pad = PAD
	folder = "res://../.cache/conditions-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	_open()
	ui.select(1)
	ui._tab(0)
	ui._set_value(0,42.)
	ui._set_value(2,6.)
	ui.mark_reference()
	var base := ui.reference.duplicate()
	var air := app.sortie.free_air.duplicate()
	var first := ui.bench.snapshot()
	_key(KEY_UP)
	_check(ui.panel.items[ui.panel.cursor].id==&"archive","Vento oferece as condições no fim da lista")
	_key(KEY_ENTER)
	var a := ui.archive
	_check(a.visible and a.slot==0 and ui._slot_info(0).is_empty(),"abrir no primeiro espaço vazio")
	if not a.visible:
		await _finish()
		return
	for key in [KEY_M,KEY_P,KEY_F1,KEY_F2,KEY_TAB,KEY_6,KEY_SPACE,KEY_Z,KEY_B]: _key(key)
	for i in 30: ui.physics(DT)
	ui._drop(PackedStringArray(["res://art/plane/ensaios/painel-integro.obj"]))
	_check(ui.bench.snapshot()==first and not ui.scan and not ui.cut and not ui.manual and not ui.wide
		and not ui.panel.mount and not ui.paused and ui.panel.group==0,"janela isola entrada e relógio")
	_key(KEY_ENTER)
	_check(not a.visible and not ui._slot_info(0).is_empty() and not ui.paused,"salvar condição e continuar")
	_check(ui.reference==base and app.sortie.free_air==air,"salvar não altera a comparação nem o ar livre")
	if a.visible:
		await _finish()
		return
	_key(KEY_ENTER)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_check(a.confirming,"pedir confirmação antes de substituir")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	_check(a.slot==0 and a.visible and not a.confirming,"confirmação começa em cancelar e trava o espaço")
	_key(KEY_ESCAPE)
	_check(not a.visible and app.tunnel==ui,"voltar sem sair do túnel")
	app.close_tunnel()
	await process_frame
	_open()
	a = ui.archive
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_A)
	_check(a.visible and not ui._slot_info(0).is_empty(),"reencontrar o registro após fechar a bancada")
	_tap(JOY_BUTTON_A)
	_check(not a.visible and ui.paused and ui.bench.speed==42. and is_equal_approx(rad_to_deg(ui.bench.incidence),6.),
		"Restaurar pelo controle recupera a condição em pausa")
	if a.visible:
		await _finish()
		return
	_key(KEY_F2)
	_check(ui.panel.group==6,"Sonda 3D disponível depois da restauração")
	_key(KEY_F2)
	_check(ui.panel.group==0 and ui.panel.cursor==0,"a sonda retorna a Vento")
	ui._set_value(0,23.)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	_check(not a.visible and not ui._slot_info(1).is_empty() and ui.paused,"salvar no segundo espaço sem soltar a pausa")
	var second := ui._slot_info(1)
	ui._set_value(0,36.)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	_check(a.visible and not a.confirming and ui._slot_info(1)==second,"Círculo cancela só a substituição")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_A)
	_check(not a.visible and ui._slot_info(1)!=second,"substituir após confirmação no controle")
	await _render()
	var button := Rect2()
	for h in ui.hits:
		if h.key=="item" and h.index==ui.panel.items.size()-1: button = h.rect
	_check(button.has_area() and button.end.y<=841.,"último botão dentro da coluna de ajustes")
	if not button.has_area():
		await _finish()
		return
	_click(button.get_center())
	_click(a._tab(0).get_center())
	_click(a.LOWER.get_center())
	_click(a.LOWER.get_center(),true)
	_check(a.visible and not a.confirming and a.slot==0,"clique duplo não substitui")
	_click(a.UPPER.get_center())
	_check(ui.paused and not a.visible and ui.bench.speed==42.,"primeiro espaço intacto e recuperável pelo mouse")
	_key(KEY_SPACE)
	ui._record_series(folder)
	_check(ui.series.active,"iniciar série de dados")
	_key(KEY_UP)
	_key(KEY_ENTER)
	_click(a.UPPER.get_center())
	_check(a.visible and ui.series.active and not ui.paused,"gravação impede restaurar")
	_click(a._tab(2).get_center())
	_click(a.LOWER.get_center())
	_check(not a.visible and ui.series.active and not ui._slot_info(2).is_empty(),"salvar no terceiro espaço durante uma série")
	ui.physics(DT)
	_check(ui.series.tick==1 and ui.series.stop(),"gravação preservada")
	_key(KEY_ENTER)
	_key(KEY_RIGHT)
	_check(a.slot==0,"último e primeiro espaços são vizinhos")
	_key(KEY_LEFT)
	_click(a.BACK.get_center())
	_check(not a.visible and ui.panel.group==0,"voltar pelo mouse")
	var path := Lab.Conditions.path_for(folder,2)
	var bad := FileAccess.open(path,FileAccess.WRITE)
	if bad:
		bad.store_line("teste de conteúdo inválido")
		bad.close()
	_key(KEY_ENTER)
	_click(a.UPPER.get_center())
	_check(a.visible and not ui._slot_info(2).get("error","").is_empty(),"condição inválida não permite restaurar")
	_key(KEY_ENTER)
	_check(a.confirming,"arquivo inválido também exige confirmação")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_check(not a.visible and app.tunnel==ui,"Esc volta em duas etapas")
	_check(a._date("2026-12-30 13:45:21")=="Salva em 30/12/2026 às 13:45:21","data local em português")
	_check(ui._slot_info(0)!=ui._slot_info(1) and ui._slot_info(1)!=ui._slot_info(2),"três posições independentes")
	_external_condition()
	_check(app.sortie.free_air==air,"restaurar não aplica o ar ao voo livre")
	await _finish()


func _external_condition() -> void:
	var path := "res://art/plane/visitante.glb"
	var a := ui.archive
	_check(ui.import_glb(path),"instalar modelo externo de teste")
	ui._tab(0)
	ui._set_value(0,19.)
	_key(KEY_UP)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_key(KEY_UP)
	_key(KEY_ENTER)
	_check(not a.visible and ui._slot_info(2).get("external",false),"substituir a posição inválida pelo ensaio da malha")
	if a.visible: return
	ui._trainer()
	ui._tab(0)
	var prior := ui.bench.snapshot()
	_key(KEY_UP)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check(a.visible and a.message==ui.Conditions.WRONG_MODEL and ui.bench.snapshot()==prior,
		"explicar por que a restauração requer o mesmo modelo externo")
	_key(KEY_ESCAPE)
	_check(ui.import_glb(path),"montar de novo o modelo externo")
	ui._tab(0)
	_key(KEY_UP)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check(not a.visible and ui.paused and ui.bench.speed==19.,"restaurar com o modelo correspondente")
