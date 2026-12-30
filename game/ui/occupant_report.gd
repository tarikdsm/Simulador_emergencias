# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Relatório sob demanda. A tela de voo não ganha uma segunda telemetria.
const O := preload("res://sim/occupant.gd")
const Recorder := preload("res://play/recorder.gd")
const PAPER := Color("f5f3eb")
const DIM := Color("bed1d6")
const DEEP := Color("0a202b")
const LINE := Color("39515b")
const GOLD := Color("ffb656")
const MINT := Color("8bd8c4")
const HOT := Color("ff8c79")
const FONT := preload("res://art/fonts/Barlow-SemiBold.ttf")
const BIG := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const TABS := ["Sensores","Cabine","Ocorrências"]
# Aguardar no relatório uma janela de recuperação de choque do modelo.
const OBSERVATION_S := 15.
const JOINTS := [Vector2(0,43),Vector2(0,94),Vector2(0,151),Vector2(0,249),
	Vector2(67,421),Vector2(-67,421)]
var page := 0
var selected := 0
var region := 0
var _tabs: Array[Rect2] = []
var _hits: Array[Rect2] = []
var _spots: Array[Rect2] = []
var _first := 0
var _export := Rect2()
var _open := Rect2()
var _jump := Rect2()
var _back := Rect2()
var _message := ""
var button := Rect2()
var _review := false
var _return := Vector3i.ZERO


static func color(o: O) -> Color:
	if o.state==O.State.WELL: return MINT
	return HOT if o.state>=O.State.UNCONSCIOUS else GOLD


static func number(x: float, digits := 1) -> String:
	return ("%.*f" % [digits,x]).replace(".",",")


static func stamp(t: float) -> String:
	var ms := roundi(t*1000.)
	return "%02d:%02d,%03d" % [ms/60000,(ms/1000)%60,ms%1000]


static func entry(e: Vector4) -> String:
	var kind := int(e.y)
	var text: String = O.EVENTS[kind]
	if kind in [O.Event.LOST,O.Event.DEATH]: text += "  ·  "+O.CAUSES[int(e.z)]
	if e.w>=0.: text += "  ·  "+O.NAMES[int(e.w)]
	return text


func open(m) -> void:
	_review = m.screen=="review"
	if _review: _return = Vector3i(page,region,selected)
	page = 0
	var o: O = m.s.f.occupant
	region = 0
	for i in O.COUNT:
		if o.peaks[i].x>o.peaks[region].x+.01: region = i
	if _review: region = m.app.review.telemetry.focus
	selected = maxi(0,o.history.size()-1)
	_message = ""
	m.show_page("occupant")


func close(m) -> void:
	if not _review: return
	_review = false
	page = _return.x
	region = _return.y
	selected = _return.z
	_message = ""
	m.app.review.resume_inputs(m.app)


func nav(m,x: int,y: int) -> void:
	if x!=0:
		page = wrapi(page+x,0,TABS.size())
		_hits.clear()
		_spots.clear()
	if y!=0 and page==0: region = wrapi(region+y,0,O.COUNT)
	if y!=0 and page==2: selected = wrapi(selected+y,0,maxi(1,m.s.f.occupant.history.size()))
	_message = ""
	m.queue_redraw()


func _at(o: O) -> float:
	if page==0: return o.peaks[region].y
	if page==2 and not o.history.is_empty(): return o.history[selected].x
	return -1.


func inspect(m) -> void:
	var o: O = m.s.f.occupant
	var rec: Recorder = m.app.recorder
	var time := _at(o)
	if time<0.: return
	var tick := roundi(time*rec.HZ)
	if tick<rec.start or tick>rec.end or rec.end==rec.start:
		_message = "Instante fora do trecho gravado."
		return
	var body := region if page==0 else int(o.history[selected].w)
	if _review: m.back()
	else: m.app.review.open(m.app)
	m.app.review._jump(m.app,tick)
	m.app.review.telemetry.pilot = true
	m.app.review.telemetry.focus = maxi(0,body)
	rec.playing = false


func _write(m) -> void:
	var rec: Recorder = m.app.recorder
	if rec.trace.busy(): return
	if rec.trace.write_csv(rec.start,rec.end):
		_message = ""
	else: _message = rec.trace.status
	m.queue_redraw()


func _folder(m) -> void:
	var path := ProjectSettings.globalize_path("user://ensaios")
	if not m.app._automated and DirAccess.dir_exists_absolute(path): OS.shell_open(path)


func handle(m,event: InputEvent) -> bool:
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_LEFT_SHOULDER: nav(m,-1,0)
			JOY_BUTTON_RIGHT_SHOULDER: nav(m,1,0)
			JOY_BUTTON_X: _write(m)
			JOY_BUTTON_Y: _folder(m)
			_: return false
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_X: _write(m)
			KEY_O: _folder(m)
			_: return false
		return true
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:
		return false
	var p: Vector2 = event.position
	if _back.has_point(p): m.back()
	elif _jump.has_point(p): inspect(m)
	elif _export.has_point(p): _write(m)
	elif _open.has_point(p): _folder(m)
	else:
		for i in _tabs.size():
			if _tabs[i].has_point(p): nav(m,i-page,0)
		for i in _spots.size():
			if _spots[i].has_point(p): nav(m,0,i-region)
		for i in _hits.size():
			if not _hits[i].has_point(p): continue
			nav(m,0,i+_first-(region if page==0 else selected))
			if event.double_click: inspect(m)
			break
	return true


func _rect(m,x: float,y: float,w: float,h: float,c: Color) -> Rect2:
	var rect := Rect2(m.left+x,m.top+y,w,h)
	m.draw_rect(rect,c)
	return rect


func summary(m) -> void:
	var o: O = m.s.f.occupant
	button = _rect(m,1164,192,558,84,Color(DEEP,.92))
	m.draw_rect(button,Color(color(o),.5),false,1.5)
	m._txt("Piloto",1192,246,29,PAPER,FONT)
	m._txt(O.STATUS[o.state],1330,246,29,color(o),FONT,316,HORIZONTAL_ALIGNMENT_RIGHT)
	m._arrow(1684,235,1.,color(o),9.)


func verdict(s: Recorder.Sortie, rec: Recorder) -> String:
	var f := s.f
	var o := f.occupant
	var label: String = O.STATUS[o.state]
	if o.cause!=O.Cause.NONE: label += "  ·  "+O.CAUSES[o.cause]
	# A ruptura da estrutura pode acontecer em pleno voo. Até o fim da
	# observação, mostrar o estado e sua causa sem antecipar o desfecho.
	if not f.crashed or (_review and rec.tick!=rec.end): return label
	if o.state not in [O.State.WELL,O.State.INJURED] or not (f.on_ground or f.in_water): return label
	if s.stopped<OBSERVATION_S or rec._crash<0: return label
	var window := roundi(OBSERVATION_S*Recorder.HZ)
	if rec.end-rec._crash<window or rec.contacts.previous(rec.end,window-1)>=0: return label
	if f.fire>0. or o.immersion>0. or o.exposure_s>0.: return label
	if Recorder.OccupantTrace.evolving(rec.trace.block(rec.end-1,rec.end),1): return label
	return "Sobreviveu  ·  "+label


func draw(m) -> void:
	var o: O = m.s.f.occupant
	var pad: bool = m.pilot.prefer_pad
	var rec: Recorder = m.app.recorder
	var source := "CAIXA-PRETA" if _review else "RELATÓRIO DE VOO"
	m._heading("Piloto",source+"    /    "+stamp(m.s.elapsed)+"    /    MODELO DE JOGO")
	m._txt(verdict(m.s,rec),242,250,33,color(o),FONT,855)
	_tabs.clear()
	for i in TABS.size():
		var x := 1085.+i*211.
		_tabs.append(_rect(m,x,196,201,65,MINT if i==page else Color(DEEP,.92)))
		m._txt(TABS[i],x,238,25,DEEP if i==page else PAPER,FONT,201,HORIZONTAL_ALIGNMENT_CENTER)
	_hits.clear()
	_spots.clear()
	_first = 0
	match page:
		0: _body(m,o)
		1: _cabin(m,o)
		2: _history(m,o)
	var writing := rec.trace.busy()
	var status := _message
	if status=="" and rec.trace.status!="":
		status = rec.trace.status if writing or rec.trace.path=="" else "Salvo em ensaios  ·  "+rec.trace.path.get_file()
	if status=="" and page==0 and not o.history.is_empty():
		status = "Medições a 120 Hz. Em Ocorrências, reveja a causa e o instante de cada evento."
	if status=="": status = "Medições simuladas a 120 Hz. O resultado vale até este instante."
	m._txt(status,0,903,22,DIM,FONT,1070.)
	_export = _rect(m,1085,857,307,64,Color(MINT,.16))
	m._txt("Exportando…" if writing else ("Quadrado" if pad else "X")+"    Exportar CSV",1085,898,23,MINT,FONT,307,HORIZONTAL_ALIGNMENT_CENTER)
	_open = _rect(m,1409,857,299,64,Color(DEEP,.85))
	m._txt(("Triângulo" if pad else "O")+"    Abrir pasta",1409,898,23,PAPER,FONT,299,HORIZONTAL_ALIGNMENT_CENTER)
	_back = Rect2(m.left-15.,m.top+965.,190.,85.)
	m._badge(15,1012,"back" if pad else "Esc")
	m._txt("Voltar",48 if pad else 82,1020,22,PAPER,FONT)
	m._txt("L1   R1     Abas" if pad else "←   →     Abas",240,1020,22,PAPER,FONT)
	_jump = Rect2()
	if _at(o)>=0.:
		m._txt("↑   ↓     Selecionar",500,1020,22,PAPER,FONT)
		m._badge(810.,1012,"cross" if pad else "Enter")
		m._txt("Rever pico de g" if page==0 else "Rever ocorrência",848 if pad else 897,1020,22,GOLD,FONT)
		_jump = Rect2(m.left+778.,m.top+965.,390.,85.)
	m._txt("Sensores não alteram os comandos",1230,1020,21,DIM,FONT,482,HORIZONTAL_ALIGNMENT_RIGHT)


func _body(m,o: O) -> void:
	var origin := Vector2(m.left+247.,m.top+326.)
	_rect(m,0,307,495,513,Color(DEEP,.78))
	var line := Color("57737e")
	var dark := Color("294753")
	# Vista frontal do manequim. O lado esquerdo do piloto fica à direita.
	var outline := PackedVector2Array([Vector2(-39,101),Vector2(39,101),Vector2(80,122),
		Vector2(61,177),Vector2(50,233),Vector2(65,258),Vector2(41,281),
		Vector2(-41,281),Vector2(-65,258),Vector2(-50,233),Vector2(-61,177),Vector2(-80,122),Vector2(-39,101)])
	m.draw_set_transform(origin)
	for side in [-1.,1.]:
		var arm := PackedVector2Array([Vector2(72*side,132),Vector2(92*side,194),Vector2(96*side,250)])
		var leg := PackedVector2Array([Vector2(37*side,255),Vector2(52*side,331),Vector2(57*side,420),Vector2(78*side,420)])
		for path in [arm,leg]:
			var thick := 32. if path.size()==3 else 45.
			m.draw_polyline(path,line,thick+3.,true)
			m.draw_polyline(path,dark,thick,true)
			for at in path: m.draw_circle(at,thick*.5,dark,true,-1.,true)
	m.draw_line(Vector2(0,68),Vector2(0,121),line,38.)
	m.draw_colored_polygon(outline,dark)
	m.draw_polyline(outline,line,2.,true)
	m.draw_circle(Vector2(0,43),39.,dark,true,-1.,true)
	m.draw_circle(Vector2(0,43),39.,line,false,2.,true)
	var ink := Color("9ab5b9",.42)
	m.draw_line(Vector2(-60,109),Vector2(49,238),ink,10.,true)
	m.draw_line(Vector2(-60,242),Vector2(60,242),ink,10.,true)
	m.draw_set_transform(Vector2.ZERO)
	for i in O.COUNT:
		var p: Vector2 = origin+JOINTS[i]
		var c := HOT if o.burn_mask & (1<<i) else (GOLD if i==region else MINT)
		if i==region: m.draw_circle(p,18.,Color(c,.36),true,-1.,true)
		m.draw_circle(p,11.,DEEP,true,-1.,true)
		m.draw_circle(p,7.,c,true,-1.,true)
		_spots.append(Rect2(p-Vector2.ONE*22.,Vector2.ONE*44.))
	m._txt("VISTA FRONTAL",0,798,18,DIM,FONT,495,HORIZONTAL_ALIGNMENT_CENTER)
	m._txt("REGIÃO",552,345,20,MINT,FONT)
	for row in [[918,"AGORA"],[1091,"PICO"],[1325,"INSTANTE"],[1512,"SUPERFÍCIE"],[1701,"MÁXIMA"]]:
		m._txt(row[1],row[0]-171,345,19,DIM,FONT,171,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in O.COUNT:
		var y := 365.+i*56.
		var c := Color("1b4149",.96) if i==region else Color(DEEP,.32)
		_hits.append(_rect(m,535,y,1185,54,c))
		if i==region: _rect(m,535,y,4,54,MINT)
		m._txt(O.NAMES[i],552,y+36,25,MINT if i==region else PAPER,FONT)
		var peak := o.peaks[i]
		var fields := [number(o.acceleration(i).length(),2)+" g",number(peak.x,2)+" g",stamp(peak.y),
			number(o.sensors[i].w-273.15)+" °C",number(peak.z-273.15)+" °C"]
		for j in fields.size():
			var x: float = [918,1091,1325,1512,1701][j]
			var tint := HOT if j>=3 and o.burn_mask & (1<<i) else PAPER
			m._txt(fields[j],x-170,y+36,24,tint,FONT,170,HORIZONTAL_ALIGNMENT_RIGHT)
	var g := o.acceleration(region)
	m._txt(O.NAMES[region].to_upper()+"    /    ACELERAÇÃO NOS EIXOS DO AVIÃO",552,751,20,GOLD,FONT)
	for i in 3:
		var a := 0. if absf(g[i])<.005 else g[i]
		var text := ("%s     %+.2f g" % [["X   direita","Y   cima","Z   cauda"][i],a]).replace(".",",")
		m._txt(text,552+i*316,800,25,PAPER,FONT)
	if o.burn_mask & (1<<region): m._txt("Queimadura",1512,800,24,HOT,FONT)


func _cabin(m,o: O) -> void:
	m._txt("AMBIENTE NA CABINE",0,356,22,MINT,FONT)
	m._txt("PICOS E EXPOSIÇÃO",912,356,22,MINT,FONT)
	var right := [
		["Cabeça  ·  índice de impacto",number(o.head_index)],
		["Tórax  ·  média de 25 ms",number(o.chest_25,2)+" g"],
		["Pescoço  ·  força",number(o.neck_peak_n)+" N"],
		["Pescoço  ·  momento",number(o.neck_peak_nm)+" N·m"],
		["Carga vertical no tórax",number(o.min_axial,2)+" a "+number(o.max_axial,2)+" g"],
		["Desmaios","%d    /    %s s" % [o.blackout_count,number(o.blackout_s,2)]]]
	var left := [
		["Pressão",number(o.cabin_pa*.001,2)+" kPa"],
		["Pressão parcial de O₂",number(o.oxygen_pa*.001,2)+" kPa"],
		["Menor pressão de O₂",number(o.min_oxygen_pa*.001,2)+" kPa"],
		["Ar  ·  atual e máxima",number(o.cabin_k-273.15)+"  /  "+number(o.peak_k-273.15)+" °C"],
		["Fumaça  ·  atual e máxima",number(o.smoke_mg_m3)+"  /  "+number(o.peak_smoke)+" mg/m³"],
		["Radiação incidente",number(o.heat_w_m2*.001,2)+" kW/m²"]]
	for i in 6:
		for side in 2:
			var x := 912.*side
			var y := 420.+59.*i
			var pair: Array = right[i] if side else left[i]
			m._txt(pair[0],x,y,25,DIM,FONT)
			m._txt(pair[1],x+387,y,28,PAPER,FONT,407,HORIZONTAL_ALIGNMENT_RIGHT)
			m._rule(x,y+19,796,Color(LINE,.8))
	m._txt("Cabine sem pressurização. A temperatura dos sensores representa a superfície do corpo.",0,794,24,DIM,FONT)
	m._txt("A estimativa de lesão é uma regra do jogo e não serve para avaliar acidentes reais.",0,832,22,DIM,FONT)


func _history(m,o: O) -> void:
	m._txt("OCORRÊNCIAS DO PILOTO",0,350,22,MINT,FONT)
	m._txt("RESUMO",1172,350,22,MINT,FONT)
	var n := o.history.size()
	if n==0:
		m._txt("Sem ocorrências registradas.",0,436,32,PAPER,FONT)
	else:
		selected = clampi(selected,0,n-1)
		_first = clampi(selected-3,0,maxi(0,n-7))
		for i in range(_first,mini(_first+7,n)):
			var e := o.history[i]
			var y := 378.+63.*(i-_first)
			_hits.append(_rect(m,0,y,1084,60,Color(MINT,.14) if i==selected else Color(DEEP,.56)))
			if i==selected: _rect(m,0,y,4.,60.,MINT)
			m._txt(stamp(e.x),26,y+39,24,MINT,FONT)
			m._txt(entry(e),228,y+39,26,PAPER,FONT,820)
		m._txt("%d / %d" % [selected+1,n],804,350,22,DIM,FONT,256,HORIZONTAL_ALIGNMENT_RIGHT)
	var values := [["Primeiro desmaio",stamp(o.first_loss_s) if o.first_loss_s>=0. else "—"],
		["Tempo inconsciente",number(o.blackout_s,2)+" s"],["Queimaduras","Sim" if o.burn_mask else "Não"],
		["Trauma por impacto","Sim" if o.trauma>=O.INJURY_LEVEL else "Não"],["Morte",stamp(o.death_s) if o.death_s>=0. else "—"]]
	for i in values.size():
		var y := 421.+71.*i
		m._txt(values[i][0],1172,y,24,DIM,FONT)
		m._txt(values[i][1],1434,y,27,PAPER,FONT,262,HORIZONTAL_ALIGNMENT_RIGHT)
		m._rule(1172,y+20,533,Color(LINE,.8))
