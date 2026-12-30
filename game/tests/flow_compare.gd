# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/volume_play.gd"
## Dois escoamentos, uma grade. A gravação congela até os estados de
## passagem que a polar de equilíbrio não reproduz.
const Pair := preload("res://sim/flow_compare.gd")
const Csv := preload("res://play/cut_export.gd")


func _settle() -> void:
	var deadline := Time.get_ticks_msec()+65000
	while (not ui.cut_ready or ui._volume_task>=0 or ui._pair_task>=0) and Time.get_ticks_msec()<deadline:
		app._process(.016)
		if not capture: OS.delay_msec(13)
		await process_frame
	for i in 2:
		app._process(.016)
		await process_frame
	check(ui.cut_ready and ui._pair_task<0 and ui._volume_task<0,"terminar a medição e a comparação")


func _touch() -> void:
	var e := InputEventJoypadButton.new()
	e.device = PAD
	e.button_index = JOY_BUTTON_TOUCHPAD
	e.pressed = true
	app._input(e)
	e.pressed = false
	app._input(e)


func _validate(tag: String) -> void:
	var m := ui._delta
	if not m:
		check(false,tag+" sem comparação  "+ui.message)
		return
	var a := m.prior
	var b := m.current
	check(b==ui.cut and a.plane==b.plane and a.step==b.step and a.center==b.center,tag+" grade única")
	var ok := true
	var largest := Vector3.ZERO
	var one_side := 0
	for i in Slice.W*Slice.H:
		var state := a.mask[i]+2*b.mask[i]
		if m.mask[i]!=state: ok = false
		if state!=Pair.BOTH:
			if not is_nan(m.quantity(i,0)) or not is_nan(m.quantity(i,1)) or not is_nan(m.quantity(i,2)): ok = false
			if state!=0: one_side += 1
			continue
		if m.flow[i]!=(b.flow[i]-a.flow[i]): ok = false
		for j in 3:
			var value := b.quantity(i,j)-a.quantity(i,j)
			if absf(value-m.quantity(i,j))>.0000001*maxf(1.,absf(value)): ok = false
			largest[j] = maxf(largest[j],absf(value))
	check(ok and m.opened+m.closed==one_side,tag+" valores, densidade e máscaras dos 4.753 pontos")
	check(largest.max(m.peak)==m.peak and m.count+m.opened==b.samples and m.count+m.closed==a.samples,tag+" extremos e totais")
	var segs := ui._arrow_points()
	var arrows := true
	for n in range(0,segs.size(),6):
		var p := .5*(segs[n]+segs[n+1])
		var k := b.index(Vector2i((p-Lab.MAP.position)/Lab.MAP_PIXEL))
		var u := m.flow[k]
		var v := Vector2(u.dot(Slice.AXIS_H[b.plane]),-u.dot(Slice.AXIS_V[b.plane]))
		if m.mask[k]!=Pair.BOTH or (segs[n+1]-segs[n]).normalized().dot(v.normalized())<.99999: arrows = false
	check(arrows,tag+" setas representam a variação do vetor")
	print("CAMPO ",tag," comum=",m.count," abre=",m.opened," fecha=",m.closed," extremos=",largest," setas=",segs.size()/6)


func _table(tag: String) -> void:
	var diff := ui._delta
	check(ui.save_cut(folder),"exportar diferenças")
	_key(KEY_P)
	ui._finish_cut_file(true)
	var path := folder.path_join(ui.saved_at)
	check(ui.saved_at.begins_with("diferenca-") and not FileAccess.file_exists(path.get_basename()+".vti"),"CSV específico de variações")
	var f := FileAccess.open(path,FileAccess.READ)
	if not f:
		check(false,"abrir a tabela")
		return
	var header := f.get_csv_line()
	var ok := header.size()==35 and header[25]=="delta_v_ms" and header[-1]=="tempo_atual_s"
	for i in Slice.W*Slice.H:
		var r := f.get_csv_line()
		if r.size()!=35:
			ok = false
			break
		ok = ok and int(r[6])==int(ui._projected()) and int(r[7])==ui._depth+1
		ok = ok and r[10].is_empty()==(not diff.prior.mask[i]) and r[18].is_empty()==(not diff.current.mask[i])
		ok = ok and absf(float(r[30])-ui.reference.elapsed_s)<1.e-6
		if diff.mask[i]!=Pair.BOTH:
			for j in range(22,27): ok = ok and r[j].is_empty()
			continue
		for j in 3:
			ok = ok and absf(float(r[16+j])-float(r[10+j])-float(r[22+j]))<.00002
		for j in 2:
			ok = ok and absf(float(r[19+j])-float(r[13+j])-float(r[25+j]))<.01
	check(ok and f.get_position()==f.get_length(),tag+" dados na exportação ao alternar campo")
	f.close()
	print("TABELA ",tag," ",ui.saved_at)
	_key(KEY_P)
	check(ui._delta!=null and ui._pair_task<0,"a base ainda está em memória")


func _hole() -> void:
	ui.select(5)
	var b := ui.bench
	var snap := b.snapshot()
	ui._activate({"id":&"compare_hole"})
	for i in 8: app._process(.016)
	check(ui.scan_done and ui.reference.hole_d==0. and b.snapshot()==snap,"comparar asa íntegra e perfurada")
	_key(KEY_ESCAPE)
	_key(KEY_M)
	await _settle()
	_touch()
	await _settle()
	_validate("asa")
	if not ui._delta: return
	var mid := ui.cut.index(Slice.MID)
	check(ui._delta.mask[mid]==Pair.NEW_AIR and ui._delta.opened>10 and not ui._delta.closed,"sem medir dentro da chapa")
	await _capture("delta_asa")
	await _table("asa")
	_key(KEY_V)
	_stick()
	await _settle()
	_validate("asa 3D")
	if not ui._delta or not ui._projected(): return
	var pair := ui._pair
	var fixed := pair.fixed
	check(fixed.grid.dx==ui._volume.grid.dx and fixed.origin==ui._volume.origin and fixed.grid.n==ui._volume.grid.n,"resolver com a mesma grade")
	check(fixed.aperture_faces.is_empty() and ui._volume.bore_measured_m3s>4.,"parede na base e vazão no atual")
	await _capture("delta_asa_volume")
	var request := Csv.new()
	request.folder = ProjectSettings.globalize_path(folder)
	request.cut = fixed.result
	request.volume = fixed
	request.depth = Volume.MIDDLE
	request.wind = fixed.source.field._wind
	request.elapsed = ui.reference.elapsed_s
	request.run()
	check(not request.vtk.is_empty() and request.error.is_empty(),"base e volume íntegros")
	print("CORTE integra ",request.filename)
	for i in 10: _key(KEY_DOWN)
	await _capture("delta_asa_mira")
	_key(KEY_Z)
	app._process(.016)
	check(ui.spatial and ui._delta.current==ui.cut and ui.spatial.section.position.is_equal_approx(ui.cut.center),"diferença de cor na vista 3D")
	await _capture("delta_asa_3d")
	_key(KEY_E)
	_key(KEY_ESCAPE)
	for d in [0,7,11,12,13,17,24]:
		ui._move_depth(d-ui._depth)
		_validate("camada %d" % d)
		var bound := ui._range()
		_key(KEY_B)
		check(ui._delta.prior==fixed.bases[d] and ui._range()==bound,"mesma escala inicial e projetada")
		_key(KEY_B)
		check(ui._delta.prior==fixed.sections[d] and ui._range()==bound,"mesma profundidade")
	ui._move_depth(12-ui._depth)
	_key(KEY_Q)
	await _table("asa3d")
	check(snap==b.snapshot(),"a montagem original permanece congelada")
	_key(KEY_ESCAPE)
	check(not ui.cut and not ui._pair and not ui._delta and ui._frozen_flow!=null,"liberar volume, reter marcação")


func _propeller() -> void:
	ui._trainer()
	ui.select(1)
	ui._tab(3)
	var b := ui.bench
	b.altitude = 0.
	b.incidence = 0.
	b.speed = 54.
	b.throttle = .68
	b.equilibrate()
	ui.mark_reference()
	var head := ui.reference.duplicate()
	b.ignition = false
	b.equilibrate()
	_key(KEY_F2)
	_key(KEY_M)
	await _settle()
	_touch()
	await _settle()
	_validate("hélice")
	if not ui._delta: return
	var k := ui.cut.index(Slice.MID)
	var dk := k+28
	var a := ui._delta.prior
	var c := ui._delta.current
	check(a.flow[k].y>2. and c.flow[k].y<0. and ui._delta.quantity(k,1)<-2.75,"giro oposto a 70% do raio")
	check(a.flow[k].y-a.flow[dk].y>4.9 and c.flow[k].y-c.flow[dk].y<-.92,"ambas as metades da hélice")
	await _capture("delta_helice")
	_key(KEY_B)
	await _settle()
	_validate("hélice 3D")
	check(ui._projected() and ui._delta.prior.flow[k].y>3. and ui._delta.current.flow[k].y>0.,"rotação com interferência do capô")
	await _table("helice")
	await _capture("delta_helice_volume")
	_key(KEY_Z)
	app._process(.016)
	await _capture("delta_helice_3d")
	_key(KEY_ESCAPE)
	_key(KEY_V)
	_validate("q da hélice")
	_key(KEY_P)
	check(not ui._delta and ui.reference==head,"mostrar apenas o instante atual")
	_key(KEY_P)
	check(ui._delta!=null and ui._pair_task<0,"reusar o volume da comparação")
	ui._close_cut()
	_key(KEY_M)
	await _settle()
	_key(KEY_P)
	_key(KEY_P)
	check(ui._pair_task<0 and ui._pair==null,"cancelar sem alterar a medição")
	_key(KEY_P)
	_key(KEY_C)
	await _settle()
	check(ui.cut.plane==2 and not ui._delta,"não misturar planos")
	_key(KEY_P)
	await _settle()
	_validate("hélice em planta")
	_key(KEY_LEFT)
	var cursor := ui.cut.position(ui.cut_at.x,ui.cut_at.y)
	_key(KEY_R)
	_key(KEY_F2)
	_key(KEY_F2)
	check(ui.panel.probe.name_=="Livre" and ui.panel.probe.point==cursor,"preservar uma leitura transferida à sonda")


func _glider_pair() -> void:
	ui._glider()
	for i in 300:
		app._process(.016)
		if not ui.cad.busy(): break
		await process_frame
	check(ui.bench.generic!=null and ui.bench.lifting!=null and not ui._frozen_flow,"nova montagem sem base de outro corpo")
	ui._tab(6)
	_key(KEY_M)
	await _settle()
	_key(KEY_P)
	check(ui._frozen_flow!=null and not ui._delta,"marcar pelo mapa")
	_key(KEY_P)
	await _settle()
	_validate("planador sem mudança")
	if not ui._delta: return
	check(ui._delta.peak==Vector3.ZERO and ui._arrow_points().is_empty(),"diferença nula reproduzível")
	ui._close_cut()
	var b := ui.bench
	b.aileron = -.8
	b.flap_angle = deg_to_rad(24.)
	ui._articulate()
	b.azimuth = .2
	b.evaluate()
	_key(KEY_M)
	await _settle()
	_key(KEY_P)
	await _settle()
	_validate("planador com deflexão")
	check(ui._delta.peak.x>.001,"comparação sensível a comando e vento")
	await _capture("delta_planador")
	ui._close_cut()


func _panel(path: String,unit := 0) -> void:
	ui._prepare_import("res://art/plane/ensaios/"+path+".obj")
	ui.panel.mount.unit = unit
	ui._apply_import()
	for i in 300:
		app._process(.016)
		if not ui.cad.busy(): break
		await process_frame
	check(not ui.cad.busy() and ui.stage.model.error.is_empty() and ui.stage.model.title==path,
			"montar "+path+"  "+ui.stage.model.error)


func _panel_edges(layer: Slice, opened: bool) -> bool:
	# A face em ±6 cm coincide com os centros da grade de passo 2 cm.
	# Os raios em cima da borda do polígono do furo são tangentes.
	for z in range(-29,30):
		var radius := Vector2(layer.center.x,.02*z).length()
		for y in range(-3,4):
			if opened and absf(radius-.2)<.0005 and absi(y)<3: continue
			var air := absi(y)==3 or (opened and radius<.2)
			if bool(layer.mask[layer.index(Slice.MID+Vector2i(z,y))])!=air: return false
	return true


func _scaled_panels() -> void:
	# Mesmo sólido e mesmo furo em metros, centímetros e dos dois
	# lados do limiar da ampliação numérica da malha de colisão.
	var model := preload("res://aircraft/lab_model.gd").new()
	for name_: String in ["painel-integro","painel-perfurado"]:
		var area := 0.
		var load_n := Vector3.ZERO
		for span: float in [2.4,2.0001,2.,1.9999,.24,.024,.012]:
			var scale_m := span/2.4
			var tag := "%s %.4f m" % [name_,span]
			if not model.load_geometry("res://art/plane/ensaios/"+name_+".obj",scale_m):
				check(false,"montar "+tag)
				continue
			model.solver.evaluate(Vector3.UP*10.,1.225)
			if span==2.4:
				area = model.solver.projected_area
				load_n = model.solver.force
			var size2 := scale_m*scale_m
			check(area>0. and load_n.y>0. and absf(model.solver.projected_area/size2-area)<.00001*area and
				(model.solver.force/size2).distance_to(load_n)<.00001*load_n.length(),"força e área em "+tag)
			var guide := model.solver.surface.snapshot()
			var step := .02*scale_m
			var ray := Vector3.UP*(.1*scale_m)
			var valid := true
			for x in [-8,0,6]:
				for z in range(-29,30):
					var center := Vector3(2*x,0,z)*step
					var radius := center.length()/scale_m
					if name_=="painel-perfurado" and absf(radius-.2)<.0005: continue
					var solid := name_=="painel-integro" or radius>.2
					var spans: PackedVector2Array = guide.occlusion(center,Vector3.UP,Vector4.ZERO,step)
					for d: Vector3 in [ray,-ray]:
						var hit: Dictionary = guide.first_hit(center-d,center+d)
						if hit.is_empty()==solid: valid = false
						elif solid and (Vector3(hit.position)+.6*d).distance_to(center)>.001*step: valid = false
					for y in range(-3,4):
						if guide.masked(spans,step*y)!=(solid and absi(y)<3): valid = false
			check(valid,"mesmas faces, distâncias e máscaras em "+tag)
	model.free()


func _panel_pair() -> void:
	_scaled_panels()
	await _panel("painel-integro")
	if failures: return
	check(not ui._frozen_flow and ui.bench.generic!=null,"troca de dimensões libera campo anterior")
	var b := ui.bench
	b.gas_mode = b.PT
	b.pressure = 91000.
	b.temperature = 290.7
	b.gravity = 7.8
	b.incidence = deg_to_rad(46.)
	b.azimuth = deg_to_rad(-6.)
	b.speed = 31.
	b.gust = 4.
	b.period = 2.5
	b.set_drive(b.TWIN_JET)
	b.jets[0].offset = Vector3.LEFT*.4
	b.jets[0].area_m2 *= .92
	b.ignition_r = false
	for i in 7: b.step(1./120.)
	var p := ui.panel.probe
	p.name_ = "Livre"
	p.point = Vector3.ZERO
	p.axis = 1
	p.width = .96
	ui.mark_reference()
	ui.reference_scan.advance(61)
	var ref := b.snapshot()
	check(ref==ui.reference,"polar de uma malha preserva ponto original")
	b.gas_mode = b.ISA
	b.incidence = -.4
	b.speed = 53.
	p.point = Vector3.UP
	b.set_drive(b.BARE)
	await _panel("painel-perfurado")
	if failures: return
	check(ui.paused and ui._frozen_flow!=null and b.jets.size()==2,"repetir ensaio na segunda geometria")
	if not ui._frozen_flow: return
	var legend := ui._base_description()
	check("painel-integro" in legend and "Fluxo vertical" in legend and not "Furo" in legend,
		"identificar a malha de base sem sugerir o diâmetro de furo do PT-SDV")
	app.pilot.prefer_pad = false
	check("M abre o mapa" in ui._panel_hint(),"rota para a comparação de malhas no teclado")
	app.pilot.prefer_pad = true
	check("R1 + Quadrado" in ui._panel_hint() and "Touchpad" in ui._panel_hint(),"rota para comparar no controle")
	app.pilot.prefer_pad = false
	check(p.point==Vector3.ZERO and p.axis==1 and p.width==.96 and p.name_=="Livre","mesma seção marcada")
	var row := b.snapshot()
	for key in ["elevation_rad","azimuth_rad","wind_x_ms","wind_y_ms","wind_z_ms","elapsed_s","gravity","rho",
			"pressure_pa","temperature_k","jet1_arm_m","jet1_nozzle_m2","jet1_n1","jet2_n1","jet2_fuel_kgs","thrust_n"]:
		check(row[key]==ref[key],"repetir inclusive transientes de motores e rajada "+key)
	check(row.projected_m2<ref.projected_m2,"área projetada menor com a passagem livre")
	_key(KEY_Z)
	check(ui.wide and not "M abre o mapa" in ui._panel_hint(),"vista ampla sem dica de painel")
	_key(KEY_M)
	await _settle()
	check(not ui.wide and ui.panel.group==6 and ui.cut!=null,"M sai da vista ampla e mostra o mapa")
	_key(KEY_P)
	await _settle()
	_validate("duas malhas OBJ")
	if not ui._delta: return
	var k := ui.cut.index(Slice.MID)
	check(ui._delta.mask[k]==Pair.NEW_AIR and ui._delta.opened>0 and ui._delta.closed==0,"só o painel atual tem passagem central")
	check(ui._delta.opened==19*5 and ui._delta.count==Slice.W*Slice.H-59*5 and
			_panel_edges(ui._delta.prior,false) and _panel_edges(ui.cut,true),"bordas regulares nos dois OBJ")
	await _capture("delta_paineis")
	if "--jet" in OS.get_cmdline_user_args():
		_key(KEY_B)
		await _settle()
		_validate("volume entre dois OBJ")
		check(ui._projected() and ui._delta.mask[k]==Pair.NEW_AIR and ui.cut.flow[k].y>0.,"vento calculado no furo do OBJ")
		check(ui._volume.aperture_faces.is_empty(),"sem impor vazão do PT-SDV ao OBJ")
		for level in Volume.DEPTH:
			check(_panel_edges(ui._pair.fixed.sections[level],false) and _panel_edges(ui._volume.sections[level],true),
				"limites do painel e passagem livre na camada "+str(level))
		print("PAINEIS v=",ui.cut.flow[k]," area=",ref.projected_m2," -> ",row.projected_m2)
		await _table("paineis")
		await _capture("delta_paineis_volume")
	ui._close_cut()
	await _panel("painel-integro",1)
	check(not ui._frozen_flow and ui.panel.probe.name_.is_empty(),"descartar comparação com unidade incorreta")
	ui.paused = false


func _jet_pair() -> void:
	ui._trainer()
	var b := ui.bench
	ui.select(1)
	b.set_drive(b.SINGLE_JET)
	b.throttle = 1.
	b.equilibrate()
	ui._tab(6)
	ui.panel.probe.place(b,-1)
	ui.mark_reference()
	for mode in [0,1]:
		if mode==0: b.throttle = .55
		else: b.set_drive(b.BARE)
		b.equilibrate()
		ui._open_cut()
		await _settle()
		_key(KEY_P)
		await _settle()
		_validate("bocal %d" % mode)
		if not ui._delta: return
		_key(KEY_B)
		await _settle()
		_validate("volume do jato %d" % mode)
		if not ui._delta: return
		check(ui._pair.fixed.grid.dx==ui._volume.grid.dx,"mesma grade para instalação diferente")
		if mode==0:
			await _table("turbojato")
			await _capture("delta_motor")
		else: check(ui._delta.opened>0,"espaço antes ocupado pelo motor")
		ui._close_cut()


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.pilot.pad = PAD
	app.set_physics_process(false)
	app.set_process(false)
	app.open_tunnel()
	ui = app.tunnel
	await _hole()
	if not failures: await _propeller()
	if not failures: await _glider_pair()
	if not failures: await _panel_pair()
	if not failures and "--jet" in OS.get_cmdline_user_args(): await _jet_pair()
	if not failures:
		ui._trainer()
		ui.select(5)
		ui.mark_reference()
		ui.bench.speed = 29.
		ui.bench.evaluate()
		ui._tab(6)
		_key(KEY_M)
		await _settle()
		_stick()
		await _settle()
		_key(KEY_P)
		check(ui._pair_task>=0,"solicitar a base em volume")
		_key(KEY_ESCAPE)
		_key(KEY_ESCAPE)
		check(not app.tunnel and not app._lab_jobs.is_empty(),"sair durante comparação de volumes")
		app._poll_lab_jobs(true)
		check(app._lab_jobs.is_empty(),"recolher o trabalho interrompido")
	app.queue_free()
	await process_frame
	print("COMPARE_FLOW checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))
