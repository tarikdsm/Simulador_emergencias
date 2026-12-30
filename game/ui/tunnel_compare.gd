# SPDX-License-Identifier: GPL-3.0-only
extends "res://ui/tunnel_draw.gd"
## Comparação entre o campo medido e uma referência no mesmo ponto.
const Slice := preload("res://sim/flow_slice.gd")
const Volume := preload("res://sim/flow_volume.gd")
const Compare := preload("res://sim/flow_compare.gd")
const CutExport := preload("res://play/cut_export.gd")
const SpatialCut := preload("res://aircraft/section_display.gd")
const MAP := Rect2(168.,294.,1067.,539.)
const MAP_PIXEL := 11.
const PLANES := ["Perfil ZY","Frontal XY","Planta XZ"]
const CHANNELS := ["Velocidade","Vertical","q local"]
const SHADES := [Color("183a71"),Color("157ba6"),Color("2ac7b4"),Color("c5de95"),Color("feb454"),Color("f66e43")]
const DIVERGING := [Color("19679d"),Color("54bfdd"),Color("b4e5ed"),Color("f3edcf"),Color("febb6c"),Color("f77a4c"),Color("b72f36")]
const OPENED := Color("51c787")
const CLOSED := Color("a276d9")
var reference_scan: Scan
var _reference_model := ""
var cut: Slice
var cut_metric := 0
var cut_arrows := true
var cut_at := Slice.MID
var cut_ready := false
var cut_texture: ImageTexture
var _cut_segments := PackedVector2Array()
var _cut_waiting := false
var _held_cell := Vector2i.ZERO
var _next_cell := 0.
var saved_at := ""
var _export_serial := 0
var _save_thread := -1
var _save_request: CutExport
var _volume: Volume
var _volume_task := -1
var _discard := false
var _depth := Volume.MIDDLE
var _held_depth := 0
var _depth_repeat := 0.
var spatial: SpatialCut
var _wide_before := false
var _initial_before := false
var _turning := false
var _zoom_axis := 0
var _frozen_flow: Slice.Field
var _frozen_pose: Array[Transform3D] = []
var _frozen_size := Vector3.ZERO
var _frozen_station := {}
var _pair: Compare
var _pair_task := -1
var _delta: Compare.Layer
var _resume_pair := false


func _freeze_flow() -> void:
	# A cópia da polar muda de incidência a cada ponto. Conservar o
	# escoamento exato, incluindo o trânsito dos motores e a rajada.
	_frozen_flow = Slice.Field.new()
	_frozen_flow.configure(bench)
	_frozen_pose.clear()
	_frozen_size = Vector3.ZERO
	_frozen_station.clear()
	if bench.generic and panel.kind>=2:
		# O adaptador usa o centro da caixa neutra. Um furo interno
		# preserva essa referência mesmo com deflexão de um comando.
		_frozen_size = stage.model.bounds.size
		var probe := panel.probe
		if not probe.name_.is_empty():
			_frozen_station = {"point":probe.point,"axis":probe.axis,"width":probe.width}
	if not bench.generic and stage.is_inside_tree():
		stage.plane.sync(bench.f,0.,false)
		_frozen_flow.guide = stage.trails.current_skin(bench)
		if not _frozen_flow.guide:
			_frozen_pose = stage.trails._skin.poses(stage.plane)


func _forget_flow() -> void:
	_frozen_pose.clear()
	_frozen_size = Vector3.ZERO
	_frozen_station.clear()
	_frozen_flow = null


func _same_box(size: Vector3) -> bool:
	return _frozen_size!=Vector3.ZERO and _frozen_size.is_equal_approx(size)


func _panel_hint() -> String:
	if panel.group==0 and not wide:
		if panel.cursor==2:
			return "O sinal + indica ar subindo. Ataque é o ângulo do fluxo visto de lado."
		if panel.cursor==1 and bench.wind.length()>=.01 and absf(bench.wind_dir.y)<=.999:
			return "0° vem do nariz. +90° vem da direita. A seta mostra o fluxo visto de cima."
		if panel.cursor==0 and stage.vector_mode==1 and bench.wind.length()>=.01:
			return "O arrasto atua na direção do vento. A sustentação é perpendicular ao vento."
	if panel.group==5 and panel.cursor==0 and not panel.mount and not panel.dimensions and not wide and \
			bench.generic and _same_box(stage.model.bounds.size):
		if app.pilot.prefer_pad: return "R1 + Quadrado abre o mapa. No mapa, use Touchpad para comparar com a base."
		return "M abre o mapa. No mapa, use P para comparar com a base."
	return super._panel_hint()


func _resume_measurement() -> void:
	reference_scan.repeat_condition(bench)
	if not _frozen_station.is_empty():
		var probe := panel.probe
		probe.point = _frozen_station.point
		probe.axis = _frozen_station.axis
		probe.width = _frozen_station.width
		probe.name_ = "Livre"
	# A rajada e os transientes também devem conservar o instante marcado
	# até o jogador abrir o mapa. O relógio só volta a rodar por comando.
	paused = true


func mark_reference() -> void:
	# A cópia retém comando, defeito e instalação antes de qualquer edição.
	# A conta das amostras só começa quando a análise está em primeiro plano.
	reference_scan = Scan.new()
	reference_scan.begin(bench)
	reference = reference_scan.current
	_reference_model = stage.model.title if bench.generic else ""
	_freeze_flow()


func _has_volume() -> bool:
	return _volume_task<0 and _volume and _volume.result!=null


func _projected() -> bool:
	return _has_volume() and _volume.sections[_depth]==cut


func notify(text: String) -> void:
	message = text
	message_s = 4.


func _coordinate(value: float) -> String:
	var digits := 6 if cut.step<.001 else (4 if cut.step<.01 else 3)
	return _num(value,digits)+" m"


func _end_pair(wait := false) -> void:
	if _pair_task>=0:
		_pair.stop()
		if wait or not is_instance_valid(app): WorkerThreadPool.wait_for_task_completion(_pair_task)
		else: app._lab_jobs[_pair_task] = _pair
	_pair_task = -1
	_resume_pair = false
	_pair = null
	_delta = null


func _pair_action() -> void:
	if not cut_ready or _volume_task>=0 or spatial: return
	message_s = 0.
	if not _frozen_flow:
		mark_reference()
		notify("Base marcada. Altere a condição do ensaio e volte ao mapa para comparar.")
		return
	if _delta:
		_delta = null
		_color_cut()
		return
	if _pair_task>=0:
		_end_pair()
		notify("Comparação cancelada. A medição atual foi mantida.")
		return
	if _pair:
		_delta = _pair.layer(_depth,_projected())
		_color_cut()
		return
	# O primeiro traçado prepara a malha fixa num trabalhador. O corte
	# só fica pronto depois disso. Repor as seis poses da marcação sem
	# precisar mexer nas peças da montagem visível.
	if not _frozen_flow.guide and not _frozen_pose.is_empty():
		_frozen_flow.guide = stage.trails._skin.assemble(_frozen_pose)
	_pair = Compare.new(cut,_frozen_flow,_volume if _has_volume() else null)
	_pair_task = WorkerThreadPool.add_task(_pair.run,false,"Referência do fluxo no túnel")
	if _pair_task<0:
		_pair = null
		notify("Não foi possível iniciar a comparação.")


func _check_pair() -> void:
	if _pair_task<0 or not WorkerThreadPool.is_task_completed(_pair_task): return
	WorkerThreadPool.wait_for_task_completion(_pair_task)
	_pair_task = -1
	if not _pair.ready:
		notify("Base  ·  "+_pair.error)
		_pair = null
		return
	_delta = _pair.layer(_depth,_projected())
	_color_cut()


func _range() -> Vector2:
	if _delta: return _delta.bounds(cut_metric)
	return _volume.bounds(cut_metric) if _has_volume() else cut.bounds(cut_metric)


func _shade(t: float) -> Color:
	var colors: Array = DIVERGING if _delta or cut_metric==1 else SHADES
	var f := clampf(t,0.,1.)*(colors.size()-1)
	var j := mini(floori(f),colors.size()-2)
	return colors[j].lerp(colors[j+1],f-j)


func _color_cut() -> void:
	if not cut_ready: return
	if _delta and _delta.current!=cut: _delta = _pair.layer(_depth,_projected())
	_cut_segments.clear()
	var img := Image.create(Slice.W,Slice.H,false,Image.FORMAT_RGBA8)
	var range_ := _range()
	var ramp := PackedColorArray()
	for i in 256: ramp.append(_shade(i/255.))
	var blank := Color(DEEP,0.)
	for j in Slice.H:
		for i in Slice.W:
			var k := j*Slice.W+i
			if _delta:
				var state := _delta.mask[k]
				if state!=Compare.BOTH:
					img.set_pixel(i,j,OPENED if state==Compare.NEW_AIR else (CLOSED if state==Compare.WAS_AIR else blank))
					continue
			elif not cut.mask[k]:
				img.set_pixel(i,j,blank)
				continue
			var v := _delta.quantity(k,cut_metric) if _delta else cut.quantity(k,cut_metric)
			var level := inverse_lerp(range_.x,range_.y,v)
			img.set_pixel(i,j,ramp[clampi(roundi(level*255.),0,255)])
	# O tamanho e o formato são constantes em todas as camadas.
	# Reutilizar a textura também preserva a referência do desenho anterior.
	if cut_texture: cut_texture.update(img)
	else: cut_texture = ImageTexture.create_from_image(img)
	if spatial: spatial.change_layer(cut,cut_texture)
	queue_redraw()


func _pair_button() -> void:
	if _volume_task>=0 or not cut_ready: return
	var label := "Comparar" if _frozen_flow else "Marcar base"
	if _delta: label = "Ver atual"
	elif _pair_task>=0: label = "Cancelar"
	var key := "Touchpad" if app.pilot.prefer_pad else "P"
	_button("pair",label+"  ·  "+key,989,876,245,54,false,0,20,MINT)


func _signed_quantity(x: float) -> String:
	return ("+" if x>=.005 else "")+_num(x,2)


func _delta_point(k: int,p: Vector3) -> void:
	var a := _delta.prior
	var info := _delta.mask[k]
	var common := info==Compare.BOTH
	var suffix: String = " "+Slice.UNITS[cut_metric]
	var title := "VARIAÇÃO NA MIRA"
	var value := _signed_quantity(_delta.quantity(k,cut_metric))+suffix if common else "Ponto oculto"
	if info==Compare.NEW_AIR: value = "Ar só agora"
	elif info==Compare.WAS_AIR: value = "Ar só na base"
	_txt(title,1302,339,20,DIM,SEMI)
	_txt(value,1302,395,42,MINT if common else GOLD,TALL,490)
	_line(1302,418,492)
	_txt(CHANNELS[cut_metric],1302,453,21,DIM,SEMI)
	_right("Base",1619,453,21,DIM,SEMI,155)
	_right("Atual",1794,453,21,DIM,SEMI,158)
	_txt("Na mira",1302,495,23,PAPER,SEMI)
	_right(_num(a.quantity(k,cut_metric),2)+suffix if a.mask[k] else "—",1619,495,22,PAPER,SEMI,179)
	_right(_num(cut.quantity(k,cut_metric),2)+suffix if cut.mask[k] else "—",1794,495,22,MINT,SEMI,171)
	for i in 3:
		var y := 539.+i*39.
		_txt("XYZ"[i]+"  "+_coordinate(p[i]),1302,y,20,DIM,REG,161)
		_right(_num(a.flow[k][i],2)+" m/s" if a.mask[k] else "—",1619,y,21,PAPER,REG,147)
		_right(_num(cut.flow[k][i],2)+" m/s" if cut.mask[k] else "—",1794,y,21,PAPER,REG,151)
	_line(1302,640,492)
	_txt("Ar em ambos",1302,680,22,DIM)
	_right("%d / %d" % [_delta.count,Slice.W*Slice.H],1794,680,22)
	for i in 2:
		var y := 722.+41.*i
		draw_rect(Rect2(1302,y-16.,21.,16.),OPENED if i==0 else CLOSED)
		_txt("Ar só agora" if i==0 else "Ar só na base",1338,y,21,DIM)
		_right(str(_delta.opened if i==0 else _delta.closed),1794,y,22)
	_txt("As setas mostram a mudança do vetor de",1302,805,20,DIM)
	_txt("velocidade. A escala vale para esta camada.",1302,831,20,DIM)


func _current_point(k: int,p: Vector3) -> void:
	var v := cut.flow[k]
	var visible_ := cut.mask[k]!=0
	var unit: String = Slice.UNITS[cut_metric]
	var text := _num(cut.quantity(k,cut_metric),2)+" "+unit if visible_ else "Dentro da máscara"
	_txt("LEITURA NA MIRA",1302,339,20,DIM,SEMI)
	_txt(text,1302,400,46,MINT if visible_ else GOLD,TALL)
	_line(1302,424,492)
	_txt("Eixo",1302,464,22,DIM,SEMI)
	_right("Posição",1546,464,22,DIM)
	_right("Velocidade",1794,464,22,DIM)
	for i in 3:
		var y := 511.+i*43.
		_txt("XYZ"[i],1302,y,23,PAPER,SEMI)
		_right(_coordinate(p[i]),1546,y,22,PAPER,SEMI,190.)
		_right(_num(v[i],2)+" m/s" if visible_ else "—",1794,y,22,PAPER,SEMI,225.)
	_line(1302,627,492)
	_txt("Pressão dinâmica local",1302,670,22,DIM)
	_right(_num(cut.quantity(k,2),1)+" Pa" if visible_ else "—",1794,670,23,PAPER,SEMI,213.)
	_txt("Passo da grade",1302,711,22,DIM)
	_right(_num(cut.step*1000.,3 if cut.step<.001 else 1)+" mm",1794,711,23)
	if cut.density.is_empty():
		_txt("Amostras externas",1302,752,22,DIM)
		_right("%d / %d" % [cut.samples,Slice.W*Slice.H],1794,752,23)
	else:
		_txt("Densidade local",1302,752,22,DIM)
		_right(_num(cut.density_at(k),4)+" kg/m³" if visible_ else "—",1794,752,23)
