# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Escolha de condições de bancada. A janela não altera o modelo, o voo
## ou a série em gravação. Só uma ação confirmada volta ao laboratório.
const View := preload("res://ui/tunnel_draw.gd")
const BACK := Rect2(1220.,257.,254.,55.)
const UPPER := Rect2(1136.,464.,338.,70.)
const LOWER := Rect2(1136.,550.,338.,70.)
var visible := false
var slot := 0
var confirming := false
var message := ""
var _records: Array[Dictionary] = []
var _short := PackedStringArray()
var _titles := PackedStringArray()
var _lower := false
var _recording := false


func open(records: Array[Dictionary], recording: bool) -> void:
	_records = records
	_short.clear()
	_titles.clear()
	for row in records:
		var name_ := _name(row)
		_short.append(_fit(name_,View.SEMI,23,258.))
		_titles.append(_fit(name_,View.TALL,35,650.))
	_recording = recording
	visible = true
	confirming = false
	_select(slot)


func _select(index: int) -> void:
	slot = wrapi(index,0,3)
	message = ""
	_lower = not _readable()


func _readable() -> bool:
	return not _recording and not _records[slot].is_empty() and str(_records[slot].get("error","")).is_empty()


func _back() -> StringName:
	if not confirming: return &"back"
	confirming = false
	_lower = true
	return &""


func _press(lower: bool) -> StringName:
	if confirming:
		# Cancelar ocupa o lugar do botão Salvar. Um clique duplo ou
		# duas ativações seguidas nunca substituem uma condição.
		if lower: return _back()
		confirming = false
		_lower = true
		return &"save"
	if not lower:
		if _readable(): return &"restore"
		return &""
	if _records[slot].is_empty(): return &"save"
	confirming = true
	message = ""
	_lower = true
	return &""


func _tab(i: int) -> Rect2:
	return Rect2(446.+346.*i,348.,336.,70.)


func handle(event: InputEvent, point: Vector2) -> StringName:
	var move := Vector2i.ZERO
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT: move = Vector2i.LEFT
			KEY_RIGHT: move = Vector2i.RIGHT
			KEY_UP: move = Vector2i.UP
			KEY_DOWN: move = Vector2i.DOWN
			KEY_ENTER,KEY_KP_ENTER: return _press(_lower)
			KEY_ESCAPE,KEY_BACKSPACE: return _back()
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: move = Vector2i.LEFT
			JOY_BUTTON_DPAD_RIGHT: move = Vector2i.RIGHT
			JOY_BUTTON_DPAD_UP: move = Vector2i.UP
			JOY_BUTTON_DPAD_DOWN: move = Vector2i.DOWN
			JOY_BUTTON_A: return _press(_lower)
			JOY_BUTTON_B: return _back()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if BACK.has_point(point): return _back()
		if UPPER.has_point(point): return _press(false)
		if LOWER.has_point(point): return _press(true)
		if not confirming:
			for i in 3:
				if _tab(i).has_point(point): _select(i)
	if move.x and not confirming: _select(slot+move.x)
	if move.y and (confirming or _readable()): _lower = not _lower
	return &""


func _name(row: Dictionary) -> String:
	if row.is_empty(): return "Vazio"
	if not str(row.get("error","")).is_empty(): return "Indisponível"
	return str(row.get("model","")).replace("\n"," ").replace("\r"," ").strip_edges()


func _fit(text: String, font: Font, points: int, width: float) -> String:
	if font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x<=width: return text
	var suffix := "…"+text.right(6)
	var head := text.left(mini(36,text.length()-7))
	while not head.is_empty() and font.get_string_size(head+suffix,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x>width:
		head = head.left(-1)
	return head+suffix


func _date(value: String) -> String:
	if value.length()!=19: return ""
	return "Salva em %s/%s/%s às %s" % [value.substr(8,2),value.substr(5,2),value.left(4),value.right(8)]


func _button(ui: View, rect: Rect2, text: String, selected := false, active := true) -> void:
	var hover := active and rect.has_point(ui.pointer)
	ui.draw_rect(rect,ui.GOLD if selected else (ui.RULE if hover else ui.CHIP if active else ui.DEEP))
	ui._txt(text,rect.position.x,rect.get_center().y+8.,24,ui.INK if selected else ui.PAPER if active else ui.DIM,
		ui.SEMI,rect.size.x,HORIZONTAL_ALIGNMENT_CENTER)


func draw(ui: View) -> void:
	ui.hits.clear()
	ui.draw_rect(Rect2(-ui.offset(),ui.size),Color(ui.DEEP,.85))
	ui.draw_rect(Rect2(390,214,1140,652),ui.BLUE)
	ui._line(390,214,1140,ui.MINT,4.)
	ui._txt("Condições salvas",446,302,47,ui.PAPER,ui.TALL)
	var pad: bool = ui.app.pilot.prefer_pad
	_button(ui,BACK,"Voltar   ·   "+("Círculo" if pad else "Esc"))
	for i in 3:
		var tab := _tab(i)
		var tint := ui.MINT if i==slot else (ui.RULE if not confirming and tab.has_point(ui.pointer) else ui.CHIP)
		var color := ui.INK if i==slot else ui.PAPER
		ui.draw_rect(tab,tint)
		ui._txt(str(i+1),tab.position.x+21.,392.,29,color,ui.SEMI)
		ui._txt(_short[i],tab.position.x+56.,391.,23,color,ui.SEMI)
	var row := _records[slot]
	var error := str(row.get("error",""))
	var title := _titles[slot] if not row.is_empty() else "Espaço %d vazio" % (slot+1)
	ui._txt(title,446,494,35,ui.PAPER,ui.TALL)
	var body := str(row.get("label",""))
	if row.is_empty(): body = "Salve a condição atual para repetir o ensaio em outra sessão."
	elif not error.is_empty(): body = error
	ui.draw_multiline_string(ui.REG,Vector2(446.,542.),body,HORIZONTAL_ALIGNMENT_LEFT,650.,24,3,ui.PAPER)
	if not row.get("date","").is_empty(): ui._txt(_date(row.date),446,638,22,ui.DIM)
	_button(ui,UPPER,"Substituir" if confirming else "Restaurar",not _lower,confirming or _readable())
	_button(ui,LOWER,"Cancelar" if confirming else "Salvar aqui",_lower)
	var note := "O ensaio reabre pausado. A câmera e as opções de voo livre ficam fora do registro."
	var accent := ui.DIM
	if confirming:
		note = "Substituir a condição %d? Os ajustes salvos neste espaço serão perdidos." % (slot+1)
		accent = ui.GOLD
	elif not message.is_empty():
		note = message
		accent = ui.GOLD
	elif _recording:
		note = "Para restaurar, encerre a gravação da série. Você ainda pode salvar a condição atual."
	elif not error.is_empty():
		note = "Use Salvar aqui para substituir este registro. O jogo pedirá confirmação."
	elif row.get("external",false):
		note = "Monte primeiro o mesmo arquivo, com a mesma escala e os mesmos eixos."
	ui.draw_multiline_string(ui.REG,Vector2(446.,705.),note,HORIZONTAL_ALIGNMENT_LEFT,1028.,23,2,accent)
	ui._line(446,765,1028)
	var hint := "" if confirming else "← →   Espaço        "
	if confirming or _readable(): hint += "↑ ↓   Ação        "
	ui._txt(hint+("Cruz" if pad else "Enter")+"   Confirmar",446,820,23,ui.DIM)
