# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Comandos e faixa de tempo da caixa-preta na bancada. A origem do
## arraste vale até soltar o botão, mesmo ao cruzar a borda da faixa.
const Lab := preload("res://sim/tunnel.gd")
const Sequence := preload("res://play/lab_sequence.gd")
const Stage := preload("res://aircraft/tunnel_stage.gd")
var track := Rect2()
var reading := Rect2()
var trajectory := false
var _bar := Rect2()
var _play := Rect2()
var _rate := Rect2()
var _hold := Rect2()
var _cancel := Rect2()
var _drag := &""
var _grab := Vector2.ZERO
var _button := MOUSE_BUTTON_NONE


func cancel() -> void:
	_drag = &""
	_button = MOUSE_BUTTON_NONE


func _layout(view: Rect2) -> void:
	_bar = Rect2(view.position.x+32.,view.end.y-145.,view.size.x-64.,120.)
	var x := _bar.position.x
	var y := _bar.position.y+12.
	_play = Rect2(x+14.,y,252.,52.)
	_rate = Rect2(_bar.end.x-177.,y,163.,52.)
	track = Rect2(x+458.,y+2.,_bar.size.x-814.,48.)
	_hold = Rect2(_bar.end.x-334.,view.position.y+28.,334.,55.)
	_cancel = Rect2(_hold.position.x-298.,_hold.position.y,286.,55.)
	reading = Rect2(x,_hold.position.y,_cancel.position.x-x-12.,55.)


func _target(s: Sequence, x: float) -> int:
	var u := clampf((x-track.position.x)/track.size.x,0.,1.)
	return roundi(lerpf(s.first,s.last,u))


func _seek(ui, x: float) -> void:
	ui._sequence_action("seek",_target(ui.sequence,x))


func _marker(s: Sequence, point: Vector2) -> int:
	# Em uma gravação longa cada pixel pode cobrir muitos passos.
	# O triângulo escolhe o passo exato, o eixo central continua livre.
	var dy := point.y-track.get_center().y
	if absf(dy)<9. or absf(dy)>24.: return -1
	var tick := s.origin if dy<0. else s.mark
	if tick<s.first or tick>s.last: return -1
	return tick if absf(point.x-_x(s,tick))<=10. else -1


func _mouse(ui, event: InputEventMouse) -> bool:
	var point: Vector2 = event.position-ui.offset()
	ui.pointer = point
	_layout(ui.camera_rect())
	if event is InputEventMouseMotion:
		if _drag==&"mark":
			if _grab.distance_squared_to(point)<9.: return true
			_drag = &"time"
		if _drag==&"time":
			_seek(ui,point.x)
			return true
		return _drag==&"control"
	if not event is InputEventMouseButton: return false
	var id: MouseButton = event.button_index
	if not event.pressed:
		var captured := _drag!=&"camera"
		if id==_button: cancel()
		return captured
	if _drag!=&"": return true
	var belt := _bar.has_point(point) or _hold.has_point(point) or _cancel.has_point(point) or reading.has_point(point)
	if id in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]: return belt
	_button = id
	if not belt:
		_drag = &"camera"
		return false
	_drag = &"control"
	if id!=MOUSE_BUTTON_LEFT: return true
	var mark := _marker(ui.sequence,point)
	if mark>=0:
		_drag = &"mark"
		_grab = point
		ui._sequence_action("seek",mark)
	elif track.has_point(point):
		_drag = &"time"
		_seek(ui,point.x)
	elif _play.has_point(point): ui._sequence_action("pause")
	elif _rate.has_point(point): ui._sequence_action("rate")
	elif _hold.has_point(point): ui._sequence_action("hold")
	elif _cancel.has_point(point): ui._sequence_action("cancel")
	elif reading.has_point(point): _swap_reading(ui)
	return true


func _swap_reading(ui) -> void:
	trajectory = not trajectory
	ui.queue_redraw()


func handle(ui, event: InputEvent) -> bool:
	if event is InputEventMouse: return _mouse(ui,event)
	var step := 0
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT: step = -1 if event.shift_pressed else -Sequence.HZ
			KEY_RIGHT: step = 1 if event.shift_pressed else Sequence.HZ
			KEY_UP: step = 1
			KEY_DOWN: step = -1
			KEY_SPACE,KEY_T,KEY_ESCAPE,KEY_F3,KEY_I:
				if event.echo: return true
				if event.keycode==KEY_SPACE: ui._sequence_action("pause")
				elif event.keycode==KEY_T: ui._sequence_action("rate")
				elif event.keycode==KEY_F3: ui._sequence_action("cancel")
				elif event.keycode==KEY_I: _swap_reading(ui)
				else: ui._sequence_action("hold")
			_: return false
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: step = -Sequence.HZ
			JOY_BUTTON_DPAD_RIGHT: step = Sequence.HZ
			JOY_BUTTON_DPAD_UP: step = 1
			JOY_BUTTON_DPAD_DOWN: step = -1
			JOY_BUTTON_A: ui._sequence_action("pause")
			JOY_BUTTON_RIGHT_SHOULDER: ui._sequence_action("rate")
			JOY_BUTTON_LEFT_SHOULDER: _swap_reading(ui)
			JOY_BUTTON_B: ui._sequence_action("hold")
			JOY_BUTTON_BACK: ui._sequence_action("cancel")
			_: return false
	else: return false
	if step: ui._sequence_action("seek",ui.sequence.tick+step)
	return true


func _x(s: Sequence, tick: int) -> float:
	var fraction := float(tick-s.first)/maxi(1,s.last-s.first)
	return track.position.x+track.size.x*clampf(fraction,0.,1.)


func _time(ui, tick: int) -> String:
	return ui._num(float(tick)/Sequence.HZ,3)+" s"


func _warning(ui) -> String:
	var b: Lab = ui.bench
	var condition := ""
	if b.drive==Lab.BARE: condition = "Motor ou hélice desprendido"
	elif b.f.EngineBay.active_fraction(b.f)>0.: condition = "Fogo no motor" + (" · combustível vazando" if b.f.line_flow_lps>0. else "")
	elif b.f.line_flow_lps>0.: condition = "Vazamento de combustível"
	elif b.f.fire>0.: condition = "Fumaça residual no cofre"
	elif b.carried_line: condition = "Linha de combustível rompida"
	elif b.has_motor_fault(): condition = b.motor_status()
	if ui.sequence.broken and (condition.is_empty() or b.drive==Lab.BARE):
		if not condition.is_empty(): condition += "    ·    "
		condition += "Célula de referência · peças ausentes no voo"
	var air: String = ui._caution() if ui.sequence.exact else "Ar limitado à faixa da bancada"
	if condition.is_empty(): return air
	return condition if air.is_empty() else condition+"    ·    "+air


func label_area(ui) -> Rect2:
	var extra: bool = ui.message_s>0. or not _warning(ui).is_empty()
	return ui.camera_rect().grow_individual(-20.,-170. if extra else -99.,-20.,-164.)


func _action(ui, rect: Rect2, key: String, text: String, primary := false) -> void:
	ui._button("seq_"+key,text,rect.position.x,rect.position.y,rect.size.x,rect.size.y,primary,0,22,ui.MINT)


func _reading(ui, s: Sequence) -> String:
	if trajectory:
		# O referencial é o da gravação. O modelo na bancada não se move.
		var v := s.velocity
		var h := Vector2(v.x,v.z).length()
		var path := rad_to_deg(atan2(v.y,h))
		var angle: String = ui._num(path,3 if absf(path)>89. else 1)+"°" if h>0. or v.y!=0. else "—"
		var total := v.length()
		var precision := 3 if total<1. else (2 if total<99.995 else 1)
		return "Sobre o solo  ·  Horizontal %s m/s  ·  Vertical %s m/s  ·  Trajetória %s  ·  Velocidade total %s m/s" % [
			ui._num(h,3 if h<1. else precision),ui._num(v.y,precision),angle,ui._num(total,precision)]
	var b: Lab = ui.bench
	var stats := "Caixa-preta    ·    Vento  %s m/s    ·    Ataque  %s°    ·    Tração  %s" % [
		ui._num(b.wind.length()),ui._num(b.f.aoa_deg),ui._force(b.thrust)]
	if b.bore_diameter>0.: stats += "    ·    Furo  "+ui._num(100.*b.bore_diameter,1)+" cm"
	elif b.drive==Lab.PISTON: stats += "    ·    "+ui._num(b.f.rpm,0)+" rpm"
	return stats


func _header(ui, s: Sequence, pad: bool) -> void:
	var x := reading.position.x
	var y := reading.position.y
	var tag := ("Vento" if trajectory else "Trajetória")+"   ·   "+("L1" if pad else "I")
	var key_width := 130. if trajectory else 174.
	var key := Rect2(reading.end.x-key_width,y,key_width,reading.size.y)
	var hover: bool = ui._hit("seq_reading",reading)
	ui.draw_rect(reading,Color(ui.DEEP,.93))
	ui.draw_rect(key,ui.RULE if hover else ui.CHIP)
	ui._txt(tag,key.position.x,y+35.,22,ui.MINT,ui.SEMI,key_width,HORIZONTAL_ALIGNMENT_CENTER)
	ui.draw_rect(Rect2(x,y,5.,reading.size.y),ui.MINT if s.playing else ui.GOLD)
	ui._txt(_reading(ui,s),x+17.,y+35.,22 if trajectory else 23,ui.PAPER,ui.SEMI,key.position.x-x-27.)
	_action(ui,_cancel,"cancel","Voltar sem aplicar   ·   "+("Create" if pad else "F3"))
	_action(ui,_hold,"hold","Congelar na bancada   ·   "+("Círculo" if pad else "Esc"),true)
	var warning := _warning(ui)
	if not warning.is_empty() and ui.message_s<=0.:
		var color: Color = Stage.DRAG if ui.bench.f.EngineBay.active_fraction(ui.bench.f)>0. else ui.GOLD
		var width: float = ui.SEMI.get_string_size(warning,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x+42.
		ui.draw_rect(Rect2(x,y+68.,width,50.),Color(ui.DEEP,.94))
		ui._txt(warning,x+21.,y+101.,22,color,ui.SEMI)


func _timeline(ui, s: Sequence) -> void:
	var y := track.get_center().y
	var current := _x(s,s.tick)
	ui._line(track.position.x,y-3.,track.size.x,ui.RULE,6.)
	ui._line(track.position.x,y-3.,current-track.position.x,ui.MINT,6.)
	var origin := _x(s,s.origin)
	var legend := "Entrada   "+_time(ui,s.origin)
	ui._line(origin-1.5,y-14.,3.,ui.PAPER,28.)
	ui.draw_colored_polygon(PackedVector2Array([Vector2(origin-7.,y-21.),Vector2(origin+7.,y-21.),Vector2(origin,y-11.)]),ui.PAPER)
	var right := _bar.end.x-20.
	var base := s.mark>=s.first and s.mark<=s.last
	if base:
		var marker := _x(s,s.mark)
		ui._line(marker-1.5,y-14.,3.,ui.GOLD,28.)
		ui.draw_colored_polygon(PackedVector2Array([Vector2(marker-7.,y+21.),Vector2(marker+7.,y+21.),Vector2(marker,y+11.)]),ui.GOLD)
		var text := "Marca   "+_time(ui,s.mark)
		ui._right(text,right,_bar.position.y+99.,21,ui.GOLD,ui.SEMI,235.)
		right -= ui.SEMI.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+35.
	ui._right(legend,right,_bar.position.y+99.,21,ui.PAPER,ui.SEMI,235.)
	ui.draw_circle(Vector2(current,y),10.,ui.MINT,true,-1.,true)
	ui.draw_circle(Vector2(current,y),4.,ui.DEEP,true,-1.,true)
	ui._right(_time(ui,s.tick),track.position.x-24.,y+9.,27,ui.PAPER,ui.SEMI,163.)
	ui._txt(_time(ui,s.last),track.end.x+24.,y+8.,22,ui.DIM,ui.SEMI,146.)


func draw(ui) -> void:
	_layout(ui.camera_rect())
	var s: Sequence = ui.sequence
	var pad: bool = ui.app.pilot.prefer_pad
	_header(ui,s,pad)
	ui.draw_rect(_bar,Color(ui.DEEP,.94))
	var play := "Pausar" if s.playing else "Reproduzir"
	if not s.playing and s.tick==s.last: play = "Reiniciar"
	_action(ui,_play,"pause",play+"   ·   "+("Cruz" if pad else "Espaço"),not s.playing)
	var speed: String = ui._num(Sequence.RATES[s.rate],2 if s.rate==2 else 1)+"×"
	_action(ui,_rate,"rate",speed+"   ·   "+("R1" if pad else "T"))
	_timeline(ui,s)
	var mode := "Vetores"
	var flow := "Fluxo"
	if ui.mode_s>0.:
		mode = Stage.FORCES[ui.stage.vector_mode]
		flow = ui.FLOW[(2 if ui.stage.trails.dense else 1) if ui.stage.trails.active else 0]
	var hint := "← →   1 s       ↑ ↓   1 passo      ·      "
	hint += ("Quadrado" if pad else "V")+"   "+mode+"      ·      "+("L3" if pad else "F")+"   "+flow
	hint += "      ·      "+("Triângulo" if pad else "C")+"   Câmera      ·      "+("R3" if pad else "R")+"   Centrar"
	ui._txt(hint,_bar.position.x+22.,_bar.position.y+99.,21,ui.DIM,ui.REG,_bar.size.x-520.)
