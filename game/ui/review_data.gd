# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Leitura do instante da caixa-preta e das velocidades salvas a cada
## quarto de segundo. Nenhuma dependência inversa no passo de voo.
const Recorder := preload("res://play/recorder.gd")
const Flight := preload("res://sim/flight.gd")
const O := preload("res://sim/occupant.gd")
const SeatReport := preload("res://ui/occupant_report.gd")
const TITLE := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const SEMI := preload("res://art/fonts/Barlow-SemiBold.ttf")
const DEEP := Color("08171f")
const PAPER := Color("f5f3eb")
const DIM := Color("b2c8cf")
const MINT := Color("8bd8c4")
const GOLD := Color("ffb656")
const HOT := Color("ff846c")
var active := false
var pilot := false
var _pulse := O.Pulse.new()
var focus := O.HEAD
var pilot_button := Rect2()
var pilot_plot := Rect2()
var pilot_region := Rect2()
var pilot_details := Rect2()
var first_tick := 0
var last_tick := 0
var button := Rect2()
var open_lab := Rect2()
var compare := Rect2()
var inspect_forces := Rect2()
var forces: Dictionary = {}
var speed_plot := Rect2()
var plot_start := 0.
var plot_span := 0.
var delta := preload("res://play/trajectory_delta.gd").new()
var curve := PackedVector3Array()


func reset() -> void:
	active = false
	pilot = false
	focus = O.HEAD
	pilot_button = Rect2()
	pilot_plot = Rect2()
	pilot_region = Rect2()
	pilot_details = Rect2()
	button = Rect2()
	open_lab = Rect2()
	compare = Rect2()
	inspect_forces = Rect2()
	forces = {}
	speed_plot = Rect2()
	delta.mark = -1
	curve.clear()


func toggle(rec: Recorder) -> void:
	pilot = false
	active = not active
	if active and curve.is_empty(): curve = rec.velocity_history()


func change_mark(rec: Recorder,f: Flight) -> void:
	if not active: return
	if delta.mark>=0: delta.mark = -1
	else: delta.pin(rec.tick,f.cg_velocity())


func _dec(x: float, digits := 1) -> String:
	return ("%.*f" % [digits,x]).replace(".",",")


func _row(m, name_: String, value: String, y: float, color := PAPER) -> void:
	m._txt(name_,27,y,22,DIM,SEMI)
	m._txt(value,259,y,23,color,SEMI,243,HORIZONTAL_ALIGNMENT_RIGHT)


func _plot(m,rec: Recorder,v: Vector3) -> void:
	var origin := Vector2(m.left+76.,m.top+222.)
	var size := Vector2(425.,144.)
	var now := (rec.tick-rec.start)*rec.DT
	var span := clampf((rec.end-rec.start)*rec.DT,1.,24.)
	var start := clampf(now-.68*span,0.,maxf(0.,(rec.end-rec.start)*rec.DT-span))
	var first := maxi(0,floori(start*4.))
	var last := mini(curve.size(),ceili((start+span)*4.)+1)
	plot_start = start+rec.start*rec.DT
	plot_span = span
	var horizontal := delta.horizontal_speed(v)
	var high := maxf(10.,maxf(horizontal,v.y))
	var low := minf(-10.,v.y)
	var ref_s := (delta.mark-rec.start)*rec.DT
	var showing := delta.mark>=0 and ref_s>=start and ref_s<=start+span
	var rh := delta.horizontal_speed(delta.reference)
	if showing:
		high = maxf(high,maxf(rh,delta.reference.y))
		low = minf(low,delta.reference.y)
	for i in range(first,last):
		high = maxf(high,maxf(curve[i].y,curve[i].z))
		low = minf(low,curve[i].z)
	high = ceilf(high*.1)*10.
	low = floorf(low*.1)*10.
	var rectangle := Rect2(origin,size)
	speed_plot = rectangle
	m.draw_rect(rectangle,Color(0.,.04,.06,.6))
	for value in [high,0.,low]:
		var y := origin.y+size.y*inverse_lerp(high,low,value)
		m.draw_line(Vector2(origin.x,y),Vector2(rectangle.end.x,y),Color(DIM,.4),1.3)
		m._txt(str(int(value)),10,y-m.top+6.,17,DIM,SEMI,55,HORIZONTAL_ALIGNMENT_RIGHT)
	var current := origin.x+size.x*(now-start)/span
	var ref_x := origin.x+size.x*clampf((ref_s-start)/span,0.,1.)
	if delta.mark>=0:
		var x := minf(ref_x,current)
		m.draw_rect(Rect2(x,origin.y,absf(ref_x-current),size.y),Color(MINT,.12))
		if showing: m.draw_line(Vector2(ref_x,origin.y),Vector2(ref_x,rectangle.end.y),MINT,2.)
	m.draw_line(Vector2(current,origin.y),Vector2(current,rectangle.end.y),Color(PAPER,.75),1.4)
	for axis in [1,2]:
		var color := MINT if axis==1 else GOLD
		var trace := PackedVector2Array()
		for i in range(first,last):
			var sample := curve[i]
			if sample.x<start or sample.x>start+span: continue
			trace.append(origin+size*Vector2((sample.x-start)/span,inverse_lerp(high,low,sample[axis])))
		if trace.size()>1: m.draw_polyline(trace,color,2.6,true)
		if showing:
			var ry := origin.y+size.y*inverse_lerp(high,low,rh if axis==1 else delta.reference.y)
			m.draw_circle(Vector2(ref_x,ry),7.,color,false,2.,true)
		var y := origin.y+size.y*inverse_lerp(high,low,horizontal if axis==1 else v.y)
		m.draw_circle(Vector2(current,y),5.,color,true,-1.,true)
	m._txt(_dec(start+rec.start*rec.DT)+" s",76,393,18,DIM,SEMI)
	m._txt("Histórico a 4 Hz" if delta.mark<0 else ("L2" if m.pilot.prefer_pad else "Shift")+" + ← →   Amostra",185,393,18,DIM,SEMI,207,HORIZONTAL_ALIGNMENT_CENTER)
	m._txt(_dec(start+span+rec.start*rec.DT)+" s",385,393,18,DIM,SEMI,117,HORIZONTAL_ALIGNMENT_RIGHT)


func draw(m,rec: Recorder,f: Flight,pad: bool) -> void:
	var origin := Vector2(m.left,m.top)
	inspect_forces = Rect2()
	button = Rect2(origin+Vector2(0.,38.),Vector2(303. if pad else 244.,57.))
	m.draw_rect(button,Color(DEEP,.91))
	m._badge(17.,66.,"Touchpad" if pad else "T")
	m._txt("Fechar dados" if active else "Dados do voo",135 if pad else 68,74,23,MINT,SEMI)
	var tab := button.size.x+8.
	pilot_button = Rect2(origin+Vector2(tab,38.),Vector2(530.-tab,57.))
	m.draw_rect(pilot_button,Color(DEEP,.91))
	m._badge(tab+14.,66.,"R2" if pad else "P")
	m._txt("Ocultar" if pilot else "Piloto",tab+76.,74.,23,GOLD,SEMI)
	if pilot:
		_pilot_data(m,rec,f.occupant,pad)
		return
	if not active: return
	m.draw_rect(Rect2(origin+Vector2(0.,102.),Vector2(530.,685.)),Color(DEEP,.93))
	m._rule(0,102,530,MINT,3.)
	m._txt("Velocidade sobre o solo",27,143,32,PAPER,TITLE)
	m._txt(SeatReport.stamp(rec.tick*rec.DT),324,143,24,PAPER,SEMI,178,HORIZONTAL_ALIGNMENT_RIGHT)
	var v := f.cg_velocity()
	var h := delta.horizontal_speed(v)
	m._txt("Horizontal   "+_dec(h,3 if h<1. else 1)+" m/s",27,189,23,MINT,SEMI)
	m._txt("Vertical   "+_dec(v.y,2 if delta.mark>=0 else 1)+" m/s",270,189,23,GOLD,SEMI,232,HORIZONTAL_ALIGNMENT_RIGHT)
	_plot(m,rec,v)
	if delta.mark>=0:
		delta.measure(rec.tick,v)
		m._txt("De  "+SeatReport.stamp(delta.first*Recorder.DT)+"   até  "+SeatReport.stamp(delta.last*Recorder.DT),27,436,22,DIM,SEMI,475)
		if forces.is_empty(): _comparison(m)
		else: _force_data(m)
		_comparison_buttons(m,origin,pad)
	else:
		_instruments(m,f,v,h)
		compare = Rect2(origin+Vector2(27.,638.),Vector2(475.,51.))
		m.draw_rect(compare,Color(MINT,.16))
		m._txt(("L2 + Cruz" if pad else "Enter")+"     Comparar a partir daqui",27,671,22,MINT,SEMI,475,HORIZONTAL_ALIGNMENT_CENTER)
	open_lab = Rect2(origin+Vector2(27.,702.),Vector2(475.,58.))
	m.draw_rect(open_lab,MINT)
	m._txt(("Create" if pad else "F2")+"     Testar este instante no túnel",27.,739.,23,DEEP,SEMI,475.,HORIZONTAL_ALIGNMENT_CENTER)


func _instruments(m,f: Flight,v: Vector3,h: float) -> void:
	var path := rad_to_deg(atan2(v.y,h))
	_row(m,"Inclinação da trajetória",_dec(path,3 if absf(path)>89. else 1)+"°" if h>0. or v.y!=0. else "—",436)
	_row(m,"Velocidade no ar",_dec(f.air_local.length())+" m/s",472)
	_row(m,"Ataque  /  carga",_dec(f.aoa_deg)+"°   /   "+_dec(f.load_g,2)+" g",508,GOLD if f.stall_warning else PAPER)
	var prop := "Hélice em molinete" if f.rpm>0. and f._aero.blade_torque<0. else "Tração  /  rotação"
	_row(m,prop,_dec(f._aero.thrust,0)+" N   /   "+_dec(f.rpm,0)+" rpm",544)
	_row(m,"Escape  /  vazamento",_dec(f.exhaust_k-273.15,0)+" °C   /   "+_dec(f.line_flow_lps*3600.)+" L/h",580)
	var condition := "Linha íntegra" if f.line_source==&"" else "Linha rompida"
	var active := Flight.EngineBay.active_fraction(f)>0.
	if f.detached.engine: condition = "Motor separado"
	elif active: condition = "Chamas no motor"
	elif f.fire>0.: condition = "Fumaça residual"
	_row(m,"Cofre do motor",condition,616,HOT if active else (GOLD if f.line_source!=&"" else MINT))


func _signed(value: float) -> String:
	if absf(value)<.005: return "0,00 m/s"
	return ("+" if value>0. else "")+_dec(value,2)+" m/s"


func _comparison(m) -> void:
	var a := _dec(rad_to_deg(delta.angle_a),3 if absf(delta.angle_a)>1.55 else 1)+"°" if delta.speed_a>0. else "—"
	var b := _dec(rad_to_deg(delta.angle_b),3 if absf(delta.angle_b)>1.55 else 1)+"°" if delta.speed_b>0. else "—"
	_row(m,"Velocidade total",_dec(delta.speed_a)+"   →   "+_dec(delta.speed_b)+" m/s",472)
	_row(m,"Inclinação",a+"   →   "+b,508)
	m._rule(27,521,475,Color(DIM,.25))
	_row(m,"Variação horizontal",_signed(delta.horizontal),553,MINT)
	_row(m,"Pela velocidade total",_signed(delta.by_speed),585)
	_row(m,"Pela inclinação",_signed(delta.by_slope),617)


func _force_data(m) -> void:
	if forces.phase=="running":
		var fraction := clampf(forces.progress,0.,1.)
		_row(m,"Calculando forças","%d %%" % roundi(100.*fraction),514,MINT)
		m._rule(27,538,475,Color(DIM,.25),5.)
		if fraction>0.: m._rule(27,538,475.*fraction,MINT,5.)
		return
	if forces.phase=="error":
		m._txt("Falha ao salvar o CSV" if forces.has("total") else "Falha na análise",27,493,23,HOT,SEMI)
		m.draw_multiline_string(SEMI,Vector2(m.left+27.,m.top+536.),forces.message,HORIZONTAL_ALIGNMENT_LEFT,475.,22,2,PAPER)
		return
	_row(m,"Δ horizontal total",_signed(forces.total),472,MINT)
	m._rule(27,487,475,Color(DIM,.25))
	_row(m,"Ar transversal",_signed(forces.normal),520)
	_row(m,"Ar paralelo",_signed(forces.axial),552)
	_row(m,"Hélice",_signed(forces.prop),584)
	_row(m,"Apoios e outros",_signed(forces.other),616)


func _comparison_buttons(m,origin: Vector2,pad: bool) -> void:
	var phase: String = forces.get("phase","")
	var action := "Forças"
	match phase:
		"running","ready": action = "Salvar CSV"
		"saving": action = "Salvando…"
		"saved": action = "Abrir pasta"
		"error": action = "Tentar de novo"
	var enabled := delta.first!=delta.last and phase not in ["running","saving"]
	compare = Rect2(origin+Vector2(27.,638.),Vector2(233.,51.))
	var second := Rect2(origin+Vector2(269.,638.),compare.size)
	if enabled: inspect_forces = second
	_compare_button(m,compare,"Encerrar" if forces.is_empty() else "Voltar","L2 + Cruz" if pad else "Enter",pad)
	_compare_button(m,second,action,"L2 + Quadrado" if pad else "X",pad,enabled)


func _compare_button(m,box: Rect2,label: String,key: String,pad: bool,enabled := true) -> void:
	var x: float = box.position.x-m.left
	m.draw_rect(box,Color(MINT,.16) if enabled else Color(DIM,.06))
	if not enabled:
		m._txt(label,x,671,22,DIM,SEMI,box.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	elif pad and not forces.is_empty():
		m._txt(label,x,661,22,MINT,SEMI,box.size.x,HORIZONTAL_ALIGNMENT_CENTER)
		m._txt(key,x,681,17,DIM,SEMI,box.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		m._txt(key+"   "+label,x,671,22,MINT,SEMI,box.size.x,HORIZONTAL_ALIGNMENT_CENTER)


func next_region(step: int) -> void:
	focus = wrapi(focus+step,0,O.COUNT)


func _pilot_data(m,rec: Recorder,o: O,pad: bool) -> void:
	var origin := Vector2(m.left,m.top)
	m.draw_rect(Rect2(origin+Vector2(0.,102.),Vector2(530.,685.)),Color(DEEP,.94))
	m._rule(0,102,530,GOLD,3.)
	m._txt(O.STATUS[o.state],27,148,34,SeatReport.color(o),TITLE)
	m._txt(SeatReport.stamp(rec.tick*rec.DT),305,146,25,PAPER,SEMI,198,HORIZONTAL_ALIGNMENT_RIGHT)
	var second := O.HEAD if focus==O.CHEST else O.CHEST
	pilot_region = Rect2(origin+Vector2(18.,159.),Vector2(270.,51.))
	m._txt(O.NAMES[focus]+"   "+_dec(o.acceleration(focus).length(),2)+" g",27,195,22,MINT,SEMI,260)
	m._txt(O.NAMES[second]+"   "+_dec(o.acceleration(second).length(),2)+" g",292,195,22,GOLD,SEMI,210,HORIZONTAL_ALIGNMENT_RIGHT)
	pilot_plot = Rect2(origin+Vector2(66.,220.),Vector2(435.,142.))
	# A janela de dois segundos preserva cada amostra, inclusive picos
	# de duração menor que a cadência dos quadros completos da aeronave.
	first_tick = clampi(rec.tick-rec.HZ,rec.start,maxi(rec.start,rec.end-2*rec.HZ))
	last_tick = mini(rec.end,first_tick+2*rec.HZ)
	var count := last_tick-first_tick
	var high := 2.
	var traces := [PackedVector2Array(),PackedVector2Array()]
	for i in count+1:
		for j in 2:
			var g := rec.trace.load_g(first_tick+i,focus if j==0 else second)
			high = maxf(high,g)
			traces[j].append(Vector2(pilot_plot.position.x+pilot_plot.size.x*i/maxi(1,count),g))
	high = ceilf(high)
	m.draw_rect(pilot_plot,Color(0.,.04,.06,.6))
	for portion in [0.,.5,1.]:
		var y: float = pilot_plot.end.y-pilot_plot.size.y*portion
		m.draw_line(Vector2(pilot_plot.position.x,y),Vector2(pilot_plot.end.x,y),Color(DIM,.26),1.)
		m._txt(_dec(high*portion,0 if fposmod(high*portion,1.)==0. else 1),5,y-m.top+6.,16,DIM,SEMI,54,HORIZONTAL_ALIGNMENT_RIGHT)
	for j in [1,0]:
		var trace: PackedVector2Array = traces[j]
		for i in trace.size(): trace[i].y = pilot_plot.end.y-pilot_plot.size.y*trace[i].y/high
		if count>0: m.draw_polyline(trace,GOLD if j else MINT,2. if not j else 3.,true)
	var x := pilot_plot.position.x+pilot_plot.size.x*(rec.tick-first_tick)/maxi(1,count)
	m.draw_line(Vector2(x,pilot_plot.position.y),Vector2(x,pilot_plot.end.y),PAPER,1.8)
	m._txt(_dec(first_tick*rec.DT,2)+" s",66,390,18,DIM,SEMI)
	m._txt("120 Hz",214,390,18,DIM,SEMI,171,HORIZONTAL_ALIGNMENT_CENTER)
	m._txt(_dec(last_tick*rec.DT,2)+" s",369,390,18,DIM,SEMI,132,HORIZONTAL_ALIGNMENT_RIGHT)
	_row(m,"Pico  ·  "+O.NAMES[focus],_dec(o.peaks[focus].x,2)+" g",424)
	# A região dominante do pulso não depende do sensor escolhido no gráfico.
	o.inspect_pulse(_pulse,rec.DT)
	if rec.tick > 0 and _pulse.region >= 0:
		var color := HOT if _pulse.score >= 1.0 else (GOLD if _pulse.score >= O.INJURY_LEVEL else PAPER)
		var score := "<0,0001" if _pulse.score < 0.0001 else _dec(_pulse.score,4)
		var window := _dec(_pulse.samples * rec.DT * 1000.0,2) + " ms"
		_row(m,"Pulso  ·  "+O.NAMES[_pulse.region],score+"   ·   "+window,456,color)
	else:
		_row(m,"Pulso de impacto","0",456)
	_row(m,"Pescoço  ·  força",_dec(o.neck_force_n.length())+" N",488)
	_row(m,"Ar  /  "+O.NAMES[focus].to_lower(),_dec(o.cabin_k-273.15)+" °C    /    "+_dec(o.sensors[focus].w-273.15)+" °C",520)
	_row(m,"Pressão  /  O₂",_dec(o.cabin_pa*.001)+"    /    "+_dec(o.oxygen_pa*.001,2)+" kPa",552)
	_row(m,"Fumaça",_dec(o.smoke_mg_m3)+" mg/m³",584)
	_row(m,"Desmaios  /  duração","%d   /   %s s" % [o.blackout_count,_dec(o.blackout_s,2)],616)
	m._rule(27,641,475,Color(DIM,.25))
	var text := "Sem ocorrências até este instante"
	if not o.history.is_empty(): text = SeatReport.entry(o.history[-1])
	m._txt(text,27,674,22,SeatReport.color(o),SEMI,475)
	var key := "L2" if pad else "Shift"
	m._txt(key+" + ← →  Amostra       "+key+" + ↑ ↓  Região",27,712,20,DIM,SEMI,475)
	pilot_details = Rect2(origin+Vector2(27.,726.),Vector2(475.,48.))
	m.draw_rect(pilot_details,Color(GOLD,.16))
	m._txt(("L2 + Cruz" if pad else "Enter")+"    Relatório do piloto",27,758,21,GOLD,SEMI,475,HORIZONTAL_ALIGNMENT_CENTER)
