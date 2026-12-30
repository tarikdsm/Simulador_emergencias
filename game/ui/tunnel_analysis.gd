# SPDX-License-Identifier: GPL-3.0-only
extends "res://ui/tunnel_slice.gd"
## Janela de comparação e varredura. O CSV usa as grandezas internas em SI.
const PLOT := Rect2(195.,325.,810.,342.)
const KEYS := ["cl","cd","cm"]
const CAPTIONS := ["Sustentação  CL","Arrasto  CD","Arfagem  Cm"]
const PALETTE := [Stage.LIFT,Stage.DRAG,Stage.SIDE]
var manual := false


func _draw() -> void:
	hits.clear()
	var modal := manual or scan!=null or cut!=null
	draw_rect(Rect2(Vector2.ZERO,size),DEEP if modal else INK)
	draw_set_transform(offset())
	if modal:
		draw_rect(Rect2(76,88,1768,878),BLUE)
		_line(76,88,1768,MINT,4.)
		_button("dismiss","Fechar",1635,122,161,53)
		if cut: _map_window()
		elif manual: _manual()
		else: _analysis()
	else:
		_center()
		if not wide:
			_top()
			_controls()
			_balance()
			_footer()
	_notice()


func _manual() -> void:
	_txt("Como ensaiar um modelo",124,166,46,PAPER,TALL)
	var rows := [
		["Escolher ensaio","1 a 6","Create"],["Alternar aba","Tab ou Shift + Tab","L1 / R1"],
		["Escolher e ajustar","Setas, Shift acelera","Direcional"],["Ativar opção","Enter","Cruz"],
		["Girar a câmera","Arrastar ou WASD","Analógico direito"],["Aproximar e afastar","Roda ou + / −","R2 / L2"],
		["Mudar câmera","C","Triângulo"],["Centralizar","R","R3"],
		["Alternar vetores","V","Quadrado"],["Alternar fluxo","F","L3"],
		["Mais detalhes","I","Segure L1 + Triângulo"],["Vista ampla","Z","Segure R1 + Triângulo"],
		["Condições salvas","Vento · última linha · Enter","Vento · última linha · Cruz"],
		["Gravar ou encerrar série","L","Segure L1 + Quadrado"],
		["Pausar / retomar","Espaço","Options"],["Marcar base","B","Segure L1 + Cruz"],
		["Análise e CSV","P","Segure R1 + Cruz"],["Mapa 2D","M","Segure R1 + Quadrado"],
		["Ajuda","F1","Touchpad"],["Voltar","Esc","Círculo"]]
	if from_review and sample_s>=0.:
		rows.insert(13,["Rever sequência","F3","Segure L1 + Create"])
	_txt("AÇÃO",124,240,19,GOLD,SEMI)
	_txt("TECLADO E MOUSE",482,240,19,GOLD,SEMI)
	_txt("CONTROLE",787,240,19,GOLD,SEMI)
	for i in rows.size():
		var y := roundf(lerpf(280.,910.,float(i)/(rows.size()-1)))
		_txt(rows[i][0],124,y,22,PAPER,SEMI)
		_txt(rows[i][1],482,y,22,DIM)
		_txt(rows[i][2],787,y,22,DIM)
	var probe := "Em Modelo, R1 abre a Sonda 3D." if app.pilot.prefer_pad else "F2 abre a Sonda 3D."
	var volume := "L3" if app.pilot.prefer_pad else "B"
	var notes := [
		["Forças e momentos","O suporte imobiliza o modelo. O saldo inclui o peso na vertical. Sustentação e arrasto usam os eixos do vento, e a tração mede a componente para o nariz (−Z)."],
		["Vistas e vetores","Em Mais detalhes, suba além da primeira linha para ajustar escala, rótulos, piso e tempo. Raiz amplia forças pequenas. Linear preserva proporções. Na vista ampla, o direcional reabre os painéis." if app.pilot.prefer_pad else
			"Em Mais detalhes, ajuste a escala (X), os rótulos (H), o piso (G) e o tempo (T). Raiz amplia forças pequenas. Linear preserva proporções. Na vista ampla, as setas reabrem os painéis."],
		["Medição e fluxo","Marque uma base. Compare as forças em Análise. "+probe+" No Mapa 2D, "+volume+" calcula o volume e "+("Touchpad" if app.pilot.prefer_pad else "P")+" compara o fluxo com a base."],
		["Outros corpos de prova","Em Modelo, abra ou arraste um GLB, OBJ ou STL local. Confira escala, eixos, massa e centro de gravidade. A malha estática usa uma estimativa por painéis expostos ao vento."]]
	for i in notes.size():
		var y := 254.+172.*i
		_txt(notes[i][0],1098,y,31,MINT,TALL)
		draw_multiline_string(REG,Vector2(1098,y+38.),notes[i][1],HORIZONTAL_ALIGNMENT_LEFT,662.,22,4,PAPER)


func _advance_scan() -> void:
	var done := scan.advance(1 if scan.probe.generic else 32)
	if reference_scan and reference_scan.angles.size()==scan.angles.size():
		# Em malhas grandes, respeitar uma integração por quadro.
		if scan.probe.generic and not done: return
		scan_done = reference_scan.advance(1 if reference_scan.probe.generic else 32) and done
	else: scan_done = done


func _same_axes() -> bool:
	return reference_scan and reference_scan.angles.size()==scan.angles.size()


func open_scan() -> void:
	scan = Scan.new()
	scan.begin(bench)
	selected = 0
	for i in scan.angles.size():
		if absf(scan.angles[i]-bench.incidence)<absf(scan.angles[selected]-bench.incidence): selected = i
	scan_done = false
	saved_at = ""


func save_csv(folder := "user://ensaios") -> bool:
	if not scan or not scan_done: return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK:
		notify("Não foi possível criar a pasta dos ensaios.")
		return false
	var date := Time.get_datetime_string_from_system().replace(":","-")
	var name_ := "ensaio-"+date
	var path := folder.path_join(name_+".csv")
	while FileAccess.file_exists(path):
		_export_serial += 1
		path = folder.path_join(name_+"-%02d.csv" % _export_serial)
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:
		notify("Falha ao abrir o arquivo para gravação.")
		return false
	LogBook.write_scan(file,scan,reference,reference_scan if _same_axes() else null)
	file.flush()
	var status := file.get_error()
	file.close()
	if status!=OK:
		notify("Falha ao salvar os resultados do ensaio.")
		return false
	export_path = ProjectSettings.globalize_path(folder)
	saved_at = path.get_file()
	notify("Arquivo salvo em ensaios  ·  "+saved_at)
	return true


func _base_description() -> String:
	if _reference_model.is_empty():
		return "Base  %s m/s     ·     Ataque %s°     ·     Furo %s cm" % [
			_num(reference.speed),_num(rad_to_deg(reference.alpha)),_num(reference.hole_d*100.,0)]
	# O furo de uma malha externa faz parte da geometria. A variável
	# hole_d mede somente a abertura configurável da asa do PT-SDV.
	var prefix := "Base  %s m/s   ·   Fluxo vertical %s°   ·   " % [
		_num(reference.speed),_num(rad_to_deg(reference.elevation_rad))]
	var title := _reference_model
	if REG.get_string_size(prefix+title,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x>718.:
		var tail := "…"+title.right(7)
		title = title.left(mini(24,title.length()-8))
		while not title.is_empty() and REG.get_string_size(prefix+title+tail,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x>718.:
			title = title.left(-1)
		title += tail
	return prefix+title


func _analysis() -> void:
	_txt("Análise do ensaio",124,166,46,PAPER,TALL)
	var motor := "Sem motor" if bench.drive==Lab.BARE else "Rotação em equilíbrio"
	_txt("Vento fixo em %s m/s   ·   Origem horizontal %s°   ·   %s" %
		[_num(bench.wind.length()),_num(rad_to_deg(bench.azimuth)),motor],480,163,22,DIM)
	for i in 3: _button("chart",CAPTIONS[i],124+242*i,217,230,49,chart==i,i,22,PALETTE[i])
	if scan_done and scan.current.q_pa<.01:
		_txt("Sem vento externo, os coeficientes não estão definidos.",124,453,25,GOLD,SEMI)
		_txt("Ainda é possível medir as forças e a esteira do motor.",124,510,23,DIM)
	elif scan_done: _graph()
	else:
		var progress := scan.samples.size()/float(scan.angles.size())
		if _same_axes(): progress = .5*(progress + reference_scan.samples.size()/float(scan.angles.size()))
		_txt("Medindo a curva   %d %%" % roundi(100*progress),195,445,28,DIM,SEMI)
		_line(195,490,PLOT.size.x,RULE,5.)
		_line(195,490,PLOT.size.x*progress,MINT,5.)
	_txt("No suporte",1075,250,31,PAPER,TALL)
	var paired := not reference.is_empty()
	var value_x := 1480. if paired else 1794.
	_right("Atual",value_x,250,21,GOLD)
	if paired:
		_right("Base",1637.,250,21,GOLD)
		_right("Variação",1794.,250,21,GOLD)
	_line(1075,272,718)
	for i in METRICS.size():
		var key: String = METRICS[i]
		if key=="flow_m3s" and scan.current.hole_d<=0. and (not paired or reference.hole_d<=0.): continue
		var y := 311.+41.*i
		var precision := 4 if i>=8 else 1
		_txt(METRIC_TEXT[i],1075,y,21,DIM)
		var sense := -1. if key in ["my_nm","mz_nm"] else 1.
		var undefined: bool = i in [8,9,10] and scan.current.q_pa<.01
		_right("—" if undefined else _num(sense*scan.current[key],precision),value_x,y,21)
		if not paired: continue
		if i in [8,9,10] and reference.q_pa<.01:
			_right("—",1637.,y,21,DIM)
			_right("—",1794.,y,21,DIM)
		else:
			_right(_num(sense*reference[key],precision),1637.,y,21,DIM)
			_right("—" if undefined else _num(sense*(scan.current[key]-reference[key]),precision),1794.,y,21,MINT)
	_line(1075,797,718)
	if not paired: _txt("Marque uma base com "+("L1 + Cruz" if app.pilot.prefer_pad else "B")+" antes de comparar.",1075,837,21,GOLD)
	else: _txt(_base_description(),1075,837,21,DIM)
	_txt("← →   Amostra       ↑ ↓   Curva       "+("Cruz" if app.pilot.prefer_pad else "Enter")+"   Salvar CSV",124,914,21,DIM)
	if saved_at!="": _button("folder","Abrir pasta",1334,879,193,52)
	if scan_done: _button("csv","Exportar CSV",1542,879,252,52,true,0,22,MINT)


func _graph() -> void:
	var key: String = KEYS[chart]
	var color: Color = PALETTE[chart]
	var paired: bool = _same_axes() and reference.q_pa>=.01
	var low := 0.
	var high := 0.
	if paired:
		for point in reference_scan.samples:
			low = minf(low,point[key])
			high = maxf(high,point[key])
		for i in 3: _line(866.+i*19.,242.,12.,GOLD,3.)
		_txt("Base",936,248,20,GOLD,SEMI)
	for point in scan.samples:
		low = minf(low,point[key])
		high = maxf(high,point[key])
	var pad := .08*maxf(.005,high-low)
	low -= pad
	high += pad
	var first := scan.angles[0]
	var last := scan.angles[-1]
	draw_rect(PLOT,DEEP)
	_hit("plot",PLOT)
	for i in 5:
		var y := PLOT.end.y-PLOT.size.y*i/4.
		_line(PLOT.position.x,y,PLOT.size.x,RULE)
		_right(_num(lerpf(low,high,i/4.),2 if chart==0 else 3),PLOT.position.x-13.,y+7.,18,DIM)
	for i in 6:
		var x := PLOT.position.x+PLOT.size.x*i/5.
		draw_line(Vector2(x,PLOT.position.y),Vector2(x,PLOT.end.y),RULE,1.)
		_txt(_num(rad_to_deg(lerpf(first,last,i/5.)),0)+"°",x-40.,PLOT.end.y+32.,18,DIM,SEMI,80.,HORIZONTAL_ALIGNMENT_CENTER)
	var path := PackedVector2Array()
	if paired:
		for i in reference_scan.samples.size():
			if i%2: continue
			var point := reference_scan.samples[i]
			var next := reference_scan.samples[mini(i+1,reference_scan.samples.size()-1)]
			var a := Vector2(inverse_lerp(first,last,point.elevation_rad),1.-inverse_lerp(low,high,point[key]))
			var b := Vector2(inverse_lerp(first,last,next.elevation_rad),1.-inverse_lerp(low,high,next[key]))
			draw_line(PLOT.position+PLOT.size*a,PLOT.position+PLOT.size*b,GOLD,2.6,true)
	for point in scan.samples:
		var p := Vector2(inverse_lerp(first,last,point.elevation_rad),1.-inverse_lerp(low,high,point[key]))
		path.append(PLOT.position+PLOT.size*p)
	draw_polyline(path,color,3.8,true)
	var sample := scan.samples[selected]
	var spot := path[selected]
	draw_line(Vector2(spot.x,PLOT.position.y),Vector2(spot.x,PLOT.end.y),GOLD,1.8)
	draw_circle(spot,8.,INK,true,-1.,true)
	draw_circle(spot,5.5,GOLD,true,-1.,true)
	_txt("Fluxo vertical  %s°      CL  %s      CD  %s      Cm  %s" %
		[_num(rad_to_deg(sample.elevation_rad)),_num(sample.cl,3),_num(sample.cd,4),_num(sample.cm,4)],124,765,24,PAPER,SEMI)
	if scan.best>=0:
		var best := scan.samples[scan.best]
		_txt("Melhor L/D da varredura   %s   a   %s°" % [_num(best.lift_n/best.drag_n,2),_num(rad_to_deg(best.elevation_rad))],124,817,22,MINT,SEMI)
	if paired:
		var delta: float = sample[key]-reference_scan.samples[selected][key]
		_txt("Δ "+["CL","CD","Cm"][chart]+"   "+_num(delta,4),754,817,22,GOLD,SEMI)


func save_profile(folder := "user://ensaios") -> bool:
	_probe_sample()
	var probe := panel.probe
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK:
		notify("Não foi possível criar a pasta dos ensaios.")
		return false
	var date := Time.get_datetime_string_from_system().replace(":","-")
	var path := folder.path_join("sonda-"+date+".csv")
	while FileAccess.file_exists(path):
		_export_serial += 1
		path = folder.path_join("sonda-"+date+"-%02d.csv" % _export_serial)
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:
		notify("Não foi possível salvar o perfil.")
		return false
	CutExport.write_profile(file,probe,bench.snapshot())
	file.flush()
	var status := file.get_error()
	file.close()
	if status!=OK:
		notify("Falha ao gravar a leitura da sonda.")
		return false
	export_path = ProjectSettings.globalize_path(folder)
	saved_at = path.get_file()
	notify("Perfil salvo em ensaios  ·  "+saved_at)
	return true
