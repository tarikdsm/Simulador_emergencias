# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Exercita a tarefa em segundo plano, sua substituição e a exportação.
const Game := preload("res://main.gd")
const Lab := preload("res://ui/tunnel.gd")
const Slice := preload("res://sim/flow_slice.gd")
const Volume := preload("res://sim/flow_volume.gd")
const PAD := 7
var app: Game
var ui: Lab
var checks := 0
var failures := 0
var folder := ""
var capture := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--test" in args:
		quit(2)
		return
	folder = "res://../.cache/volume-%d" % OS.get_process_id()
	for opt in args:
		if opt.begins_with("--out="):
			folder = opt.trim_prefix("--out=")
			capture = DisplayServer.get_name()!="headless"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	_run.call_deferred()


func check(ok: bool,what: String) -> void:
	checks += 1
	if ok: return
	printerr("FAIL ",what)
	failures += 1


func _stick() -> void:
	var e := InputEventJoypadButton.new()
	e.device = PAD
	e.button_index = JOY_BUTTON_LEFT_STICK
	e.pressed = true
	app._input(e)


func _advance_layer() -> void:
	var e := InputEventJoypadMotion.new()
	e.device = PAD
	e.axis = JOY_AXIS_TRIGGER_RIGHT
	e.axis_value = .8
	app._input(e)
	e.axis_value = 0.
	app._input(e)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	app._input(e)


func _capture(label: String) -> void:
	if not capture: return
	for i in 3: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK,label)


func _wait() -> void:
	var deadline := Time.get_ticks_msec()+42000
	while (not ui.cut_ready or ui._volume_task>=0) and Time.get_ticks_msec()<deadline:
		app._process(1./60.)
		if not capture: OS.delay_msec(12)
		await process_frame
	check(ui.cut_ready and ui._volume_task<0,"terminar tarefa")
	for i in 2:
		app._process(1./60.)
		await process_frame


func _csv(s: Slice) -> void:
	check(ui.save_cut(folder),"salvar volume")
	check(not ui.save_cut(folder),"não duplicar a tarefa em andamento")
	ui._finish_cut_file(true)
	check(ui.message.begins_with("Corte CSV e volume VTI salvos"),"confirmar só a gravação concluída")
	check(FileAccess.file_exists(folder.path_join(ui.saved_at.get_basename()+".vti")),"arquivo VTK pareado")
	var f := FileAccess.open(folder.path_join(ui.saved_at),FileAccess.READ)
	if not f:
		check(false,"ler o CSV")
		return
	var header := f.get_csv_line()
	var expected := 0
	var local := not s.density.is_empty()
	var valid := header.size()==(32 if local else 31) and header[30]=="vz_inicial_ms"
	if local: valid = valid and header[-1]=="rho_local_kg_m3"
	var k := 0
	for j in Slice.H:
		for i in Slice.W:
			var row := f.get_csv_line()
			if row.size()!=header.size() or not valid:
				valid = false
				break
			if s.mask[k]:
				expected += 1
				var current := Vector3(row[7].to_float(),row[8].to_float(),row[9].to_float())
				var before := Vector3(row[28].to_float(),row[29].to_float(),row[30].to_float())
				valid = valid and current.distance_to(s.flow[k])<.0001 and before.distance_to(ui._volume.source.flow[k])<.0001
				if local: valid = valid and absf(row[-1].to_float()-s.density_at(k))<.000001
			else: valid = valid and row[7].is_empty()
			valid = valid and row[25].to_float()<.0001 and absf(row[27].to_float()-ui._volume.bore_target_m3s)<.00001
			k += 1
	check(valid and expected==s.samples and k==Slice.H*Slice.W and f.get_position()==f.get_length(),"canais e células do volume")
	f.close()


func _arrows() -> void:
	var s := ui.cut
	var points := ui._arrow_points()
	var valid := not points.is_empty() and points.size()%6==0
	for i in range(0,points.size()-5,6):
		var center := (points[i]+points[i+1])*.5
		var cell := Vector2i((center-Lab.MAP.position)/Lab.MAP_PIXEL)
		var k := s.index(cell)
		var v := s.flow[k]
		var flat := Vector2(v.dot(Slice.AXIS_H[s.plane]),-v.dot(Slice.AXIS_V[s.plane]))
		var shaft := points[i+1]-points[i]
		valid = valid and s.mask[k]!=0 and shaft.normalized().dot(flat.normalized())>.99999 and \
			points[i+1]==points[i+3] and points[i+1]==points[i+4]
	check(valid,"as setas seguem a máscara e a direção da camada atual")


func _rotor() -> void:
	ui.select(1)
	ui._tab(3)
	var b := ui.bench
	b.speed = 54.
	b.throttle = .68
	b.altitude = 0.
	b.incidence = 0.
	b.azimuth = 0.
	b.equilibrate()
	_key(KEY_F2)
	var probe := ui.panel.probe
	check(ui.panel.group==6 and probe.name_=="Hélice","sonda do motor a pistão")
	_key(KEY_F2)
	ui._activate({"id":&"tuning"})
	ui._set_value(1,1.68)
	check(absf(probe.point.x+.35*1.68)<1.e-6,"sonda acompanha o diâmetro")
	ui._activate({"id":&"factory"})
	check(absf(probe.point.x+.35*b.f.rotor.diameter)<1.e-6 and
		absf(probe.width-1.2*b.f.rotor.diameter)<1.e-6,"posição após restaurar o motor")
	ui._activate({"id":&"tuning"})
	for mode in ["helice","molinete","estatico","cauda"]:
		b.ignition = mode!="molinete"
		b.speed = 0. if mode=="estatico" else 54.
		b.azimuth = PI if mode=="cauda" else 0.
		b.equilibrate()
		app._process(.016)
		await _capture("motor_"+mode)
		_key(KEY_F2)
		app._process(.016)
		await _capture("sonda_"+mode)
		check(probe.name_=="Hélice" and probe.visible[probe.HALF] and probe.speed>0.,"seção da hélice")
		var current := b.snapshot()
		_key(KEY_M)
		await _wait()
		var source := ui.cut
		var k := source.index(Slice.MID)
		check(source.plane==1 and ui.cut_metric==1 and probe.velocity==source.flow[k],"frontal XY e velocidade vertical")
		await _capture("mapa_"+mode)
		_key(KEY_B)
		await _wait()
		check(ui._projected(),"grade da hélice em "+mode)
		if ui._projected():
			var job := ui._volume
			var g := job.grid
			var hits := 0
			var segments := 0
			var sign_ok := true
			for i in job.lines.paths.size():
				if job.lines.kinds[i]!=Slice.Field.WAKE: continue
				var line := job.lines.paths[i]
				for j in range(1,line.size()):
					var old := Vector3(line[j-1].x,line[j-1].y,line[j-1].z)
					var new := Vector3(line[j].x,line[j].y,line[j].z)
					if not source.field.guide._first(old,new,source.field._hole).is_empty(): hits += 1
					segments += 1
			var xy := Slice.MID+Vector2i(28,0)
			var difference := source.flow[k].y-source.flow[source.index(xy)].y
			var result := ui.cut.flow[k].y-ui.cut.flow[source.index(xy)].y
			sign_ok = signf(difference)==signf(b.f._aero.blade_torque) and signf(result)==signf(difference)
			print("ROTOR ",mode," ΔVy_inicial=",difference," final=",result," it=",g.iterations,
				" erro=",g.residual/g.reference," fitas=",job.lines.disk_lines," segmentos=",segments," bloqueios=",hits)
			check(sign_ok,"sentido de giro a 70% do raio em "+mode)
			check(g.residual<g.reference*.0001 and g.blocked>0,"massa e capô em "+mode)
			check(job.lines.disk_lines==12 and segments>140 and hits==0,"trajetórias pelo disco em "+mode)
			_arrows()
			await _capture("volume_"+mode)
			_key(KEY_Z)
			app._process(.016)
			check(ui.spatial!=null and ui.stage.yaw< -2.,"vista do nariz")
			await _capture("espacial_"+mode)
			_key(KEY_F)
			await _capture("linhas_"+mode)
			_key(KEY_ESCAPE)
			if mode in ["helice","molinete"]:
				_csv(ui.cut)
				print("CORTE ",mode," ",ui.saved_at)
		check(current==b.snapshot(),"análise passiva da hélice")
		ui._close_cut()
		_key(KEY_F2)


func _jet() -> void:
	ui.select(1)
	ui._tab(3)
	var b := ui.bench
	b.set_drive(b.SINGLE_JET)
	b.throttle = 1.
	b.equilibrate()
	ui._tab(6)
	ui.panel.probe.place(b,-1)
	ui._probe_sample()
	ui.panel.rebuild()
	ui._open_cut(0)
	await _wait()
	ui._volume_action()
	await _wait()
	check(ui._projected() and ui._volume.ports.size()==1,"jato sob o avião")
	if ui._projected():
		var jet := b.jets[0]
		check(ui._port_info().begins_with("Saída") and ui._volume.ports[0].resolved,"vazão visível na saída")
		check(absf(ui._volume.ports[0].measured_kg_s-jet.air_kg_s-jet.fuel_kg_s)<.000001,"vazão do bocal")
		check(ui._volume.lines.kinds.count(Slice.Field.WAKE)==9,"linhas na saída da turbina")
		_arrows()
		await _capture("volume_jato")
		_key(KEY_Z)
		app._process(.016)
		check(ui.spatial!=null and ui.stage.pitch<0.,"vista inferior do motor")
		await _capture("espacial_jato")
		_key(KEY_F)
		await _capture("linhas_jato")
		_key(KEY_ESCAPE)
		_csv(ui.cut)
	ui._close_cut()
	ui.panel.probe.place(b,-2)
	ui._probe_sample()
	ui.panel.rebuild()
	ui._open_cut(0)
	await _wait()
	ui._volume_action()
	await _wait()
	check(ui._projected() and ui._volume.ports.size()==1,"admissão sob o avião")
	if ui._projected():
		var jet := b.jets[0]
		check(ui._port_info().begins_with("Admissão") and ui._volume.ports[0].resolved,"vazão na entrada")
		check(absf(ui._volume.ports[0].measured_kg_s-jet.air_kg_s)<.000001,"entrada sem combustível")
		check(not ui._volume.lines.kinds.has(Slice.Field.WAKE),"sem esteira quente na admissão")
		await _capture("volume_admissao")
		_key(KEY_Z)
		app._process(.016)
		await _capture("espacial_admissao")
		_key(KEY_ESCAPE)
		_csv(ui.cut)
		await _reopen_during_save()
	ui._close_cut()


func _reopen_during_save() -> void:
	check(ui.save_cut(folder),"iniciar exportação antes de sair")
	var request := ui._save_request
	if not request: return
	check(ui.message.begins_with("Exportando"),"não antecipar a confirmação")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	check(not app.tunnel and app._lab_jobs.size()==1,"sair sem descartar a gravação")
	app.open_tunnel()
	ui = app.tunnel
	var deadline := Time.get_ticks_msec()+8000
	while not app._lab_jobs.is_empty() and Time.get_ticks_msec()<deadline:
		app._process(1./60.)
		if not capture: OS.delay_msec(10)
		await process_frame
	check(app._lab_jobs.is_empty() and request.error.is_empty(),"terminar no ensaio anterior")
	check(FileAccess.file_exists(folder.path_join(request.filename)) and
		FileAccess.file_exists(folder.path_join(request.vtk)),"concluir o par CSV e VTI")
	check(ui.saved_at.is_empty() and ui.export_path.is_empty() and
		ui.message!=Lab.export_notice(request),"não confirmar dados do ensaio anterior")


func _shutdown_during_save() -> void:
	ui.select(5)
	ui._tab(6)
	_key(KEY_M)
	await _wait()
	check(ui.save_cut(folder),"gravar corte ao encerrar")
	var request := ui._save_request
	if not request: return
	_key(KEY_B)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	check(not app.tunnel and app._lab_jobs.size()==2,"cancelar cálculo e manter a escrita")
	app.queue_free()
	await process_frame
	await process_frame
	var path := folder.path_join(request.filename)
	check(not request.filename.is_empty() and FileAccess.file_exists(path) and
		not FileAccess.file_exists(path+".tmp"),"publicar CSV antes de encerrar")


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.pilot.pad = PAD
	app.set_physics_process(false)
	app.set_process(false)
	app.open_tunnel()
	ui = app.tunnel
	if "--rotor" in OS.get_cmdline_user_args():
		await _rotor()
		app.queue_free()
		await process_frame
		print("VOLUME_PLAY checks=%d failures=%d" % [checks,failures])
		quit(int(failures!=0))
		return
	ui.select(5)
	ui._tab(6)
	var t := ui.bench
	var snapshot := t.snapshot()
	_key(KEY_M)
	await _wait()
	_key(KEY_B)
	check(ui._volume_task>=0 and not ui._projected(),"iniciar sem travar o corte")
	_key(KEY_B)
	await _wait()
	check(not ui._volume and snapshot==t.snapshot(),"cancelamento")
	_stick()
	ui._open_cut(1)
	await _wait()
	check(not ui._volume and ui.cut.plane==1,"não montar resultado antigo")
	for plane in 3:
		if plane==2:
			ui._close_cut()
			t.incidence = deg_to_rad(-18.)
			t.evaluate()
			snapshot = t.snapshot()
		ui._open_cut(plane)
		await _wait()
		var initial := ui.cut
		var stamp := Time.get_ticks_msec()
		_stick()
		if plane==0: await _capture("calculo")
		await _wait()
		check(ui._projected() and ui.cut!=initial,"projeção pronta")
		if not ui._projected():
			printerr("FAIL ",ui.message)
			break
		var job := ui._volume
		var g := job.grid
		var raw := initial.flow.duplicate()
		var k := ui.cut.index(Slice.MID)
		print("VOLUME plane=",plane," ms=",Time.get_ticks_msec()-stamp," iters=",g.iterations,
			" walls=",job.walls," before=",g.initial/g.reference," after=",g.residual/g.reference,
			" total=",g.flux_error," Q=",job.bore_measured_m3s," center=",ui.cut.flow[k])
		check(not job.aperture_faces.is_empty() and absf(job.bore_measured_m3s-signf(t.f.hole_delta_pa)*t.f.hole_flow_m3s)<1.e-5,"vazão total imposta")
		check(job.walls>100 and g.blocked>0 and g.residual<g.reference*.0001 and absf(g.flux_error)<.001,"paredes e resíduo")
		check(g.cell.size()>118825 and initial.mask==ui.cut.mask,"mesma posição do perfil")
		check(ui.cut.flow[k].y*t.incidence>0. and ui.cut.position(48,24)==t.bore_center,"centro e sentido do jato")
		await _capture("volume"+str(plane))
		if plane==0: _csv(ui.cut)
		var limits := job.bounds(0)
		_arrows()
		_advance_layer()
		_arrows()
		check(ui._depth==13 and ui._projected() and ui._volume_task<0,"acessar a próxima camada")
		var expected: Vector3 = initial.center+Slice.NORMAL[plane]*initial.step*2.
		check(ui.cut.center.is_equal_approx(expected),"posição da camada")
		_key(KEY_B)
		check(not ui._projected() and ui.cut.center.is_equal_approx(expected) and job.bounds(0)==limits,"comparação na mesma escala")
		_arrows()
		_key(KEY_Z)
		check(ui.spatial and ui._projected() and ui._initial_before and ui._volume==job,
			"projeção em 3D reutiliza o volume sem misturar plano inicial e linhas projetadas")
		_key(KEY_E)
		_key(KEY_ESCAPE)
		check(not ui.spatial and not ui._projected() and ui.cut==job.bases[14] and ui._volume_task<0,
			"retorno ao campo inicial na nova camada sem recalcular")
		_key(KEY_Q)
		_key(KEY_B)
		_key(KEY_Q)
		check(ui.cut==job.result,"voltar à referência")
		for d in Volume.DEPTH:
			ui._move_depth(d-ui._depth)
			var c: Vector3 = initial.center+Slice.NORMAL[plane]*(d-12.)*initial.step*2.
			check(ui._projected() and ui.cut.center.is_equal_approx(c) and ui.cut.samples==job.sections[d].samples,"conferir camada")
		ui._move_depth(-12)
		var view := [ui.stage.yaw,ui.stage.pitch,ui.stage.distance,ui.stage.target,ui.stage.view,ui.stage.trails.active,ui.stage.vector_mode]
		var passes := 0
		var blocked := 0
		var total := 0
		for i in job.lines.paths.size():
			var line := job.lines.paths[i]
			if job.lines.kinds[i]==Slice.Field.LEAK: passes += 1
			for j in range(1,line.size()):
				var p := Vector3(line[j-1].x,line[j-1].y,line[j-1].z)
				var q := Vector3(line[j].x,line[j].y,line[j].z)
				if not initial.field.guide._first(p,q,initial.field._hole).is_empty(): blocked += 1
				total += 1
		print("STREAMLINES plane=",plane," bore=",passes," segments=",total," blocked=",blocked)
		check(passes==9 and blocked==0 and total>500,"linhas de corrente do volume")
		_key(KEY_Z)
		app._process(.016)
		check(ui.spatial!=null and ui.wide and ui.spatial.section.position.is_equal_approx(initial.center),"corte em 3D")
		await _capture("espacial"+str(plane))
		_key(KEY_E)
		check(ui.spatial.section.position.is_equal_approx(expected),"trocar profundidade em 3D")
		_key(KEY_F)
		check(not ui.spatial.section.visible,"linhas sem textura")
		if plane==0: await _capture("linhas")
		_key(KEY_SPACE)
		_key(KEY_F)
		check(not ui.spatial.filaments.visible and ui.spatial.section.visible,"ver só o corte")
		_key(KEY_Q)
		_key(KEY_ESCAPE)
		check(not ui.spatial and not ui.wide and ui.cut==job.result,"voltar ao corte")
		check(view==[ui.stage.yaw,ui.stage.pitch,ui.stage.distance,ui.stage.target,ui.stage.view,ui.stage.trails.active,ui.stage.vector_mode],"restaurar câmera e exibição")
		_key(KEY_B)
		check(not ui._projected() and ui.cut==initial and ui.cut.flow==raw,"comparar sem recalcular")
		_key(KEY_B)
		check(ui._volume_task<0 and ui.cut==job.result,"segunda leitura imediata")
		for i in 5: app._physics_process(1./120.)
		check(snapshot==t.snapshot(),"estado do suporte congelado")
	ui._close_cut()
	ui.select(5)
	t.set_hole(.03)
	t.evaluate()
	ui._tab(6)
	ui.panel.probe.place(t)
	ui._open_cut()
	await _wait()
	_stick()
	await _wait()
	check(ui._projected(),"projetar a abertura de três centímetros")
	if ui._projected():
		var small := ui._volume
		var mid := ui.cut.index(Slice.MID)
		check(small.aperture_faces.size()==13 and small.grid.dx.x==small.grid.dx.z,"grade local do furo pequeno")
		check(absf(small.bore_measured_m3s-t.f.hole_flow_m3s)<.000001,"vazão na passagem de 30 mm")
		var ideal := small.bore_target_m3s/(PI*.015*.015)
		check(absf(ui.cut.flow[mid].y/ideal-1.)<.002,"velocidade central na passagem pequena")
		check(small.lines.kinds.count(Slice.Field.LEAK)==9,"linhas da abertura pequena")
		_csv(ui.cut)
		await _capture("abertura30mm")
	ui._close_cut()
	ui._open_cut()
	await _wait()
	_stick()
	_key(KEY_ESCAPE)
	check(not ui.cut,"fechar durante o cálculo")
	await _rotor()
	await _jet()
	await _shutdown_during_save()
	print("VOLUME_PLAY checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))
