# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Load recorded commands into practice mode. Closing the review (or
## finishing a practice session) restores the pilot's previous flight plan.
const Files := preload("res://play/archive.gd")
var files := Files.new()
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


func accept(m) -> void:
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
	var plan := Files.settings(m.s)
	if not files.restore(index-1,m.app.recorder,m.s):
		_message = files.error
		return
	slot = index-1
	_backup = plan
	m.app._has_result = true
	m.app._last_ice = -1.
	m.app.pilot.reset(m.s.f)
	m.app.controls.clear()
	m.app.camera.reset(false)
	m.app.review.open(m.app,true)


func _save(m,replace: bool) -> void:
	_success = files.save(m.cursor,m.app.recorder,replace)
	_message = "Voo salvo no espaço %02d." % (m.cursor+1) if _success else files.error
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
			"Uma gravação guarda até dois minutos do seu voo.",789,499,26,m.DIM)
		return
	m._txt(data.title,789,429,55,m.PAPER,m.TALL,850)
	m._rule(789,465,812,Color(m.PAPER,.27))
	m._txt("TEMPO",789,521,19,m.DIM,m.SEMI)
	m._txt(_duration(data.duration),789,563,32,m.PAPER,m.SEMI)
	m._txt("OCORRÊNCIA",1010,521,19,m.DIM,m.SEMI)
	m._txt(data.incident if data.incident else "Voo sem incidentes",1010,563,29,m.PAPER,m.SEMI,625)
	m._txt("DESFECHO",789,640,19,m.DIM,m.SEMI)
	m._txt(data.result if data.result else "Voo em andamento",789,683,30,m.PAPER,m.SEMI,830)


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
		var y := 309.+i*80.
		m._button(i,"",y,690,80)
		var fg: Color = m.INK if i==m.cursor else m.PAPER
		m._txt(prefix,22,y+48,24,m.INK if i==m.cursor else m.GOLD,m.SEMI)
		m._txt(name,86,y+48,27,fg,m.SEMI,439)
		if data.has("duration"):
			m._txt(_duration(data.duration),532,y+47,23,fg,m.REG,88,HORIZONTAL_ALIGNMENT_RIGHT)
	var item := entries[m.cursor]
	var tag := "VOO ATUAL" if saving else ("EXEMPLO    /    PT-SDV" if m.cursor==0 else
			_date(item.get("stamp","")) if item.has("stamp") else "ESPAÇO %02d" % m.cursor)
	_info(m,current if saving else item,tag)
	if not _message.is_empty():
		m._txt(_message,789,783,26,m.MINT if _success else m.GOLD,m.SEMI,872)
	elif saving:
		var old := _date(item.get("stamp",""))
		m._txt("A gravação inclui os comandos e o estado do avião.",789,783,26,m.PAPER,m.SEMI)
		m._txt("Você poderá rever o voo e assumir os comandos." if item.is_empty() else
			"Espaço ocupado    •    "+old,789,828,24,m.DIM)
	elif item.has("duration"):
		var key := "L3" if m.pilot.prefer_pad else "I"
		var take := "Quadrado" if m.pilot.prefer_pad else "F5"
		var tip := "%s    Inspecionar o impacto em câmera lenta" % key if item.meteor else "Use a linha do tempo para escolher um instante."
		m._txt(tip,789,783,26,m.MINT,m.SEMI,870)
		m._txt("%s    Assumir os comandos em treino" % take,789,828,25,m.PAPER,m.SEMI,870)
	else:
		m._txt("Durante o voo, abra a pausa e escolha Salvar voo.",789,783,25,m.DIM)
