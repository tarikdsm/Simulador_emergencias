# SPDX-License-Identifier: GPL-3.0-only
extends Control
## Desenho do laboratório no espaço de referência da interface (1920 × 1080).
const Lab := preload("res://sim/tunnel.gd")
const Stage := preload("res://aircraft/tunnel_stage.gd")
const LabPanel := preload("res://ui/tunnel_panel.gd")
const Scan := preload("res://sim/tunnel_scan.gd")
const LogBook := preload("res://play/tunnel_log.gd")
const REG := preload("res://art/fonts/Barlow-Regular.ttf")
const SEMI := preload("res://art/fonts/Barlow-SemiBold.ttf")
const TALL := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const INK := Color("0a1a21")
const BLUE := Color("112630")
const DEEP := Color("08171f")
const CHIP := Color("1d3843")
const PAPER := Color("f5f3eb")
const DIM := Color("b2c8cf")
const RULE := Color("34505b")
const GOLD := Color("ffb656")
const MINT := Color("8bd8c4")
const SCREEN := Rect2(404.,112.,1112.,848.)
const LEFT := 36.
const WIDTH := 332.
const TOP := 297.
const ROW := 76.
const RIGHT := 1548.
const STATION_PLOT := Rect2(RIGHT+64.,282.,272.,154.)
const FLOW := ["Linhas ocultas","Fluxo","Fluxo denso"]
const TOOLS := ["scale","labels","grid","rate"]
const SPEEDS := [1.,0.5,0.25,0.1]
const METRICS := ["lift_n","drag_n","side_n","thrust_n","vertical_n","mx_nm","my_nm","mz_nm","cl","cd","cm","flow_m3s"]
const METRIC_TEXT := ["Sustentação (N)","Arrasto (N)","Lateral (N)","Tração (N)","Saldo vertical (N)",
	"Arfagem (N·m)","Guinada (N·m)","Rolagem (N·m)","CL","CD","Cm","Vazão no furo (m³/s)"]
var app
var bench := Lab.new()
var series := LogBook.new()
var export_path := ""
var stage := Stage.new()
var vp := SubViewport.new()
var panel := LabPanel.new()
var _probe_chosen := false
var scenario := 1
var modified := false
var from_review := false
var sequence := preload("res://play/lab_sequence.gd").new()
var sequence_ui := preload("res://ui/tunnel_sequence.gd").new()
var sample_s := -1.
var paused := false
var reference := {}
var scan: Scan
var selected := 0
var scan_done := false
var hits: Array[Dictionary] = []
var pointer := Vector2.INF
var message := ""
var message_s := 0.
var speed_index := 0
var chart := 0
var wide := false
var details := false
var tool_focus := -1
var _shoulder := 0
var _shoulder_s := 0.
var station_focus := -1
var moving_s := 0.
var mode_s := 0.
var _glow := GradientTexture2D.new()


func _prepare_glow() -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("33515d"),Color("1e3844"),Color("10242e")])
	g.offsets = PackedFloat32Array([0.,.64,1.])
	_glow.gradient = g
	_glow.width = 384
	_glow.height = 384
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(.5,.47)
	_glow.fill_to = Vector2(1.11,.47)


func offset() -> Vector2:
	return ((size - Vector2(1920,1080))*.5).round()


func camera_rect() -> Rect2:
	return Rect2(-offset(),size) if wide else SCREEN


func _num(x: float, places := 1) -> String:
	if absf(x)<.5*pow(.1,places): x=0.
	return ("%.*f" % [places,x]).replace(".",",")


func _force(x: float, unit := "N") -> String:
	if absf(x)>=1000000.: return _num(x*1.e-6,2)+" M"+unit
	if absf(x)>=10000.: return _num(x*.001,2)+" k"+unit
	return _num(x,1 if absf(x)<100. else 0)+" "+unit


func _txt(s: String,x: float,y: float,px: int,color := PAPER,font: Font = REG,w := -1.,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font,Vector2(x,y),s,align,w,px,color)


func _right(s: String,x: float,y: float,px: int,color := PAPER,font: Font = SEMI,w := 180.) -> void:
	_txt(s,x-w,y,px,color,font,w,HORIZONTAL_ALIGNMENT_RIGHT)


func _line(x: float,y: float,width: float,color := RULE,thickness := 1.) -> void:
	draw_rect(Rect2(x,y,width,thickness),color)


func _hit(key: String,rect: Rect2,idx := 0) -> bool:
	hits.append({"key":key,"rect":rect,"index":idx})
	return rect.has_point(pointer)


func _button(key: String,label: String,x: float,y: float,width: float,height: float,
		active := false,idx := 0,px := 21,accent := GOLD) -> void:
	var rect := Rect2(x,y,width,height)
	var hover := _hit(key,rect,idx)
	draw_rect(rect,accent if active else (RULE if hover else CHIP))
	if tool_focus>=0 and key==TOOLS[tool_focus]: draw_rect(rect.grow(3.),GOLD,false,3.)
	_txt(label,x,y+.5*height+.34*px,px,INK if active else PAPER,SEMI,width,HORIZONTAL_ALIGNMENT_CENTER)


func _top() -> void:
	var center := Vector2(55,55)
	draw_arc(center,22.,.64,TAU-.64,48,PAPER,2.,true)
	draw_colored_polygon(PackedVector2Array([Vector2(45,67),Vector2(55,40),Vector2(65,67),Vector2(55,60)]),GOLD)
	_line(55,54,28,GOLD,2.)
	_txt("SERRA DO VENTO",102,40,17,GOLD,SEMI)
	_txt("Teste de vento",101,82,43,PAPER,TALL)
	_txt("ENSAIOS   ·   "+("Create" if app.pilot.prefer_pad else "1 a 6"),427,34,17,DIM,SEMI)
	var x := 427.
	for i in Lab.PRESETS.size():
		var w: float = [171.,158.,133.,129.,205.,222.][i]
		_button("preset",Lab.PRESETS[i],x,48,w,46,scenario==i,i,22)
		x += w+8.
	if from_review and sample_s>=0.:
		var tag := "Ajustado" if modified else "Estático"
		_txt("Caixa-preta   "+_num(sample_s,2)+" s   ·   "+tag,621,34,18,GOLD,SEMI,335.)
		var key := "L1 + Create" if app.pilot.prefer_pad else "F3"
		_button("sequence","Rever sequência   ·   "+key,968,5,288,36,false,0,19)
	elif sample_s>=0.:
		_txt("Caixa-preta   "+_num(sample_s,2)+" s    ·    Ensaio estático"+("    ·    Ajustado" if modified else ""),650,34,18,GOLD,SEMI)
	elif modified: _txt("Ajuste manual",640,34,18,GOLD,SEMI)
	var start := "Série   ·   L1 + Quadrado" if app.pilot.prefer_pad else "Gravar série   ·   L"
	var label := "Encerrar   "+_num(series.tick/120.)+" s" if series.active else start
	_button("series",label,1270,5,215,36,series.active,0,19,Stage.DRAG)
	if not export_path.is_empty(): _button("folder","Abrir pasta dos ensaios",1548,3,336,28,false,0,18)
	_button("pause","Retomar" if paused else "Pausar",1548,36,155,52,paused)
	_button("back","Voltar",1714,36,170,52)
	_line(0,111,1920)


func _row_step() -> float:
	return 67. if panel.items.size()>7 else ROW


func _controls() -> void:
	for i in 6:
		_button("tab",LabPanel.GROUPS[i],26.+119.*(i%3),137.+50.*floorf(i/3.),114.,45.,panel.group==i,i,20,MINT)
	var heading: String = "Linha de combustível" if panel.group==3 and panel.thermal else LabPanel.TITLES[panel.group]
	if panel.group==3 and panel.tuning: heading = "Dados da instalação"
	if panel.group==3 and panel.positioning: heading = "Posição dos motores"
	if panel.group==5 and panel.dimensions: heading = "Centragem e medidas"
	if panel.mount: heading = "Escala e orientação"
	_txt(heading,LEFT,277,32,PAPER,TALL)
	_right("%02d / %02d" % [panel.cursor+1,panel.items.size()],LEFT+WIDTH,275,18,DIM)
	for i in panel.items.size():
		var item := panel.items[i]
		var y := TOP + _row_step()*i
		var rect := Rect2(LEFT-12.,y,WIDTH+24.,_row_step()-6.)
		var hover := _hit("item",rect,i)
		var focus := panel.cursor==i and tool_focus<0 and station_focus<0
		if focus or hover:
			draw_rect(rect,CHIP if focus else BLUE)
			if focus: draw_rect(Rect2(rect.position,Vector2(4.,rect.size.y)),GOLD)
		if item.type==&"action":
			var button := Rect2(LEFT,y+8.,WIDTH,53.)
			draw_rect(button,GOLD if focus else RULE,false,1.8)
			_txt(item.label,LEFT,y+42.,21,GOLD if focus else PAPER,SEMI,WIDTH,HORIZONTAL_ALIGNMENT_CENTER)
		elif item.type==&"choice":
			_txt(item.label,LEFT,y+42.,21,DIM)
			var display: String = item.value
			if item.id==&"station" and bench.jets.size()==2 and _motor_station():
				display += " · E" if display.ends_with("1") else " · D"
			_right(display,LEFT+WIDTH-18.,y+42.,21,GOLD if focus else PAPER,SEMI,183.)
			var p := Vector2(LEFT+WIDTH-6.,y+35.)
			draw_polyline(PackedVector2Array([p+Vector2(-5,-6),p,p+Vector2(-5,6)]),MINT,2.6,true)
		else:
			_txt(item.label,LEFT,y+29.,21,PAPER,REG,210.)
			var unit: String = item.unit
			var value := _num(item.value,item.digits)+("" if unit in ["°","%"] else " ")+unit
			_right(value,LEFT+WIDTH,y+29.,22,GOLD if focus else MINT)
			var delta: float = inverse_lerp(item.low,item.high,item.value)
			var start: float = clampf(inverse_lerp(item.low,item.high,0.),0.,1.)
			var end := clampf(delta,0.,1.)
			var color := GOLD if focus else MINT
			_line(LEFT,y+49.,WIDTH,RULE,4.)
			_line(LEFT+WIDTH*minf(end,start),y+49.,WIDTH*absf(end-start),color,4.)
			draw_circle(Vector2(LEFT+WIDTH*end,y+51.),7. if focus else 5.5,color,true,-1.,true)
	_line(LEFT,841,WIDTH)
	draw_multiline_string(REG,Vector2(LEFT,875),_panel_hint(),HORIZONTAL_ALIGNMENT_LEFT,WIDTH,20,3,DIM)


func _motor_station() -> bool:
	var name_ := panel.probe.name_
	return name_.begins_with("Jato") or name_.begins_with("Admissão")


func _windmill() -> bool:
	return bench.drive==Lab.PISTON and bench.f.rpm>0. and bench.f._aero.blade_torque<0.


func _auto_propeller() -> bool:
	return bench.drive==Lab.PISTON and not _probe_chosen and panel.probe.name_!="Livre"


func _panel_hint() -> String:
	var pad: bool = app.pilot.prefer_pad
	if panel.group==0 and panel.cursor==panel.items.size()-1:
		return "Guarde até três condições da bancada. Ao restaurar, o ensaio começa pausado."
	if panel.group==3 and panel.tuning and _windmill():
		var torque := _force(bench.f._aero.blade_torque,"N·m")
		return "O ar gira a hélice. O torque resistente das pás é "+torque+". A potência é medida no eixo."
	if panel.group==4 and panel.cursor==0 and panel.probe.name_=="Abertura" and bench.bore_diameter>0.:
		var route := "R1 + Quadrado" if pad else "M"
		var note := "A seta rosa combina perda de sustentação e arrasto extra."
		if stage.vector_mode!=0: note = "Escolha Vetores · Por peça para ver a força na abertura."
		return note+"\n"+route+" abre o mapa da sonda."
	if panel.group==3 and panel.cursor==0 and not panel.tuning and not panel.positioning and not panel.thermal:
		if not bench.jets.is_empty():
			var route := "Toque R1 três vezes" if pad else "Use F2"
			return route+" para abrir a Sonda 3D. Em Posição, compare a admissão e o jato."
		if bench.drive==Lab.PISTON:
			if _auto_propeller() or panel.probe.name_=="Hélice":
				if pad: return "R1 + Quadrado abre o mapa da hélice. Círculo volta à Sonda 3D."
				return "F2 abre a Sonda 3D na hélice.\nM mostra o giro do ar no mapa."
			var route := "R1 + Quadrado" if pad else "M"
			return route+" abre o mapa da posição escolhida. Para ver o giro, selecione Hélice na sonda."
	if panel.group==6:
		if panel.cursor==0 and panel.probe.name_=="Hélice":
			return "A 70% do raio. No Mapa 2D, use Frontal XY e Vertical para ver o giro do ar."
		if panel.cursor==0 and _motor_station():
			var side := ""
			if bench.jets.size()==2: side = " esquerdo" if panel.probe.name_.ends_with("1") else " direito"
			var station := "Saída" if panel.probe.name_.begins_with("Jato") else "Entrada"
			return station+" do motor"+side+". No Mapa 2D, escolha Volume 3D e depois Ver em 3D."
		if details: return "Escolha Resumir para ver a curva de velocidade ao lado do modelo."
		if pad: return "Ajuste X, Y e Z para mover a mira. A curva omite os trechos ocultos."
	return panel.hint


func _reading(label: String,value: String,y: float,mark := Color.TRANSPARENT,emphasis := false) -> void:
	if mark.a>0.: draw_rect(Rect2(RIGHT,y-16.,5,19),mark)
	_txt(label,RIGHT+15. if mark.a>0. else RIGHT,y,22,PAPER if emphasis else DIM,SEMI if emphasis else REG)
	_right(value,1884,y,24,MINT if emphasis else PAPER)


func _mount_name() -> String:
	var text := panel.mount.name_short()
	if SEMI.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x<=336.: return text
	# Um nome com muitas letras largas ainda pode exceder o painel após
	# o limite de caracteres. Preservar a extensão e o fim do nome.
	var suffix := "…"+text.right(7)
	var prefix := text.left(text.length()-8)
	while not prefix.is_empty() and SEMI.get_string_size(prefix+suffix,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x>336.:
		prefix = prefix.left(-1)
	return prefix+suffix


func _details() -> Array:
	var b := bench
	if panel.group==6:
		var probe := panel.probe
		var hit := probe.visible.size()>0 and probe.visible[probe.HALF]==1
		return ["Velocidade local",["X",_num(probe.velocity.x,2)+" m/s" if hit else "—"],
			["Y",_num(probe.velocity.y,2)+" m/s" if hit else "—"],["Z",_num(probe.velocity.z,2)+" m/s" if hit else "—"],
			["q local",_num(probe.pressure,1)+" Pa" if hit else "—"]]
	if panel.group==3:
		if panel.positioning:
			var engine := b.jets[panel.jet_id]
			var arm := engine.arm-b.cg
			var moment := arm.cross(engine.reaction)
			return ["Ação deste motor",["Força axial",_force(engine.thrust_n)],["Rolagem",_force(-moment.z,"N·m")],
				["Arfagem",_force(moment.x,"N·m")],["Guinada",_force(-moment.y,"N·m")]]
		if panel.tuning:
			if b.drive==Lab.PISTON:
				var tip := b.tip_mach()
				return ["Hélice em molinete" if _windmill() else "Desempenho do eixo",["Rotação",_num(b.f.rpm,0)+" rpm"],
					["Torque do eixo",_num(b.f._aero.shaft_torque)+" N·m"],["Potência no eixo",_num(b.power_w*.001)+" kW"],
					["Mach na ponta",_num(tip,3)]]
			var j := b.jets[panel.jet_id]
			return ["Balanço axial do jato",["Empuxo bruto",_force(j.gross_n)],["Admissão",_force(-j.ram_n)],
				["Pressão",_force(j.pressure_n)],["Força axial",_force(j.thrust_n)]]
		if panel.thermal:
			return ["Cofre do motor",["Escape",_num(b.f.exhaust_k-273.15)+" °C"],["Vazamento",_num(3600.*b.f.line_flow_lps)+" L/h"],
				["Película",_num(b.f.film_kg*1000.,2)+" g"],["Avaria",_num(b.f.damage.engine*100.)+"%"]]
		if b.drive==Lab.PISTON:
			return ["Hélice em molinete" if _windmill() else "Hélice e eixo",["Rotação",_num(b.f.rpm,0)+" rpm"],["Potência no eixo",_num(b.power_w*.001)+" kW"],
				["Consumo",_num(b.f.fuel_flow_lph)+" L/h"],["Escape",_num(b.f.exhaust_k-273.15,0)+" °C"]]
		if b.drive == Lab.TWIN_JET:
			return ["Medição por motor",["Esquerdo",_force(b.jets[0].thrust_n)],["Direito",_force(b.jets[1].thrust_n)],
				["Eixo E / D","%d / %d %%" % [roundi(b.jets[0].spool*100.),roundi(b.jets[1].spool*100.)]],
				["Consumo",_num((b.jets[0].fuel_kg_s+b.jets[1].fuel_kg_s)*3600.,0)+" kg/h"]]
		if b.drive == Lab.SINGLE_JET:
			var jet := b.jets[0]
			return ["Turbojato",["Entrada de ar",_num(jet.air_kg_s,2)+" kg/s"],["Bocal",_num(jet.exit_ms)+" m/s"],
				["Saída",_num(jet.exhaust_k-273.15,0)+" °C" if jet.air_kg_s>0. else "Sem vazão"],["Consumo",_num(jet.fuel_kg_s*3600.)+" kg/h"]]
	if (panel.group==4 or (b.bore_diameter>0. and panel.group==0)) and not b.generic:
		return ["Abertura na asa",["Pressão entre faces",_num(b.f.hole_delta_pa,0)+" Pa"],
			["Vazão",_num(signf(b.f.hole_delta_pa)*b.f.hole_flow_m3s,2)+" m³/s"],
			["Perda de sust.",_force(b.f.hole_lift_n)],["Arrasto extra",_force(b.f.hole_drag_n)]]
	if panel.mount:
		return ["Abrir arquivo",["",_mount_name()],["Fator",_num(LabPanel.Mount.METRES[panel.mount.unit],4)+" m"],
			["Cima → +Y",LabPanel.Mount.AXES[panel.mount.up]],["Frente → −Z",LabPanel.Mount.AXES[panel.mount.front]]]
	if panel.group==5 or (b.generic and panel.group not in [1,2]):
		var tiny := b.diameter<1.
		return ["Geometria e massa",["Massa",_num(b.mass,2 if b.mass<1. else 1)+" kg"],["Área de ref.",_num(b.ref_area,6 if tiny else 2)+" m²"],
			["Extensão",_num(b.diameter,4 if tiny else 2)+" m"],["CG em Z",_num(b.cg.z,4 if tiny else 3)+" m"]]
	if panel.group==1:
		return ["Ar seco",["Pressão",_num(b.pressure*.01)+" hPa"],["Temperatura",_num(b.temperature-273.15)+" °C"],
			["Densidade",_num(b.rho,3)+" kg/m³"],["Som",_num(Lab.Air.sound_speed(b.temperature))+" m/s"]]
	if b.dynamic_pa<.01: return ["Sem vento externo",["Sustentação  CL","—"],["Arrasto  CD","—"],["Arfagem  Cm","—"],["Eficiência  L/D","—"]]
	return ["Coeficientes",["Sustentação  CL",_num(b.cl,3)],["Arrasto  CD",_num(b.cd,4)],
		["Arfagem  Cm",_num(b.cm,4)],["Eficiência  L/D",_num(b.lift/b.drag,2) if b.drag>.001 else "—"]]


func _balance() -> void:
	if details: _full_balance()
	else: _summary()
	var label := "Resumir" if details else "Mais detalhes"
	label += "     ·     "+("L1 + Triângulo" if app.pilot.prefer_pad else "I")
	_button("details",label,RIGHT,806,336,50,details,0,21,MINT)
	_button("reference","Marcar base" if reference.is_empty() else "Trocar base",RIGHT,877,155,56,false,0,20)
	_button("scan","Análise e CSV",1713,877,171,56,true,0,21,MINT)


func _group(rows: Array, top: float) -> void:
	_txt(rows[0],RIGHT,top,33,PAPER,TALL)
	_line(RIGHT,top+21.,336.)
	for i in range(1,rows.size()):
		var row: Array = rows[i]
		var y := top+23.+53.*i
		if row[0]=="": _txt(row[1],RIGHT,y,22,PAPER,SEMI,336.)
		else: _reading(row[0],row[1],y,row[2] if row.size()>2 else Color.TRANSPARENT,row.size()>3)


func _summary() -> void:
	# Cada aba exibe primeiro a consequência direta do ajuste. Mais
	# detalhes mantém a balança inteira para comparar grandezas entre abas.
	if _station_panel():
		_station_plot()
		return
	var b := bench
	var lift := ["Sustentação",_force(b.lift),Stage.LIFT]
	var drag := ["Arrasto",_force(b.drag),Stage.DRAG]
	var net := ["Saldo vertical",_force(b.balance),Stage.TOTAL,true]
	var roll := ["Rolagem",_force(-b.moment.z,"N·m")]
	var pitch := ["Arfagem",_force(b.moment.x,"N·m")]
	var yaw := ["Guinada",_force(-b.moment.y,"N·m")]
	var moments := ["Momentos no CG",roll,pitch,yaw]
	var forces := ["Balança de forças",lift,drag,net]
	var q := ["Pressão dinâmica",_num(b.dynamic_pa,0)+" Pa"]
	match panel.group:
		0:
			_group(["Balança de forças",lift,drag,["Lateral",_force(b.side),Stage.SIDE],net],172.)
			_group(["Escoamento",["Ataque",_num(b.f.aoa_deg)+"°"],["Derrapagem",_num(b.f.slip_deg)+"°"],q],508.)
		1:
			_group(["Escoamento",q,["Velocidade do som",_num(Lab.Air.sound_speed(b.temperature))+" m/s"],
				["Mach",_num(b.mach,3)],["Reynolds",_reynolds()]],172.)
			_group(forces,508.)
		2:
			_group(moments,172.)
			_group(forces,508.)
		3:
			_group(_details(),172.)
			_group(["Ação no modelo",["Tração em −Z" if stage.oblique() else "Tração",_force(b.thrust),Stage.THRUST],yaw,net],508.)
		4:
			var effect := _details()
			if effect[0]=="Abertura na asa": effect[2].append(Stage.HOLE)
			_group(effect,172.)
			_group(["Ação no modelo",lift,drag,roll],508.)
		5:
			_group(_details(),172.)
			_group(["Ação no modelo",["Peso",_force(b.weight.y),Stage.WEIGHT],roll,pitch],508.)
		6:
			_group(_details(),172.)
			_probe_plot()


func _station_panel() -> bool:
	return stage.vector_mode==4 and not wide and not details and panel.group not in [3,6] \
		and not panel.mount and not panel.dimensions and not stage.wing_loads.is_empty()


func _station_at(p: Vector2) -> int:
	if not _station_panel() or not STATION_PLOT.has_point(p): return -1
	var half := stage.wing_loads.size()/2
	return clampi(int((p.x-STATION_PLOT.position.x)/STATION_PLOT.size.x*half),0,half-1)


func _station_force(value: float) -> String:
	var magnitude := absf(value)
	if magnitude==0.: return "0 N"
	if magnitude<.001: return _num(value*1.e6)+" µN"
	if magnitude<1.: return _num(value*1000.)+" mN"
	if magnitude<10000.: return _num(value,2 if magnitude<100. else 1)+" N"
	return _force(value)


func _station_plot() -> void:
	# Uma coluna é a força de uma estação inteira. A largura das
	# colunas indica o índice, inclusive na malha não uniforme da asa.
	var loads := stage.wing_loads
	var half := loads.size()/2
	var index := stage.wing_station
	var left := 0.
	var right := 0.
	var high := 0.
	var low := 0.
	for j in half:
		left += loads[j]
		right += loads[j+half]
		high = maxf(high,maxf(loads[j],loads[j+half]))
		low = minf(low,minf(loads[j],loads[j+half]))
	_txt("Sustentação por estação",RIGHT,172,33,PAPER,TALL)
	_line(RIGHT,193,336)
	for side in 2:
		var x := RIGHT+side*174.
		draw_rect(Rect2(x,209,7,18),Stage.SIDE if side else Stage.LIFT)
		_txt("Asa direita" if side else "Asa esquerda",x+15.,225,20,DIM,SEMI)
		_txt(_station_force(right if side else left),x,256,25,PAPER,SEMI,162.)
	var rect := STATION_PLOT
	var scale := maxf(absf(low),absf(high))
	var axis := 1.e6 if scale>=1.e6 else (1000. if scale>=10000. else 1.)
	var unit := "MN" if axis==1.e6 else ("kN" if axis==1000. else "N")
	if scale==0.: high = 1.
	elif scale<1.:
		axis = 1.e-6 if scale<.001 else .001
		unit = "µN" if scale<.001 else "mN"
	var gain := rect.size.y/(high-low)
	var zero := rect.position.y+high*gain
	var cell := rect.size.x/half
	var width := minf(15.,(cell-4.)*.5)
	draw_rect(rect,DEEP)
	draw_rect(Rect2(rect.position.x+index*cell,rect.position.y,cell,rect.size.y),RULE)
	if station_focus>=0: draw_rect(rect.grow(3.),GOLD,false,3.)
	var ticks := PackedFloat64Array([0.])
	if high>0.: ticks.append(high)
	if low<0.: ticks.append(low)
	for tick in ticks:
		var y := zero-tick*gain
		if tick!=0. and absf(y-zero)<22.: continue
		_line(rect.position.x,y,rect.size.x,DIM if tick==0. else RULE)
		var value := tick/axis
		_right(_num(value,1 if 0.<absf(value) and absf(value)<100. else 0),rect.position.x-8.,y+6.,17,DIM,SEMI,56.)
	for j in half:
		var x := rect.position.x+(j+.5)*cell
		for side in 2:
			var h := loads[j+half*side]*gain
			var bar := Rect2(x+1. if side else x-width-1.,minf(zero,zero-h),width,absf(h))
			draw_rect(bar,Stage.SIDE if side else Stage.LIFT)
		if stage.near_hole(j): _line(x-width-1.,rect.end.y+4.,width,Stage.HOLE,3.)
	_txt(unit,RIGHT,468,18,DIM,SEMI)
	_txt("0  ·  Raiz",rect.position.x,468,18,DIM,SEMI)
	_right("Ponta  ·  %d" % (half-1),rect.end.x,468,18,DIM)
	var title := "Estação %d" % index
	var reason := "Maior diferença" if stage.wing_asymmetric else "Maior carga"
	if scale==0.: reason = "Sem carga"
	if stage.wing_hover>=0: reason = "Selecionada"
	if stage.near_hole(index): reason = "Próxima ao furo"
	_right(reason,1884.,507.,19,GOLD if station_focus>=0 else DIM)
	var color := Stage.HOLE if stage.near_hole(index) else Stage.LIFT
	var delta := loads[index]-loads[index+half]
	if absf(delta)<scale*.00001: delta = 0.
	_group([title,["Esquerda  E%d" % index,_station_force(loads[index]),color],
		["Direita  D%d" % index,_station_force(loads[index+half]),Stage.SIDE],
		["Diferença  E − D",_station_force(delta)],
		["Rolagem no CG",_force(-bench.moment.z,"N·m")]],508.)


func _reynolds() -> String:
	var re := bench.reynolds
	if re<1.e5: return _num(re,0)
	if re<1.e6: return _num(re*.001,1)+" mil"
	if re>=1.e9: return _num(re*1.e-9,2)+" bilhões"
	return _num(re*1.e-6,2)+" milhões"


func _full_balance() -> void:
	var b := bench
	_txt("Balança de forças",RIGHT,160,33,PAPER,TALL)
	_line(RIGHT,177,336)
	_reading("Sustentação",_force(b.lift),210,Stage.LIFT)
	_reading("Arrasto",_force(b.drag),247,Stage.DRAG)
	_reading("Lateral",_force(b.side),284,Stage.SIDE)
	_reading("Tração em −Z" if stage.oblique() else "Tração",_force(b.thrust),321,Stage.THRUST)
	_reading("Peso",_force(b.weight.y),358,Stage.WEIGHT)
	_reading("Saldo vertical",_force(b.balance),395,Stage.TOTAL,true)
	_line(RIGHT,414,336)
	_txt("Momentos no CG",RIGHT,454,30,PAPER,TALL)
	_reading("Rolagem",_force(-b.moment.z,"N·m"),495)
	_reading("Arfagem",_force(b.moment.x,"N·m"),530)
	_reading("Guinada",_force(-b.moment.y,"N·m"),565)
	_line(RIGHT,584,336)
	var data := _details()
	_txt(data[0],RIGHT,624,30,PAPER,TALL)
	for i in range(1,data.size()):
		if data[i][0]=="":
			_txt(data[i][1],RIGHT,629.+36.*i,22,PAPER,SEMI,336.)
		else: _reading(data[i][0],data[i][1],629.+36.*i,Stage.HOLE if i==2 and data[0]=="Abertura na asa" else Color.TRANSPARENT)


func _compass() -> void:
	var c := Vector2(1438.,199.)
	draw_rect(Rect2(c.x-62.,c.y-79.,124.,159.),Color(DEEP,.82))
	draw_circle(c,51.,Color(INK,.72),true,-1.,true)
	draw_arc(c,51.,0.,TAU,72,Color(DIM,.48),1.6,true)
	var front := Vector2.UP.rotated(bench.azimuth)
	var cross := front.orthogonal()
	_txt("Nariz",c.x-40.,c.y-60.,17,PAPER,SEMI,80.,HORIZONTAL_ALIGNMENT_CENTER)
	for i in 4:
		var axis := Vector2.UP.rotated(PI*.5*i)
		draw_line(c+axis*45.,c+axis*51.,PAPER,2.,true)
	var label := "Vento"
	if bench.wind.length()<.01:
		label = "Ar parado"
		draw_circle(c,4.,DIM,true,-1.,true)
	elif absf(bench.wind_dir.y)>.999:
		label = "Sobe" if bench.wind.y>0. else "Desce"
		draw_arc(c,19.,0.,TAU,48,GOLD,2.5,true)
		if bench.wind.y>0.: draw_circle(c,5.,GOLD,true,-1.,true)
		else:
			draw_line(c-Vector2(12,12),c+Vector2(12,12),GOLD,2.5,true)
			draw_line(c-Vector2(12,-12),c+Vector2(12,-12),GOLD,2.5,true)
	else:
		var a := c+front*37.
		var tip := c-front*36.
		draw_line(a,tip,GOLD,3.,true)
		draw_colored_polygon(PackedVector2Array([tip,tip+front*14.+cross*7.,tip+front*14.-cross*7.]),GOLD)
		draw_circle(a,4.,GOLD,true,-1.,true)
	_txt(label,c.x-40.,c.y+73.,17,DIM,SEMI,80.,HORIZONTAL_ALIGNMENT_CENTER)


func _stations_front() -> bool:
	# Na vista de frente as dez setas estão em sequência. Uma única régua
	# acima delas evita que as chamadas se cruzem nas pontas de asa.
	if stage.labels.is_empty() or absf(stage.camera.basis.z.z)<.92: return false
	var row: Array[Dictionary] = []
	var area := _label_area()
	var y := area.end.y-90.
	for entry in stage.labels:
		var p := _project(entry.point)
		if not area.has_point(p) or _project(entry.arm).y<=p.y: return false
		var text: String = entry.label+"   "+_force(entry.n)
		if SEMI.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,18).x>98.: return false
		y = minf(y,p.y-66.)
		row.append({"tip":p,"text":text,"color":entry.color})
	row.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.tip.x<b.tip.x)
	if y<area.position.y or (not wide and (y<218. or (y<286. and row[-1].tip.x>1312.))): return false
	var previous := area.position.x-56.
	for i in row.size():
		var point: Vector2 = row[i].tip
		var x := clampf(point.x,previous+107.,area.end.x-51.-107.*(row.size()-1-i))
		previous = x
		var color: Color = row[i].color
		draw_line(Vector2(x,y+36.),point,color,1.35,true)
		draw_rect(Rect2(x-51.,y,102.,36.),Color(DEEP,.94))
		_line(x-51.,y+34.,102.,color,2.)
		_txt(row[i].text,x-51.,y+24.,18,PAPER,SEMI,102.,HORIZONTAL_ALIGNMENT_CENTER)
	return true


func _label_area() -> Rect2:
	if sequence.active: return sequence_ui.label_area(self)
	var thermal := bench.rupture_s>=0. or (panel.group==3 and panel.thermal and not wide)
	if wide: return camera_rect().grow_individual(-20.,-165. if message_s>0. else -98.,-20.,-188. if thermal else -120.)
	var bottom := 806. if details else 872.
	if thermal: bottom -= 85.
	var top := 144.
	if panel.group==6: top = 215. if details else 181.
	return Rect2(419.,top,1080.,bottom-top)


func _labels(title: Rect2, compass: bool) -> void:
	if stage.vector_mode==4 and _stations_front(): return
	var occupied: Array[Rect2] = []
	if bench.f.fire>.01 and stage._fire and stage._fire.flames.emitting:
		# Reserve o cofre para observar a ignição mesmo com os rótulos ativos.
		var source := _project(stage._fire.flames.global_position)
		if source.is_finite(): occupied.append(Rect2(source-Vector2(75.,112.),Vector2(192.,152.)))
	if not wide:
		occupied.append(title.grow(8.))
		occupied.append(Rect2(1194.,118.,162.,59.))
		if compass: occupied.append(Rect2(1370.,112.,146.,170.))
	var area := _label_area()
	for entry in stage.labels:
		if stage.camera.is_position_behind(entry.point): continue
		var p := _project(entry.point)
		if not area.has_point(p): continue
		var s: String = entry.label+"   "+_force(entry.n)
		var w := SEMI.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1.,18).x+24.
		var right := 1. if p.x>=960. else -1.
		for delta in [Vector2(right,-1),Vector2(-right,-1),Vector2(right,1),Vector2(-right,1),
				Vector2(right,-2.6),Vector2(-right,-2.6),Vector2(right,2.6),Vector2(-right,2.6)]:
			var pos: Vector2 = p+Vector2(delta.x*18.-(w if delta.x<0 else 0.),delta.y*23.-17.)
			var r := Rect2(pos,Vector2(w,34.))
			if not area.encloses(r): continue
			var clear := true
			for other in occupied:
				if r.intersects(other):
					clear = false
					break
			if not clear: continue
			occupied.append(r.grow(5.))
			draw_line(p,Vector2(r.end.x if delta.x<0. else r.position.x,r.get_center().y),entry.color,1.3,true)
			draw_rect(r,Color(DEEP,.91))
			_line(r.position.x,r.end.y-2.,w,entry.color,2.)
			_txt(s,r.position.x+12,r.position.y+23.,18,PAPER,SEMI)
			break


func _center() -> void:
	var area := camera_rect()
	draw_texture_rect(_glow,area,false)
	if DisplayServer.get_name()!="headless": draw_texture_rect(vp.get_texture(),area,false)
	var title := Rect2()
	if sequence.active:
		if stage.show_labels and moving_s<=0.: _labels(title,false)
		sequence_ui.draw(self)
		return
	var compass := not wide and (details or panel.group==0)
	if not wide:
		title = _model_title()
		if compass: _compass()
		if panel.group==6: _button("slice","Mapa 2D",1024.,124.,158.,46.,false,0,21,MINT)
		var label := "Sonda 3D" if app.pilot.prefer_pad or panel.group==6 else "Sonda 3D · F2"
		_button("probe",label,1198.,124.,154.,46.,panel.group==6,0,21,MINT)
		_toolbar()
	if panel.group==6: _probe_graph()
	elif stage.show_labels and moving_s<=0.: _labels(title,compass)
	if bench.rupture_s>=0. or (not wide and panel.group==3 and panel.thermal): _thermal()
	if wide: _wide_status()


func _model_title() -> Rect2:
	var name_: String = stage.model.title if bench.generic else "PT-SDV"
	var mode := "Estimativa por painéis" if bench.generic else "Modelo de voo"
	if bench.lifting: mode = "Linha sustentadora"
	if stage.vector_mode==4: mode = "Sustentação por seção" if bench.lifting else "Sustentação nos nós da asa"
	if panel.group==6 and name_.length()>11: name_ = name_.left(10)+"…"
	var title := (name_.left(18)+"…" if name_.length()>19 else name_)+"    /    "+mode
	var width := SEMI.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x
	var air := ""
	if details:
		air = "Ataque  %s°      Derrapagem  %s°      q  %s Pa" % [_num(bench.f.aoa_deg),_num(bench.f.slip_deg),_num(bench.dynamic_pa,0)]
		width = maxf(width,SEMI.get_string_size(air,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x)
	var box := Rect2(418.,123.,minf(width+28.,594. if panel.group==6 else 755.),81. if details else 48.)
	draw_rect(box,Color(DEEP,.78))
	_txt(title,431,155,23,PAPER,SEMI,box.size.x-26.)
	if details: _txt(air,431,187,21,DIM,SEMI,box.size.x-26.)
	return box


func _toolbar() -> void:
	var y := 809. if details else 875.
	draw_rect(Rect2(404,y,1112,960.-y),Color(DEEP,.80))
	if details:
		var scale_text := ("Linear" if stage.proportional else "Raiz")+" "+_num(stage.factor,1)+"×"
		if stage.vector_fit<.9999: scale_text = "Raiz auto"
		_button("scale","Escala   ·   "+scale_text,426,824,248,51,false,0,20)
		_button("labels","Rótulos",684,824,183,51,stage.show_labels,0,20,MINT)
		_button("grid","Piso de referência",877,824,220,51,stage.draw_grid,0,20,MINT)
		_button("rate","Velocidade do ensaio   ·   "+_rate_text(),1107,824,387,51,false,0,20)
	var flow := (2 if stage.trails.dense else 1) if stage.trails.active else 0
	_button("vector","Vetores   ·   "+Stage.FORCES[stage.vector_mode],426,891,248,53,false,0,20)
	_button("flow",FLOW[flow],684,891,183,53,flow>0,0,20,MINT)
	_button("camera","Câmera   ·   "+Stage.CAMERAS[stage.view],877,891,220,53,false,0,20)
	_button("reset","Centrar",1107,891,122,53,false,0,20)
	_button("wide","Vista ampla · "+("R1 + Triângulo" if app.pilot.prefer_pad else "Z"),1239,891,255,53,false,0,20)


func _rate_text() -> String:
	return _num(SPEEDS[speed_index],2 if speed_index==2 else 1)+"×"


func _wide_status() -> void:
	# O avião e a sonda continuam no mesmo ponto do mundo. Apenas a
	# projeção muda. Estado de pausa, série e risco permanecem visíveis.
	var area := camera_rect()
	var x := area.position.x+32.
	var y := area.position.y+28.
	var live := "Pausado" if paused else "Ao vivo"
	if speed_index: live += "   "+_rate_text()
	var status := live+"      ·      Vento  "+_num(bench.wind.length())+" m/s"
	if panel.group==6:
		var probe := panel.probe
		var name_ := probe.name_ if _motor_station() or probe.name_=="Hélice" else "Sonda"
		status += "      ·      "+name_+"  "+(_num(probe.speed,2)+" m/s" if probe.visible.size() and probe.visible[probe.HALF] else "oculta")
	if series.active: status += "      ·      Gravando  "+_num(series.tick/120.)+" s"
	if mode_s>0.:
		var pad: bool = app.pilot.prefer_pad
		var flow := (2 if stage.trails.dense else 1) if stage.trails.active else 0
		status += "      ·      "+("Quadrado" if pad else "V")+"   "+Stage.FORCES[stage.vector_mode]
		status += "      ·      "+("L3" if pad else "F")+"   "+FLOW[flow]
	var width := SEMI.get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x+63.
	draw_rect(Rect2(x,y,width,55.),Color(DEEP,.90))
	draw_circle(Vector2(x+21.,y+28.),6.,GOLD if paused else (Stage.DRAG if series.active else MINT),true,-1.,true)
	_txt(status,x+41.,y+35.,22,PAPER,SEMI)
	_button("wide","Mostrar painéis   ·   "+("Círculo" if app.pilot.prefer_pad else "Z"),area.end.x-314.,y,282.,55.,false,0,22)
	var caution := _caution()
	if not caution.is_empty():
		y = area.end.y-78.
		width = SEMI.get_string_size(caution,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x+42.
		draw_rect(Rect2(x,y,width,53.),Color(DEEP,.90))
		_txt(caution,x+21.,y+34.,22,GOLD,SEMI)


func _thermal() -> void:
	var b := bench
	var f := b.f
	var note := "Linha íntegra"
	var cause := "Aqueça ou resfrie o motor antes de romper a linha."
	var color := MINT
	if b.rupture_s>=0.:
		color = GOLD
		note = "Linha rompida"
		if b.interlock:
			note = "Proteção ativa"
			cause = "O suporte cortou a alimentação por avaria grave."
		elif f.EngineBay.active_fraction(f)>0.:
			note = "Chamas no motor"
			color = Stage.DRAG
			if b.carried_line:
				cause = "Ignição já no voo. " if b.flame_s==0. else "Ignição após %s s no suporte. " % _num(b.flame_s,2)
			else: cause = "Ignição %s s após a ruptura. " % _num(b.flame_s-b.rupture_s,2)
			cause += "A linha continua alimentada." if f.line_flow_lps>0. else "Queima do combustível residual."
		elif f.fire>0.:
			note = "Fumaça residual"
			cause = "Sem nova queima. A fumaça se dispersa."
			if f.line_flow_lps>0.: cause = "Ainda há vazamento. O combustível pode voltar a inflamar."
		elif b.extinguished_s>=0. and f.line_flow_lps<1.e-6:
			note = "Chamas extintas"
			if b.carried_line: cause = "Indicador zerou após %s s no suporte. A linha segue rompida." % _num(b.extinguished_s,2)
			else: cause = "Indicador zerou %s s após a ruptura. A linha segue rompida." % _num(b.extinguished_s-b.rupture_s,2)
		elif f.line_flow_lps<=0.: cause = "Sem vazão. Verifique a válvula, a bomba, o tanque e a mistura."
		elif f.exhaust_k<f.EngineBay.HOT_K: cause = "Vazamento com escape abaixo de %s °C." % _num(f.EngineBay.HOT_K-273.15,0)
		elif f.rho<=.22: cause = "Densidade insuficiente para manter a chama no modelo."
		else: cause = "Combustível se acumula junto ao escape quente."
	elif b.has_motor_fault():
		color = GOLD
		note = "Falha no voo"
		cause = b.motor_status()+". Reinicie com escape frio para reparar."
	var y := camera_rect().end.y-166. if wide else (731. if details else 797.)
	draw_rect(Rect2(431,y,1058,61),Color(DEEP,.94))
	draw_rect(Rect2(431,y,4,61),color)
	_txt(note,452,y+39.,23,color,SEMI)
	_txt(cause,696,y+39.,21,PAPER,REG,775.)


func _caution() -> String:
	var b := bench
	var caution := ""
	if b.drive==Lab.PISTON:
		if b.tip_mach()>=.85: caution = "Hélice fora da faixa de Mach do modelo"
		elif b.f.rpm>2700.: caution = "Acima da rotação nominal da hélice"
		elif b.f.fuel_flow_lph>=Lab.Propeller.SUPPLY_LPH*b.f.rotor.ratio: caution = "Limite de vazão de combustível"
	if caution=="" and b.mach>.3: caution = "Fluxo fora da faixa de baixa velocidade"
	if caution=="" and b.wind.z<-.01: caution = "Vento de cauda · resposta aproximada"
	for jet in b.jets:
		if jet.running and jet.air_kg_s<.0001: caution = "Sem vazão no bocal · confira a admissão"
	return caution


func _shoulder_hint() -> bool:
	# Um toque para trocar de aba não precisa fazer a legenda piscar.
	return _shoulder!=0 and _shoulder_s>=.18 and app.pilot.prefer_pad and not wide


func _hint() -> String:
	var pad: bool = app.pilot.prefer_pad
	if _shoulder_hint():
		if _shoulder>0: return "R1 + Cruz   Análise e CSV      ·      R1 + Quadrado   Mapa 2D      ·      R1 + Triângulo   Vista ampla"
		var base := "Marcar base" if reference.is_empty() else "Trocar base"
		var series_action := "Encerrar série" if series.active else "Gravar série"
		var hint := "L1 + Cruz   "+base+"      ·      L1 + Quadrado   "+series_action+"      ·      L1 + Triângulo   "+("Resumir" if details else "Mais detalhes")
		if from_review and sample_s>=0.: hint += "      ·      L1 + Create   Rever sequência"
		return hint
	if station_focus>=0: return "← →   Escolher estação      ·      ↑ ↓   Voltar à aba"
	if tool_focus>=0:
		return "← →   Escolher ajuste      ·      Cruz   Alterar      ·      ↑ ↓   Voltar à aba"
	if pad and (details or _station_panel()) and panel.cursor in [0,panel.items.size()-1]:
		var target := "Ajustes de exibição" if details else "Escolher estação"
		var map := "      ·      R1 + Quadrado   Mapa 2D" if panel.group==6 else ""
		return "L1 / R1   Abas      ·      Direcional   Ajustar      ·      "+("↑" if panel.cursor==0 else "↓")+"   "+target+map
	if not pad and _station_panel(): return "Aponte uma barra para comparar as asas      ·      Arraste para girar      ·      Roda   Zoom"
	if panel.group==6:
		if panel.cursor==0:
			var actions := "R1 + Quadrado   Mapa 2D      ·      L1 / R1   Abas" if pad else "M   Mapa 2D      ·      F2   Sair da sonda"
			return "← →   Posição      ·      "+actions
		return "Direcional   Ajustar      ·      R1 + Quadrado   Mapa 2D" if pad else "F2   Sair da sonda      ·      M   Mapa 2D"
	if pad:
		var change := "Cruz   Ativar" if panel.items[panel.cursor].type==&"action" else "Direcional   Ajustar"
		return "L1 / R1   Abas      ·      "+change+"      ·      Analógico direito   Girar"
	if panel.items[panel.cursor].type==&"number": return "Arraste para girar      ·      Roda   Zoom      ·      Duplo clique   Digitar valor"
	return "Arraste para girar      ·      Tab   Abas      ·      Enter   Ativar"


func _footer() -> void:
	_line(0,959,1920)
	var live := "Pausado" if paused else "Ao vivo"
	if speed_index: live += "   "+_rate_text()
	draw_circle(Vector2(46,996),6.,GOLD if paused else MINT,true,-1.,true)
	_txt(live,63,1004,23,PAPER,SEMI)
	var b := bench
	var state := "Vento  %s m/s" % _num(b.wind.length())
	if details:
		state += "       Mach  %s       Re  %s       Densidade  %s kg/m³       Gravidade  %s m/s²" % [
			_num(b.mach,3),_reynolds(),_num(b.rho,3),_num(b.gravity,3)]
	_txt(state,244,1004,22,DIM,SEMI)
	var caution := _caution()
	_right(caution if caution!="" else "Linhas de corrente aproximadas",1884,1004,19,GOLD if caution!="" else MINT,SEMI,450.)
	if message_s>0. and not _shoulder_hint(): return
	_txt(_hint(),36,1050,21,PAPER,REG,1450.)
	_right("Touchpad   Ajuda" if app.pilot.prefer_pad else "F1   Ajuda",1884,1050,21,PAPER,SEMI,270.)


func _notice() -> void:
	if message_s<=0. or _shoulder_hint(): return
	var w := minf(1540.,SEMI.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x+72.)
	var bar := Rect2(960.-.5*w,camera_rect().position.y+101. if wide else 1018.,w,51.)
	draw_rect(bar,DEEP)
	draw_rect(bar,GOLD,false,1.5)
	_txt(message,bar.position.x+20,bar.position.y+33.,22,PAPER,SEMI,w-40.,HORIZONTAL_ALIGNMENT_CENTER)


func _project(p: Vector3) -> Vector2:
	if stage.camera.is_position_behind(p): return Vector2.INF
	var area := camera_rect()
	return area.position+stage.camera.unproject_position(p)*area.size/Vector2(vp.size)


func _probe_sample() -> void:
	var field := stage.trails.field
	var skin := field.guide if field and not field._generic else null
	panel.probe.sample(bench,skin)


func _move_probe(pos: Vector2) -> void:
	var at := panel.probe.point
	var area := camera_rect()
	var local := (pos-area.position)*Vector2(vp.size)/area.size
	var depth := (stage.camera.global_transform.affine_inverse()*at).z
	if depth>=-.001: return
	var target := stage.camera.project_position(local,-depth)
	var limit := bench.diameter*.93 if bench.generic else 9.
	panel.probe.point = target.clamp(Vector3.ONE*-limit,Vector3.ONE*limit)
	panel.probe.name_ = "Livre"
	panel.rebuild()


func _probe_graph() -> void:
	var probe := panel.probe
	if probe.visible.size()!=probe.COUNT: return
	var area := _label_area()
	var prev := Vector2.INF
	for i in probe.COUNT:
		var p := _project(probe.position(i))
		if area.has_point(p) and probe.visible[i]:
			if area.has_point(prev): draw_line(prev,p,Color(GOLD,.9),1.8,true)
			if i%4==0: draw_circle(p,3.,GOLD,true,-1.,true)
			prev = p
		else: prev = Vector2.INF
	var center := _project(probe.point)
	if area.has_point(center):
		draw_circle(center,13.,Color(DEEP,.84),true,-1.,true)
		draw_arc(center,12.,0.,TAU,48,GOLD,2.3,true)
		for i in 4:
			var dir := Vector2.RIGHT.rotated(.5*PI*i)
			draw_line(center+dir*6.,center+dir*19.,GOLD,2.,true)
		draw_circle(center,3.,PAPER,true,-1.,true)
		if probe.speed>.01:
			var arrow := _project(probe.point+probe.velocity.normalized()*stage.distance*.071)
			if area.has_point(arrow) and center.distance_to(arrow)>24.:
				var tangent := center.direction_to(arrow)
				var across := tangent.orthogonal()
				draw_line(center+tangent*19.,arrow,Stage.THRUST,2.9,true)
				draw_colored_polygon(PackedVector2Array([arrow,arrow-tangent*12.+across*6.,arrow-tangent*12.-across*6.]),GOLD)


func _probe_plot() -> void:
	var probe := panel.probe
	if probe.visible.size()!=probe.COUNT: return
	_txt("Perfil em "+"XYZ"[probe.axis],RIGHT,505,33,PAPER,TALL)
	var note := _num(probe.speed,2)+" m/s" if probe.visible[probe.HALF] else "Sonda oculta"
	_right(note,1884.,505.,22,GOLD)
	var chart_rect := Rect2(RIGHT,538.,336.,150.)
	draw_rect(chart_rect,DEEP)
	for i in 3:
		_line(chart_rect.position.x,chart_rect.position.y+i*chart_rect.size.y*.5,chart_rect.size.x,RULE)
	if not probe.available:
		_txt("Perfil oculto pela malha",RIGHT,620.,22,DIM,SEMI,336.,HORIZONTAL_ALIGNMENT_CENTER)
		return
	_txt("Mín.  "+_num(probe.minimum,2),RIGHT,731.,21,DIM,SEMI)
	_right("Máx.  "+_num(probe.maximum,2)+" m/s",1884.,731.,21,DIM)
	var max_value := maxf(.1,probe.maximum)*1.08
	var prev := Vector2.INF
	for i in probe.COUNT:
		if not probe.visible[i]:
			prev = Vector2.INF
			continue
		var p := Vector2(chart_rect.position.x+chart_rect.size.x*i/(probe.COUNT-1.),
				chart_rect.end.y-chart_rect.size.y*probe.samples[i].length()/max_value)
		if prev.is_finite(): draw_line(prev,p,Stage.LIFT,2.4,true)
		if i==probe.HALF:
			draw_line(Vector2(p.x,chart_rect.position.y),Vector2(p.x,chart_rect.end.y),GOLD,1.5)
			draw_circle(p,5.,GOLD,true,-1.,true)
		prev = p
