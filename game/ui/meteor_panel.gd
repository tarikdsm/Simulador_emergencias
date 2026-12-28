# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## An isolated 350 ms numerical experiment, never a lookup of desired damage.
## It shares only the immutable height field with the actual flight.
const Sortie := preload("res://play/sortie.gd")
const Meteor := preload("res://sim/meteor.gd")
const NAMES := ["Massa da pedra","Ponta ou cabine","Frente ou trás","Restaurar referência","Aplicar e voltar"]
const KEYS := ["mass","span_cm","chord_cm"]
const DELTA := [.1,5,1]
const DT := 1./120.
var trial: Sortie
var values := {}
var in_case := false
var impacts := 0


func available(menu) -> bool:
	if menu.screen=="editor":
		for ev in menu.editor.draft.events:
			if ev[1]=="meteor": return true
	if menu.screen=="free":
		var index: int = menu.s.custom_failure
		return index>=0 and Sortie.FAULTS[index]==&"meteor"
	return false


func open(menu) -> void:
	if not available(menu): return
	in_case = menu.screen=="editor"
	var current: Dictionary = menu.editor.draft.get("meteor",{}) if in_case else menu.s.free_stone
	values = (Meteor.PRESET if current.is_empty() else current).duplicate()
	trial = Sortie.new(Sortie.Region.new(menu.s.env.heights))
	if in_case:
		trial.cases.active = menu.editor.draft.duplicate(true)
		trial.cases.active.events = []
	else:
		for key in [&"origin",&"sky",&"wind_offset",&"remaining_l",&"custom_speed",&"custom_height"]:
			trial.set(key,menu.s.get(key))
	menu.show_page("stone")
	_estimate()


func close() -> void:
	trial = null


func _estimate() -> void:
	if in_case: trial.cases.active.meteor = values
	else: trial.free_stone = values
	trial.begin(Sortie.CASE if in_case else 0)
	trial.trigger(&"meteor")
	var neutral := {"throttle":trial.f.throttle,"assisted":true}
	for i in 65:
		trial.step(DT,neutral)
		if trial.meteor.phase!=Meteor.FALLING: break
	impacts+=1


func change(i: int,d: int) -> void:
	if i<0 or i>=KEYS.size(): return
	var key: String = KEYS[i]
	var limit: Array = Meteor.BOUNDS[key]
	var n := clampf(float(values[key])+DELTA[i]*d,limit[0],limit[1])
	if key=="mass": n = roundf(n*10.)*.1
	if is_equal_approx(n,values[key]): return
	values[key] = n if key=="mass" else roundi(n)
	_estimate()


func confirm(menu) -> void:
	match menu.cursor:
		3:
			values = Meteor.PRESET.duplicate()
			_estimate()
		4:
			if in_case: menu.editor.draft.meteor = values.duplicate()
			else: menu.s.free_stone = values.duplicate()
			menu.back()
		_: change(menu.cursor,1)


static func _offset(n: float,l: String,r: String) -> String:
	if n==0: return "Centro"
	return "%d cm   /   %s" % [roundi(absf(n)),l if n<0. else r]


func draw(menu) -> void:
	menu._heading("Meteorito","AJUSTE DO INCIDENTE")
	var names := [("%.1f kg"%values.mass).replace(".",","),
		_offset(values.span_cm,"cabine","ponta"),_offset(values.chord_cm,"frente","trás"),"",""]
	menu._txt("PEDRA ROCHOSA",0,339,21,menu.GOLD,menu.SEMI)
	for i in NAMES.size():
		menu._button(i,NAMES[i],363.+i*73.,711.,73.,names[i],27)
	var m := trial.meteor
	var stone_size := ("%.1f cm"% (m.radius*200.)).replace(".",",")
	menu._txt("Diâmetro da pedra     "+stone_size,0.,786.,27,menu.PAPER,menu.SEMI)
	menu._txt("A massa define o tamanho e a velocidade de queda.",0.,831.,24,menu.DIM)
	menu._txt("ASA ESQUERDA    /    VISTA DE CIMA",822.,339.,21,menu.GOLD,menu.SEMI)
	_section(menu,m)
	menu._txt("Abertura estimada",822.,738.,23,menu.DIM)
	menu._txt("Energia relativa",1110.,738.,23,menu.DIM)
	menu._txt("Velocidade de queda",1380.,738.,23,menu.DIM)
	var result := "%d cm"%roundi(m.diameter*100.) if m.diameter>0. else "Sem furo"
	if m.collision_s<0.: result = "Sem contato"
	menu._txt(result,822.,793.,44,menu.MINT,menu.TALL)
	menu._txt(("%.1f kJ"%(m.energy_j*.001)).replace(".",","),1110.,793.,44,menu.PAPER,menu.TALL)
	menu._txt(("%.1f m/s"%m.strike_velocity.length()).replace(".",","),1380.,793.,44,menu.PAPER,menu.TALL)
	menu._txt("O ensaio usa as condições iniciais. Manobras e outras panes podem mudar o resultado em voo.",0.,903.,23,menu.DIM)


func _section(menu,m: Meteor) -> void:
	# Vertical and horizontal distances are drawn at the same scale.
	var at := Vector2(menu.left+1227.,menu.top+524.)
	var unit := 188.
	var field := Rect2(at-Vector2(403.,154.),Vector2(806.,322.))
	menu.draw_rect(field,Color(menu.INK,.72))
	for i in range(-10,11):
		var dx := Vector2(i*unit*.2,0.)
		menu.draw_line(at+dx+Vector2(0.,-151.),at+dx+Vector2(0.,163.),Color(menu.PAPER,.067),1.)
	for i in range(-3,4):
		var dy := Vector2(0.,i*unit*.2)
		menu.draw_line(at+dy+Vector2(-385.,0.),at+dy+Vector2(385.,0.),Color(menu.PAPER,.067),1.)
	# Quadrilateral between spar stations, plus the leading edge.
	var tip := at-Vector2(1.19*unit,0.)
	var root := at+Vector2(1.19*unit,0.)
	menu.draw_colored_polygon(PackedVector2Array([
		tip+Vector2(0.,-.585*unit),root+Vector2(0.,-.714*unit),
		root+Vector2(0.,.816*unit),tip+Vector2(0.,.641*unit)]),Color(menu.PAPER,.072))
	for k: float in [0.,.25,.70,1.]:
		var left_z := -.475+k*1.226-.11
		var right_z := -.604+k*1.53-.11
		var hard := k==.25 or k==.70
		menu.draw_line(tip+Vector2(0.,left_z*unit),root+Vector2(0.,right_z*unit),
				Color(menu.PAPER,.47 if hard else .85),2. if hard else 3.,true)
	var center := at + Vector2(-values.span_cm,values.chord_cm)*unit*.01
	if m.diameter>.0:
		menu.draw_circle(center,m.diameter*.5*unit,Color(menu.GOLD,.16),true,-1.,true)
		menu.draw_arc(center,m.diameter*.5*unit,.0,TAU,76,menu.GOLD,2.4,true)
	var radius := m.radius*unit
	menu.draw_circle(center,radius,menu.MINT,true,-1.,true)
	menu.draw_circle(center,3.,menu.INK)
	menu._txt("PONTA",837.,540.,18,menu.DIM,menu.SEMI)
	menu._txt("CABINE",1542.,540.,18,menu.DIM,menu.SEMI)
	menu._txt("Frente",1025.,452.,19,menu.DIM,menu.SEMI)
	menu._txt("20 cm",1487.,678.,17,menu.DIM,menu.SEMI)
	menu._rule(1555.,672.,unit*.2,menu.DIM,2.)
