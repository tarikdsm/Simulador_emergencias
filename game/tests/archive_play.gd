# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Exercise the library through the same pad events as the player. Test-only
## saves are isolated even if a real flight is already present on this PC.
const Game := preload("res://main.gd")
const Controls := preload("res://tests/taxi_route.gd").Controls
const Files := preload("res://play/archive.gd")
var game: Game
var pad := Controls.new()
var failures := 0
var checks := 0


func _init() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool,what: String) -> void:
	checks += 1
	if ok: return
	printerr("FAIL ",what)
	failures += 1


func select_row(row: int) -> void:
	for i in posmod(row-game.menu.cursor,game.menu._count()): pad.tap(JOY_BUTTON_DPAD_DOWN)
	pad.tap(JOY_BUTTON_A)
	if game.menu.library.busy(): game.menu.library.finish(game.menu,true)


func check_cancel(keyboard: bool) -> void:
	var m := game.menu
	var files := m.library.files
	var plan := Files.settings(game.sortie)
	var choice := files.demo
	var current := m.cursor
	pad.tap(JOY_BUTTON_A)
	_check_started()
	pad.tap(JOY_BUTTON_DPAD_RIGHT)
	pad.tap(JOY_BUTTON_DPAD_DOWN)
	pad.tap(JOY_BUTTON_A)
	if keyboard:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = true
		game._input(key)
	else: pad.tap(JOY_BUTTON_B)
	m.library.finish(m,true)
	check(m.screen=="archive" and m.cursor==current and files.demo==choice,"cancelar sem trocar exemplo")
	check(m.library.reader.aborted and not m.library.reader.reading(),"interromper leitura")
	check(Files.settings(game.sortie)==plan and not m.library._message.is_empty(),"cancelamento preserva configuração")


func _check_started() -> void:
	var m := game.menu
	check(m.screen=="archive" and m.library.reader.reading() and m.library._message.is_empty(),
		"leitura em curso sem alertas anteriores")


func check_truncated(path: String) -> void:
	var m := game.menu
	var good := FileAccess.get_file_as_bytes(path)
	var old := cursor_bytes()
	var plan := Files.settings(game.sortie)
	var selected := m.cursor
	var reader := m.library.reader
	pad.tap(JOY_BUTTON_A)
	_check_started()
	# Trocar o conteúdo depois que a leitura terminou, antes da entrega.
	if not reader.reading(): return
	while not WorkerThreadPool.is_task_completed(reader._task): await process_frame
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(good.slice(0,-1))
	file.close()
	m.library.finish(m,true)
	check(m.screen=="archive" and m.library.files.error.contains("mudou") and cursor_bytes()==old,
		"descartar a versão anterior à mudança do arquivo")
	select_row(selected)
	check(m.screen=="archive" and m.cursor==selected and not m.library.files.error.is_empty(),"arquivo truncado")
	check(old==cursor_bytes() and plan==Files.settings(game.sortie),"falha conserva voo e plano")
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(good)
	file.close()
	pad.tap(JOY_BUTTON_A)
	_check_started()
	# O jogo consulta o trabalhador no início de cada quadro da cena.
	for i in 600:
		if not reader.reading(): break
		game._process(1./60.)
		await process_frame
	check(m.screen=="review" and m.library.files.error.is_empty(),"reabrir gravação corrigida no mesmo espaço")
	check_opening()
	pad.tap(JOY_BUTTON_B)


func check_opening() -> void:
	var rec := game.recorder
	var at := rec.tick
	var initial := var_to_bytes(rec._frame.capture())
	rec.seek(rec.end)
	check(var_to_bytes(rec._frame.capture())==var_to_bytes(rec._live),"guardar o fim do voo antes da busca")
	rec.seek(at)
	check(var_to_bytes(rec._frame.capture())==initial,"reabrir o instante exato da apresentação")


func cursor_bytes() -> PackedByteArray:
	var r := game.recorder
	return var_to_bytes([r.tick,r.current,r._advance,r.advanced_events,r._frame.capture()])


func check_scrubbing(source: String) -> void:
	var rec := game.recorder
	var at := rec.tick
	var preserved := var_to_bytes([rec._events,rec._live])
	var offsets := [0,1,1,2,16,29,30,31,1,-1,0]
	var actual: Array[PackedByteArray] = []
	for d in offsets:
		game.review._jump(game,at+d)
		actual.append(cursor_bytes())
	for i in offsets.size():
		rec.seek(at+offsets[i])
		check(actual[i]==cursor_bytes(),"arraste após "+source+" em "+str(i))
	check(preserved==var_to_bytes([rec._events,rec._live]),"eventos e retorno após "+source)


func check_writing(path: String) -> void:
	var m := game.menu
	var lib := m.library
	var writer := lib.writer
	var previous := FileAccess.get_file_as_bytes(path)
	lib.files.write_enabled = false
	select_row(1)
	select_row(1)
	check(not lib.busy() and not lib._success and not lib._message.is_empty() and
		FileAccess.get_file_as_bytes(path)==previous,"erro ao salvar preserva o espaço ocupado")
	lib.files.write_enabled = true
	for early in [true,false]:
		select_row(1)
		check(m.screen=="replace" and not lib.busy(),"pedir confirmação antes de gravar")
		pad.tap(JOY_BUTTON_DPAD_DOWN)
		pad.tap(JOY_BUTTON_A)
		check(m.screen=="store" and writer.writing() and not lib._success and lib._message.is_empty(),
			"limpar aviso da tentativa anterior")
		if not writer.writing(): return
		var task := writer._task
		pad.tap(JOY_BUTTON_DPAD_DOWN)
		pad.tap(JOY_BUTTON_A)
		check(m.cursor==1 and writer._task==task,"bloquear seleção e duplo envio enquanto salva")
		if not early:
			while not WorkerThreadPool.is_task_completed(task): await process_frame
		pad.tap(JOY_BUTTON_B)
		lib.finish(m,true)
		if writer.aborted:
			check(early and not lib._success and lib._message.contains("cancelada") and
				FileAccess.get_file_as_bytes(path)==previous,"cancelar antes da troca preserva o arquivo")
		else:
			check(lib._success and lib._message.contains("02") and not lib.files.describe(1).is_empty(),
				"cancelamento tardio conserva a confirmação")
	check(not lib.busy() and lib._success,"segunda tentativa publicada")


func check_restarts() -> void:
	var rec := game.recorder
	var reader := game.menu.library.reader
	for i in 4:
		var previous: Array = rec._checkpoints[rec.start]
		var saved := var_to_bytes(previous)
		game.depart(0,true)
		check(rec.end==0 and rec._checkpoints.size()==1 and not is_same(previous,rec._checkpoints[0]),
			"índice independente no novo voo "+str(i))
		for step in 31: game._physics_process(rec.DT)
		check(rec.end==31 and rec._checkpoints.size()==2 and var_to_bytes(previous)==saved,
			"quadro ainda referenciado após reiniciar "+str(i))
	game.home()
	game.menu.library.open(game.menu,false)
	pad.tap(JOY_BUTTON_A)
	_check_started()
	pad.tap(JOY_BUTTON_B)
	game.queue_free()
	await process_frame
	await process_frame
	check(reader.aborted and not reader.pending(),"encerrar com descarte e abertura cancelada")


func _run() -> void:
	game = Game.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.pilot.pad = pad.DEVICE
	var m := game.menu
	var rec := game.recorder
	var s := game.sortie
	var files := m.library.files
	check(not files.write_enabled,"test writes disabled")
	files.directory = "user://ensaios/painel-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	files.write_enabled = true
	s.custom_speed = 93
	s.remaining_l = 82.
	s.origin = 2
	var previous := Files.settings(s)
	var best := game.cfg.best.duplicate(true)
	select_row(m.HOME.find("Voos salvos"))
	check(m.screen=="archive" and m._count()==7 and m.cursor==0,"library")
	check(m.library.entries[0].get("meteor",false),"demo preview")
	check(m.library.entries[0].has("pilot"),"estado do piloto na prévia")
	check_cancel(true)
	check_cancel(false)
	for study in [Files.Demo.DIVE,Files.Demo.SMOKE,Files.Demo.CRASH]:
		pad.tap(JOY_BUTTON_DPAD_RIGHT)
		check(m.cursor==0 and files.demo==study and m.library.entries[0].has("pilot"),"exemplo selecionado")
		select_row(0)
		check(m.screen=="review" and rec.practice and not rec.playing,"exemplo em revisão")
		if m.screen!="review":
			quit(1)
			return
		check_opening()
		var data := game.review.telemetry
		match study:
			Files.Demo.DIVE:
				check(rec.tick==Files.DIVE_MINIMUM and data.active and data.delta.mark==Files.DIVE_REFERENCE,"mergulho na amostra quase vertical")
				pad.tap(JOY_BUTTON_BACK)
				check(game.tunnel and game.tunnel.from_review,"copiar o mergulho ao túnel")
				if game.tunnel: game.close_tunnel()
				check(rec.tick==Files.DIVE_MINIMUM and data.delta.mark==Files.DIVE_REFERENCE,"preservar intervalo")
				check_scrubbing("fechar o túnel")
			Files.Demo.SMOKE:
				check(data.pilot and s.f.occupant.blackout_count==0,"instante anterior ao desmaio")
				pad.move(JOY_AXIS_TRIGGER_LEFT,.8)
				pad.tap(JOY_BUTTON_A)
				pad.move(JOY_AXIS_TRIGGER_LEFT,0.)
				check(m.screen=="occupant","relatório no exemplo")
				pad.tap(JOY_BUTTON_B)
				check(m.screen=="review","retorno do relatório")
				check_scrubbing("fechar o relatório do piloto")
				pad.tap(JOY_BUTTON_DPAD_RIGHT)
				check(s.f.occupant.blackout_count==1 and s.f.occupant.cause==s.f.occupant.Cause.SMOKE,"desmaio")
			Files.Demo.CRASH:
				check(data.pilot and rec.tick==rec._crash-rec.HZ,"antes da queda")
				pad.tap(JOY_BUTTON_DPAD_RIGHT)
				check(s.f.crashed and s.f.occupant.state==s.f.occupant.State.WELL,"contato")
				pad.tap(JOY_BUTTON_DPAD_RIGHT)
				check(s.f.occupant.state==s.f.occupant.State.UNCONSCIOUS and s.f.occupant.blackout_count==1,"desmaio no choque seguinte")
		pad.tap(JOY_BUTTON_B)
		check(m.screen=="archive" and m.cursor==0 and files.demo==study and previous==Files.settings(s),"retornar do exemplo")
	pad.tap(JOY_BUTTON_DPAD_RIGHT)
	check(files.demo==Files.Demo.LANDING,"voltar ao primeiro exemplo")
	for x in [503.,660.]:
		m.queue_redraw()
		await process_frame
		await process_frame
		var e := InputEventMouseButton.new()
		e.position = Vector2(m.left+x,m.top+349.)
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		game._input(e)
		check(files.demo==(Files.Demo.CRASH if x<510. else Files.Demo.LANDING) and m.screen=="archive","troca por clique")
	select_row(1)
	check(m.screen=="archive" and not m.library._message.is_empty(),"empty")
	select_row(0)
	check(m.screen=="review" and game.review.from_library and rec.practice,"demo in practice")
	if m.screen!="review":
		quit(1)
		return
	var hit := game.review.impact_tick
	check_opening()
	check(rec.tick==hit-360 and s.f.perforation.w==0.,"before")
	pad.tap(JOY_BUTTON_LEFT_STICK)
	check(game.review.inspecting and rec.playing and rec.rate==0,"inspection")
	for i in 900:
		game.review.update(1./60.,game)
		if rec.tick>=hit+5: break
	check(rec.tick>=hit and s.f.perforation.w>.249,"visible cut")
	pad.tap(JOY_BUTTON_A)
	check(not rec.playing,"pausa após a perfuração")
	check_scrubbing("pausar a reprodução")
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="archive" and m.cursor==0 and Files.settings(s)==previous,"plan restored")
	select_row(0)
	pad.tap(JOY_BUTTON_DPAD_RIGHT)
	var kept: Array = rec._checkpoints[rec.start]
	var kept_bytes := var_to_bytes(kept)
	pad.tap(JOY_BUTTON_X)
	check(m.screen=="flight" and rec.practice and not game.review.from_library and game._has_result,"take over")
	check(rec.end==hit-240,"cut at cursor")
	for i in 320: game._physics_process(1./120.)
	check(s.f.perforation.w>.249 and rec.end==hit+80,"new timeline")
	check(is_same(kept,rec._checkpoints[rec.start]) and var_to_bytes(kept)==kept_bytes,
		"a prática conserva a parte anterior da gravação")
	pad.tap(JOY_BUTTON_START)
	var last := rec._frame.capture()
	select_row(m.PAUSE.find("Salvar voo"))
	check(m.screen=="store" and m._count()==6,"slots")
	for i in 3:
		game._process(1./60.)
		game._physics_process(1./120.)
	check(rec._frame.capture()==last,"paused")
	select_row(1)
	var path := files.path_for(1)
	check(m.library._success and FileAccess.file_exists(path),"saved")
	await check_writing(path)
	var bytes := FileAccess.get_file_as_bytes(path)
	select_row(1)
	check(m.screen=="replace" and m.cursor==0,"keep first")
	game._process(1./60.)
	pad.tap(JOY_BUTTON_A)
	check(rec._frame.capture()==last and m.screen=="store" and m.cursor==1,"kept")
	check(FileAccess.get_file_as_bytes(path)==bytes,"untouched")
	pad.tap(JOY_BUTTON_B)
	pad.tap(JOY_BUTTON_START)
	for i in 20: game._physics_process(1./120.)
	pad.tap(JOY_BUTTON_START)
	select_row(m.PAUSE.find("Salvar voo"))
	select_row(1)
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="store" and m.cursor==1 and FileAccess.get_file_as_bytes(path)==bytes,"cancel replace")
	select_row(1)
	select_row(1)
	check(m.screen=="store" and m.library._success and FileAccess.get_file_as_bytes(path)!=bytes,"confirmed")
	pad.tap(JOY_BUTTON_B)
	select_row(m.PAUSE.find("Menu inicial"))
	check(m.screen=="home" and Files.settings(s)==previous,"return after practice")
	select_row(m.HOME.find("Voos salvos"))
	select_row(2)
	check(rec.end==hit+100 and m.screen=="review" and game.review.impact_tick==hit,"local replay")
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="archive" and m.cursor==2,"same slot")
	await check_truncated(path)
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="home" and m.cursor==m.HOME.find("Voos salvos"),"home focus")
	check(best==game.cfg.best and Files.settings(s)==previous,"no records or preferences changed")
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var folder := ProjectSettings.globalize_path(files.directory)
	if DirAccess.dir_exists_absolute(folder): check(DirAccess.remove_absolute(folder)==OK,"folder cleaned")
	await check_restarts()
	print("LIBRARY checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))
