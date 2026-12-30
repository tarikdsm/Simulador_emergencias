# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Load recorded commands into practice mode. Closing the review (or
## finishing a practice session) restores the pilot's previous flight plan.
const Reader := preload("res://play/archive_reader.gd")
const Files := Reader.Files
const TITLES := ["Pedra no céu","Mergulho quase vertical","Fumaça na cabine","Impactos sucessivos"]
const TOPIC := ["","Velocidade horizontal","Desmaio por fumaça","Asa perfurada e queda"]
const TIPS := ["","Na revisão, use %s para ver as forças do trecho.",
		"Acompanhe o desmaio e a exposição ao calor.","Compare a perda da asa e a lesão no choque seguinte."]
var files := Files.new()
var reader := Reader.new()
var writer := preload("res://play/archive_writer.gd").new()
var _started_ms := 0
var _plan := {}
var entries: Array[Dictionary] = []
var current: Dictionary = {}
var slot := Files.EXAMPLE
var _backup: Dictionary = {}
var _message := ""
var _success := false
var _selected := -1


func open(m, saving: bool, index := 0) -> void:
	entries.clear()
	if saving:
		current = Files.preview(m.app.recorder)
	else:
		entries.append(files.describe(Files.EXAMPLE))
	for i in Files.SLOTS: entries.append(files.describe(i))
	_selected = index
	_message = ""
	_success = false
	m.show_page("store" if saving else "archive",index)


func restore_settings(s) -> void:
	if _backup.is_empty(): return
	Files.apply_settings(s,_backup)
	_backup.clear()


func changed(index: int) -> void:
	if index==_selected: return
	_selected = index
	_message = ""
	_success = false


func select_demo(m,change: int) -> void:
	if busy(): return
	if m.screen!="archive" or m.cursor!=0: return
	files.demo = wrapi(files.demo+change,0,Files.DEMOS.size()) as Files.Demo
	entries[0] = files.describe(Files.EXAMPLE)
	_message = ""
	m.queue_redraw()


func navigate_demo(m,x: float) -> bool:
	if x>=474. and x<540.: select_demo(m,-1)
	elif x>=624.: select_demo(m,1)
	else: return false
	return true


func accept(m) -> void:
	if busy(): return
	var index: int = m.cursor
	if m.screen=="replace":
		m.back()
		if index==1: _save(m,true)
		return
	changed(index)
	if m.screen=="store":
		if entries[index].is_empty(): _save(m,false)
		else: m.show_page("replace")
		return
	if entries[index].is_empty():
		_message = "Use Salvar voo no menu de pausa para ocupar este espaço."
		return
	_message = ""
	files.error = ""
	if not reader.start(files,index-1,m.s):
		_message = reader.error
		return
	_started_ms = Time.get_ticks_msec()
	_plan = Files.settings(m.s)


func busy() -> bool:
	return reader.reading() or writer.writing()


func pending() -> bool:
	return reader.pending() or writer.writing()


func cancel() -> void:
	if writer.writing(): writer.cancel()
	else: reader.cancel()


func drain() -> void:
	reader.drain()
	if writer.poll(true) and not writer.saved and not writer.aborted: push_warning(writer.error)


func handle_busy(m,event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_BACKSPACE]:
		cancel()
	elif event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_B:
		cancel()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT or (event.button_index==MOUSE_BUTTON_LEFT and
				absf(event.position.y-m.top-1012.)<35. and absf(event.position.x-m.left-80.)<98.):
			cancel()


## No menu, consultar sem bloquear a atualização da cena. Os roteiros
## determinísticos podem aguardar explicitamente a mesma tarefa.
func finish(m,wait := false) -> void:
	if writer.writing():
		if writer.poll(wait) and m.screen=="store" and m.cursor==writer.selected: _saved(m)
		return
	if reader.reading() and (m.screen!="archive" or m.cursor!=reader.slot+1): reader.cancel()
	if not reader.poll(files,m.app.recorder,m.s,wait): return
	var plan := _plan
	_plan = {}
	if m.screen!="archive": return
	m.queue_redraw()
	if reader.aborted:
		_message = "Abertura cancelada."
		return
	if not reader.error.is_empty():
		files.error = reader.error
		_message = reader.error
		entries[m.cursor] = files.describe(m.cursor-1)
		return
	slot = reader.slot
	_backup = plan
	m.app._has_result = true
	m.app._last_ice = -1.
	m.app.pilot.reset(m.s.f)
	m.app.controls.clear()
	m.app.camera.reset(false)
	if slot==Files.EXAMPLE: _show_example(m.app,m.s.f.occupant.first_loss_s)
	else: m.app.review.open(m.app,true)


func _show_example(game,loss: float) -> void:
	var review = game.review
	var rec = game.recorder
	match files.demo:
		Files.Demo.DIVE:
			review.open(game,true,Files.DIVE_REFERENCE)
			review._action(game,12)
			review._action(game,15)
			review._jump(game,Files.DIVE_MINIMUM)
			rec.rate = 1
		Files.Demo.SMOKE:
			review.open(game,true,maxi(rec.start,roundi(loss*rec.HZ)-rec.HZ))
			review._action(game,14)
		Files.Demo.CRASH:
			review.open(game,true,maxi(rec.start,rec._crash-rec.HZ))
			review._action(game,14)
			rec.rate = 1
		_: review.open(game,true)


func _save(m,replace: bool) -> void:
	_success = false
	_message = ""
	_started_ms = Time.get_ticks_msec()
	if not writer.start(files,m.cursor,m.app.recorder,replace): _saved(m)
	m.queue_redraw()


func _saved(m) -> void:
	_success = writer.saved
	files.error = writer.error
	_message = "Voo salvo no espaço %02d." % (m.cursor+1) if _success else writer.error
	entries[m.cursor] = files.describe(m.cursor)
	m.queue_redraw()


func _duration(t: float) -> String:
	var seconds := ceili(t)
	return "%02d:%02d" % [seconds/60,seconds%60]


func _date(stamp: String) -> String:
	if stamp.length()<16: return stamp
	return "%s/%s/%s    %s" % [stamp.substr(8,2),stamp.substr(5,2),stamp.left(4),stamp.substr(11,5)]


func _info(m, data: Dictionary, tag: String) -> void:
	m._txt(tag,789,353,21,m.GOLD,m.SEMI)
	if data.is_empty() or data.get("unavailable",false):
		m._txt("Gravação indisponível" if data else "Espaço livre",789,432,53,m.PAPER,m.TALL)
		m._txt("Este arquivo está incompleto ou pertence a outra versão." if data else
			"A caixa-preta guarda o trecho recente do voo.",789,499,26,m.DIM)
		return
	m._txt(data.title,789,429,55,m.PAPER,m.TALL,850)
	m._rule(789,465,812,Color(m.PAPER,.27))
	m._txt("TEMPO",789,521,19,m.DIM,m.SEMI)
	m._txt(_duration(data.duration),789,563,32,m.PAPER,m.SEMI)
	m._txt("OCORRÊNCIA",1010,521,19,m.DIM,m.SEMI)
	m._txt(data.incident if data.incident else "Voo sem incidentes",1010,563,29,m.PAPER,m.SEMI,625)
	m._txt("DESFECHO",789,640,19,m.DIM,m.SEMI)
	m._txt(data.result if data.result else "Voo em andamento",789,683,30,m.PAPER,m.SEMI,348 if data.has("pilot") else 830)
	if data.has("pilot"):
		m._txt("PILOTO NO FIM DO TRECHO",1168,640,19,m.DIM,m.SEMI)
		m._txt(data.pilot,1168,683,27,m.PAPER,m.SEMI,468)


func draw(m) -> void:
	if m.screen=="replace":
		m._heading("Substituir voo?","CAIXA-PRETA    /    ESPAÇO %02d" % (_selected+1))
		m._button(0,"Manter gravação anterior",325,626,75)
		m._button(1,"Substituir gravação",400,626,75)
		_info(m,entries[_selected],"ESTE VOO SERÁ APAGADO")
		m._txt("Ao confirmar, a gravação anterior será perdida.",789,795,26,m.GOLD,m.SEMI)
		return
	var saving: bool = m.screen=="store"
	changed(m.cursor)
	m._heading("Salvar voo" if saving else "Voos salvos","CAIXA-PRETA    /    NESTE COMPUTADOR")
	for i in entries.size():
		var example: bool = not saving and i==0
		var data := entries[i]
		var prefix := "EX" if example else "%02d" % (i+int(saving))
		var name := "Espaço livre" if data.is_empty() else str(data.get("title","Gravação indisponível"))
		if example and data.has("duration"): name = TITLES[files.demo]
		var y := 309.+i*80.
		m._button(i,"",y,690,80)
		var fg: Color = m.INK if i==m.cursor else m.PAPER
		m._txt(prefix,22,y+48,24,m.INK if i==m.cursor else m.GOLD,m.SEMI)
		m._txt(name,86,y+48,27,fg,m.SEMI,382 if example else 439)
		if example:
			m._arrow(503,y+40,-1.,fg,8.)
			if m.cursor!=0: m._arrow(660,y+40,1.,fg,8.)
			m._txt("%d / %d" % [1+files.demo,Files.DEMOS.size()],535,y+48,24,fg,m.SEMI,92,HORIZONTAL_ALIGNMENT_CENTER)
		elif data.has("duration"):
			m._txt(_duration(data.duration),532,y+47,23,fg,m.REG,88,HORIZONTAL_ALIGNMENT_RIGHT)
	var item := entries[m.cursor]
	var tag := "VOO ATUAL" if saving else ("EXEMPLO    /    PT-SDV" if m.cursor==0 else
			_date(item.get("stamp","")) if item.has("stamp") else "ESPAÇO %02d" % m.cursor)
	var example: bool = not saving and m.cursor==0
	if example and item.has("duration") and files.demo!=Files.Demo.LANDING:
		item = item.duplicate()
		item.title = TITLES[files.demo]
		item.incident = TOPIC[files.demo]
		if files.demo==Files.Demo.DIVE: item.result = "Retomada do voo"
	_info(m,current if saving else item,tag)
	var aborted := writer.aborted if saving else reader.aborted
	if busy() and (aborted or Time.get_ticks_msec()-_started_ms>=100):
		var status := "Salvando voo…" if saving else "Abrindo gravação…"
		m._txt("Cancelando…" if aborted else status,789,783,26,m.MINT,m.SEMI,872)
	elif not _message.is_empty():
		m._txt(_message,789,783,26,m.MINT if _success else m.GOLD,m.SEMI,872)
	elif saving:
		var old := _date(item.get("stamp",""))
		m._txt("Inclui os comandos, o avião e os sensores do piloto.",789,783,26,m.PAPER,m.SEMI)
		m._txt("Você poderá rever o voo e assumir os comandos." if item.is_empty() else
			"Espaço ocupado    •    "+old,789,828,24,m.DIM)
	elif item.has("duration"):
		var key := "L3" if m.pilot.prefer_pad else "I"
		var take := "Quadrado" if m.pilot.prefer_pad else "F5"
		var tip := "%s    Inspecionar o impacto em câmera lenta" % key if item.meteor else "Use a linha do tempo para escolher um instante."
		if example and files.demo!=Files.Demo.LANDING:
			tip = TIPS[files.demo]
			if files.demo==Files.Demo.DIVE: tip = tip % ("L2 + Quadrado" if m.pilot.prefer_pad else "X")
		m._txt(tip,789,783,26,m.MINT,m.SEMI,870)
		m._txt("%s    Assumir os comandos em treino" % take,789,828,25,m.PAPER,m.SEMI,870)
	else:
		m._txt("Durante o voo, abra a pausa e escolha Salvar voo.",789,783,25,m.DIM)
