# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Entrada e saída via eventos reais, sem ler ou gravar o perfil do usuário.
const Game := preload("res://main.gd")
const Lab := preload("res://ui/tunnel.gd")
const T := preload("res://sim/tunnel.gd")
const PAD := 7
const DT := 1./120.
var app: Game
var ui: Lab
var checks := 0
var failures := 0


func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _button(id: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = PAD
	e.button_index = id
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(id: JoyButton) -> void:
	_button(id,true)
	_button(id,false)


func _key(id: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = id
		e.physical_keycode = id
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _mouse(pos: Vector2,id := MOUSE_BUTTON_LEFT,down := true,twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos + ui.offset()
	e.button_index = id
	e.pressed = down
	e.double_click = twice
	app._input(e)


func _click(pos: Vector2,twice := false) -> void:
	_mouse(pos,MOUSE_BUTTON_LEFT,true,twice)
	_mouse(pos,MOUSE_BUTTON_LEFT,false)


func _render() -> void:
	app._process(1./60.)
	await process_frame
	await process_frame


func _button_area(key: String) -> Rect2:
	for h in ui.hits:
		if h.key==key: return h.rect
	return Rect2()


func check_panel_contrast() -> void:
	var white := Color.WHITE
	# Relação de luminância relativa em sRGB. Estimar a composição
	# transparente também sobre branco, como na asa vista de perto.
	var pairs := [[Lab.PAPER,Lab.CHIP],[Lab.PAPER,Lab.RULE],[Lab.DIM,Lab.INK],
		[Lab.DIM,Lab.CHIP],[Lab.DIM,Lab.BLUE],[Lab.INK,Lab.GOLD],[Lab.INK,Lab.MINT],
		[Lab.INK,Lab.Stage.DRAG],[Lab.GOLD,Lab.CHIP],[Lab.MINT,Lab.BLUE],
		[Lab.DIM,white.lerp(Lab.DEEP,.78)],[Lab.DIM,white.lerp(Lab.DEEP,.82)],
		[Lab.Stage.DRAG,white.lerp(Lab.DEEP,.94)],[Lab.PAPER,white.lerp(Lab.DEEP,.9)]]
	for pair in pairs:
		var a: float = pair[0].srgb_to_linear().get_luminance()+.05
		var b: float = pair[1].srgb_to_linear().get_luminance()+.05
		_check(maxf(a,b)/minf(a,b)>=4.5,"contraste do texto "+str(pair))


func check_display_tools() -> void:
	var s := ui.stage
	var cursor := ui.panel.cursor
	var initial := ui.bench.snapshot()
	_tap(JOY_BUTTON_DPAD_UP)
	_check(ui.tool_focus==0 and ui.panel.cursor==cursor,"subir além da primeira linha oferece a escala")
	_tap(JOY_BUTTON_A)
	_check(s.proportional,"escala linear pelo controle")
	for i in 7: _tap(JOY_BUTTON_A)
	_check(not s.proportional and s.factor==1.,"restaurar escala inicial")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	_check(not s.show_labels,"ocultar rótulos")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	_check(not s.draw_grid and s.show_labels,"ocultar piso")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	_check(ui.speed_index==1 and s.draw_grid,"trocar o ritmo do ensaio")
	for i in 3: _tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	_check(ui.speed_index==0 and ui.tool_focus<0 and ui.panel.cursor==cursor and ui==app.tunnel,
		"Círculo devolve a seleção sem sair do túnel")
	ui.panel.cursor = ui.panel.items.size()-1
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_LEFT)
	_check(ui.tool_focus==3,"descer da última linha e voltar até o ritmo")
	_tap(JOY_BUTTON_DPAD_UP)
	_check(ui.tool_focus<0 and ui.panel.cursor==ui.panel.items.size()-1,"retorno à última linha")
	ui.panel.cursor = cursor
	_tap(JOY_BUTTON_DPAD_UP)
	_key(KEY_H)
	_check(ui.tool_focus<0 and not s.show_labels and initial==ui.bench.snapshot(),"troca de dispositivo preserva o ensaio")
	_key(KEY_H)


func check_panel_modes() -> void:
	check_panel_contrast()
	var b := ui.bench
	var state := b.snapshot()
	var normal := ui.vp.size
	var stage := ui.stage
	var view := stage.view
	var group := ui.panel.group
	var cursor := ui.panel.cursor
	_check(not ui.wide and not ui.details and not _button_area("scale").has_area(),"começa com leituras da aba")
	for key in ["wide","details","reference","scan","vector","flow","camera","reset","probe","series"]:
		_check(_button_area(key).has_area(),"ação no resumo "+key)
	_button(JOY_BUTTON_LEFT_SHOULDER,true)
	_tap(JOY_BUTTON_Y)
	_button(JOY_BUTTON_LEFT_SHOULDER,false)
	await _render()
	_check(ui.details and stage.view==view and ui.panel.group==group,"L1 + Triângulo só alterna detalhes")
	for key in ["scale","labels","grid","rate"]:
		_check(_button_area(key).has_area(),"ação em detalhes "+key)
	check_display_tools()
	_button(JOY_BUTTON_RIGHT_SHOULDER,true)
	_tap(JOY_BUTTON_Y)
	_button(JOY_BUTTON_RIGHT_SHOULDER,false)
	await _render()
	_check(ui.wide and ui.details and ui.hits.size()==1 and _button_area("wide").has_area(),"sem áreas de clique ocultas")
	_check(ui.vp.size.x>normal.x and ui.vp.size.y>normal.y and ui.camera_rect().size==ui.size,"vista ampla usa a janela")
	_check(ui._project(stage.target).distance_to(ui.camera_rect().get_center())<1.,"alvo ainda centralizado")
	_click(Vector2(205.,348.))
	_check(ui.wide and b.snapshot()==state,"trilho recolhido não recebe cliques")
	_tap(JOY_BUTTON_START)
	_check(ui.paused and ui.wide,"pausa sem sair da vista ampla")
	_key(KEY_SPACE)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(not ui.paused and not ui.wide and ui.details and ui.vp.size==normal and b.snapshot()==state,
		"primeiro toque reabre os painéis e restaura o tamanho")
	_key(KEY_I)
	await _render()
	_check(not ui.details and not _button_area("grid").has_area(),"I recolhe a faixa extra")
	_tap(JOY_BUTTON_DPAD_UP)
	_check(ui.panel.cursor==ui.panel.items.size()-1 and ui.tool_focus<0,"resumo mantém o ciclo das linhas")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_click(_button_area("wide").get_center())
	await _render()
	_check(ui.wide and ui._held==Vector2i.ZERO,"vista ampla pelo mouse")
	_click(_button_area("wide").get_center())
	_check(not ui.wide,"reabrir pelo mouse")
	for key in [KEY_ENTER,KEY_TAB,KEY_ESCAPE,KEY_RIGHT,KEY_Z]:
		_key(KEY_Z)
		_key(key)
		_check(not ui.wide and not ui._entry and ui==app.tunnel and b.snapshot()==state,"reabrir por tecla %d" % key)
	for button in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_DPAD_DOWN]:
		_key(KEY_Z)
		_tap(button)
		_check(not ui.wide and ui.panel.group==group and ui.panel.cursor==cursor and b.snapshot()==state,
			"reabrir pelo controle %d" % button)
	_key(KEY_Z)
	var arrow := InputEventKey.new()
	arrow.keycode = KEY_RIGHT
	arrow.pressed = true
	ui.handle(arrow)
	arrow.echo = true
	ui.handle(arrow)
	arrow.pressed = false
	ui.handle(arrow)
	_check(not ui.wide and b.snapshot()==state,"tecla mantida ao reabrir não altera um controle oculto")
	_key(KEY_Z)
	_key(KEY_F1)
	await _render()
	_check(ui.manual and not ui.wide and ui.hits.size()==1 and _button_area("dismiss").has_area(),"ajuda isolada")
	_key(KEY_ESCAPE)
	_key(KEY_Z)
	_key(KEY_P)
	for i in 5: app._process(1./60.)
	await _render()
	_check(ui.scan_done and ui.reference.is_empty() and not _button_area("wide").has_area(),"análise sem colunas de comparação")
	_key(KEY_ESCAPE)
	_check(stage.view==view and ui.panel.group==group and b.snapshot()==state,"painéis não alteram o ensaio")
	ui._prepare_import("res://WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW.obj")
	var label := ui._mount_name()
	_check(label.ends_with(".obj") and Lab.SEMI.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x<=336.,
		"nome largo preserva extensão sem cortar o texto")
	ui._tab(group)
	await _render()


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.pilot.pad = PAD
	var was_disabled := root.disable_3d
	var home := app.menu.HOME.find("Teste de vento")
	for i in home: _tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	ui = app.tunnel
	_check(ui!=null and not app.menu.visible and app.menu.screen=="tunnel","menu")
	_check(root.disable_3d and not ui.vp.disable_3d and ui.stage.get_world_3d()!=app.get_world_3d(),"cena isolada")
	var b := ui.bench
	var start := app.sortie.f.position
	for i in 120: app._physics_process(DT)
	await _render()
	_check(is_equal_approx(b.elapsed,1.) and app.sortie.f.position==start,"relógio isolado")
	await check_panel_modes()
	_tap(JOY_BUTTON_START)
	for i in 120: app._physics_process(DT)
	_check(is_equal_approx(b.elapsed,1.),"pausa")
	_tap(JOY_BUTTON_START)
	_key(KEY_T)
	for i in 120: app._physics_process(DT)
	_check(is_equal_approx(b.elapsed,1.5),"meia velocidade")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(b.speed==54.5,"ajuste de vento")
	_button(JOY_BUTTON_LEFT_SHOULDER,true)
	ui.tick(.10)
	_check(not ui._shoulder_hint(),"um toque curto de aba não troca a dica")
	ui.tick(.10)
	_check(ui._shoulder_hint() and "L1 + Cruz   Marcar base" in ui._hint() and "L1 + Quadrado" in ui._hint()
		and "L1 + Triângulo" in ui._hint(),"segurar L1 apresenta as combinações sem trocar de aba")
	_tap(JOY_BUTTON_A)
	_button(JOY_BUTTON_LEFT_SHOULDER,false)
	_check(ui.panel.group==0 and ui.reference.speed==b.wind.length() and is_equal_approx(ui.reference.speed,54.5),
		"L1 + Cruz mantém a aba ao marcar")
	_button(JOY_BUTTON_RIGHT_SHOULDER,true)
	ui.tick(.20)
	var notice_left := ui.message_s
	ui.tick(.05)
	_check(ui._shoulder_hint() and "R1 + Cruz" in ui._hint() and "R1 + Quadrado" in ui._hint() and
		"R1 + Triângulo" in ui._hint() and ui.message_s==notice_left and notice_left>0.,
		"segurar R1 conserva o aviso até soltar e identifica análise, mapa e vista ampla")
	_tap(JOY_BUTTON_A)
	_button(JOY_BUTTON_RIGHT_SHOULDER,false)
	_check(ui.panel.group==0 and ui.scan!=null,"R1 + Cruz mantém a aba ao analisar")
	_check(not ui._shoulder_hint() and ui.message_s<=0.,"análise fecha o lembrete da base")
	_tap(JOY_BUTTON_B)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	var s := ui.stage
	await _render()
	_check(ui.panel.group==2 and b.rudder>0. and b.elevator>0. and b.aileron>0. and b.flap_angle>0.,"quatro comandos")
	for part in ["elevator","rudder","aileron_l","aileron_r","flaps"]:
		_check(not s.plane.parts[part].transform.is_equal_approx(s.plane.rest[part]),part)
	_tap(JOY_BUTTON_Y)
	_check(s.view==1,"câmera")
	_tap(JOY_BUTTON_RIGHT_STICK)
	_tap(JOY_BUTTON_X)
	_check(s.view==0 and s.vector_mode==1,"vetores")
	_tap(JOY_BUTTON_LEFT_STICK)
	_check(s.trails.active and s.trails.dense,"densidade")
	_tap(JOY_BUTTON_BACK)
	_check(ui.scenario==2 and b.flap_angle>.52,"preset de pouso")
	_key(KEY_2)
	_key(KEY_B)
	_key(KEY_6)
	await _render()
	_check(b.bore_diameter>.49 and s.view==4 and b.f.hole_flow_m3s>0.,"preset de avaria")
	await check_beam_stations()
	_key(KEY_F2)
	await _render()
	var probe := ui.panel.probe
	_check(probe.name_=="Abertura" and probe.point==b.bore_center and ui.panel.group==6,"sonda no furo")
	_key(KEY_Z)
	await _render()
	var aim := ui._project(probe.point)
	_mouse(aim)
	_check(ui.wide and ui._drag=="probe" and aim.distance_to(ui.camera_rect().get_center())<1.,"mira 3D na vista ampla")
	_mouse(aim,MOUSE_BUTTON_LEFT,false)
	_key(KEY_Z)
	await _render()
	_check(not ui.wide and ui.panel.group==6 and probe.point==b.bore_center,"sonda preservada ao reabrir")
	for axis in 3:
		probe.axis = axis
		ui._probe_sample()
		_check(probe.available and probe.visible[probe.HALF] and probe.velocity.y>0.,"vazão nos três eixos")
		_check(absf(probe.speed*PI*.25*b.bore_diameter*b.bore_diameter-b.f.hole_flow_m3s)<1.e-4,"sonda e vazão")
	_check(ui.save_profile("res://../.cache/ensaios"),"perfil salvo")
	var profile := FileAccess.open("res://../.cache/ensaios".path_join(ui.saved_at),FileAccess.READ)
	if profile:
		var columns := profile.get_csv_line()
		for i in probe.COUNT:
			var data := profile.get_csv_line()
			_check(data.size()==columns.size() and data[0].to_int()==i and bool(data[1].to_int())==bool(probe.visible[i]),"perfil da sonda")
			if i==probe.HALF: _check(absf(data[columns.find("q_local_pa")].to_float()-probe.pressure)<.01,"pressão local em Pa")
		profile.close()
	else: _check(false,"CSV da sonda")
	await check_cut()
	_key(KEY_F2)
	_check(ui.panel.group==4,"retorno à aba da avaria")
	_key(KEY_C)
	_check(s.view==5,"avesso")
	_key(KEY_P)
	var frozen := b.elapsed
	for i in 5:
		app._physics_process(DT)
		app._process(DT)
	_check(ui.scan_done and b.elapsed==frozen and not ui.reference.is_empty(),"medição e referência")
	_key(KEY_DOWN)
	_check(ui.chart==1,"gráfico")
	var folder := "res://../.cache/ensaios"
	_check(ui.save_csv(folder),"exportação")
	var f := FileAccess.open(folder.path_join(ui.saved_at),FileAccess.READ)
	if f:
		var header := f.get_csv_line()
		var fields := header.size()
		_check(header.has("jet2_n") and header.has("cl") and header.has("flow_m3s"),"colunas em SI")
		_check(f.get_csv_line()[0]=="base","salva referência")
		var row := f.get_csv_line()
		_check(row[0]=="atual" and absf(row[header.find("lift_n")].to_float()-b.lift)<1.e-4,"medição atual")
		for i in 81:
			row = f.get_csv_line()
			_check(row[0]=="varredura" and row.size()==fields,"amostra CSV %d" % i)
		for i in 81:
			row = f.get_csv_line()
			_check(row[0]=="varredura_base" and row.size()==fields and absf(row[header.find("speed")].to_float()-54.)<1.e-4,
				"base preservada no CSV %d" % i)
		f.close()
	else: _check(false,"arquivo CSV")
	_key(KEY_ESCAPE)
	_check(not ui.scan and app.tunnel!=null,"volta da análise")
	var point := b.snapshot()
	ui._activate(ui.panel.items[5])
	_check(ui.scan!=null and ui.reference.hole_d==0. and ui.reference.rpm==b.f.rpm and ui.reference.speed==point.speed and point==b.snapshot(),"base com asa íntegra")
	for i in 5: app._process(DT)
	_check(ui.scan_done and ui._same_axes() and ui.reference_scan.samples.size()==81 and ui.reference_scan.samples[40].cl>ui.scan.samples[40].cl,
		"polares sobrepostas da asa íntegra e perfurada")
	_key(KEY_ESCAPE)
	_key(KEY_F1)
	_check(ui.manual,"ajuda")
	_tap(JOY_BUTTON_B)
	await _render()
	_check(not ui.manual and not ui.hits.is_empty(),"cliques do painel")
	check_series()
	check_probe_stations()
	check_component_display()
	ui.select(5)
	await _render()
	_click(Vector2(90,150))
	await _render()
	_click(Vector2(202,348))
	_check(b.speed==50.,"trilho")
	_click(Vector2(309,318),true)
	if ui._entry: ui._submit("37,25")
	_check(b.speed==37.25,"campo numérico decimal")
	_key(KEY_ENTER)
	_check(ui._entry!=null,"Enter inicia edição sem confirmar")
	if ui._entry:
		ui._entry.text = "48,3"
		_key(KEY_ESCAPE)
	_check(ui._entry==null and app.tunnel!=null and b.speed==37.25,"Esc só cancela a edição")
	_key(KEY_ENTER)
	if ui._entry:
		ui._entry.text = "36.5"
		_key(KEY_ENTER)
	_check(ui._entry==null and b.speed==36.5,"confirmação de número pelo teclado")
	await _render()
	var height_track := Vector2(205.,Lab.TOP+5.*ui._row_step()+51.)
	_mouse(height_track)
	_check(ui._drag=="slider" and ui._drag_row==5 and ui.panel.items[5].id==&"height","início do arraste de altura")
	_key(KEY_TAB)
	_check(ui._drag=="" and ui.hits.is_empty(),"troca de aba cancela arraste")
	_mouse(height_track,MOUSE_BUTTON_LEFT,false)
	_button(JOY_BUTTON_DPAD_DOWN,true)
	root.focus_exited.emit()
	var before := ui.panel.cursor
	ui.tick(.5)
	_check(ui.panel.cursor==before and ui._held==Vector2i.ZERO,"perda de foco encerra repetição")
	_button(JOY_BUTTON_DPAD_DOWN,false)
	ui._tab(3)
	ui._activate(ui.panel.items[-2])
	_check(ui.panel.thermal,"bancada do cofre")
	ui._activate(ui.panel.items[4])
	_check(b.rupture_s>=0.,"ensaio de ruptura")
	ui._activate(ui.panel.items[5])
	_check(b.rupture_s<0. and b.f.exhaust_k==b.temperature,"motor frio")
	ui._activate(ui.panel.items[6])
	_check(not ui.panel.thermal,"volta à propulsão")
	ui._activate(ui.panel.items[-1])
	ui._set_value(1,1.8)
	_check(ui.panel.tuning and b.f.rotor.diameter==1.8,"diâmetro da hélice")
	ui._activate(ui.panel.items[-1])
	ui._activate(ui.panel.items[0],2)
	ui._activate(ui.panel.items[-1])
	ui._activate(ui.panel.items[0])
	ui._set_value(4,14.)
	_check(b.jets[0].axis.y==0. and b.jets[1].axis.y>.2,"inclinação do segundo jato")
	ui._activate(ui.panel.items[-1])
	ui._activate(ui.panel.items[-2])
	_check(ui.panel.positioning and ui.panel.jet_id==1,"abrir localização do motor D")
	ui._set_value(2,.45)
	ui._set_value(3,-1.1)
	ui._set_value(1,2.45)
	ui._set_value(4,-16.)
	_check(b.jets[1].arm.is_equal_approx(Vector3(2.45,.45,-1.1)) and b.jets[1].axis.x<-.2 and b.jets[1].axis.y>.2,"posicionar e orientar")
	ui._set_value(5,3.1)
	_check(is_equal_approx(b.jets[0].arm.x,-3.1) and is_equal_approx(b.jets[1].arm.x,3.1) and is_equal_approx(b.jets[1].arm.y,.45),"repor braço simétrico")
	ui._activate(ui.panel.items[-1])
	var distance := s.distance
	_mouse(Vector2(963,551),MOUSE_BUTTON_WHEEL_UP)
	_check(s.distance<distance,"zoom")
	_mouse(Vector2(962,564))
	var yaw := s.yaw
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(1004,585)+ui.offset()
	motion.relative = Vector2(42,21)
	app._input(motion)
	_mouse(Vector2(1004,585),MOUSE_BUTTON_LEFT,false)
	_check(s.yaw!=yaw,"órbita")
	_check(ui.moving_s>0. and s.show_labels,"rótulos recolhidos sem alterar a preferência")
	ui.tick(.5)
	_check(ui.moving_s==0. and s.show_labels,"rótulos retornam em repouso")
	await _render()
	_click(Vector2(206,150))
	await _render()
	ui._set_value(5,5.)
	ui._set_value(2,780.)
	ui._activate(ui.panel.items[6])
	_check(app.sortie.free_air.g==5. and app.sortie.free_air.p==78000.,"aplicar referência")
	_key(KEY_1)
	_check(b.gravity>9. and app.sortie.free_air.g==5.,"perfil aplicado independente do painel")
	ui._tab(5)
	ui._activate(ui.panel.items[0])
	await _render()
	_check(b.generic!=null and b.drive==T.BARE and absf(b.balance)<3. and s.model.visible and not s.plane.visible,"paraquedas")
	for i in 3: _key(KEY_V)
	await _render()
	_check(s.vector_mode==0 and not ui._station_panel() and s.wing_loads.is_empty(),"modelo sem asa omite a distribuição")
	var original := b.generic
	_check(not ui.import_glb("res://project.godot") and b.generic==original,"falha sem troca")
	ui._drop(PackedStringArray(["res://art/plane/visitante.glb"]))
	_check(ui.panel.kind==2 and b.generic!=original,"GLB local")
	check_axes()
	await check_glider()
	await check_cad_read()
	ui._tab(3)
	ui._activate(ui.panel.items[0])
	_check(b.drive==T.SINGLE_JET,"motor na malha")
	_key(KEY_6)
	_check(not b.generic and b.drive==T.PISTON and b.bore_diameter>.49,"volta ao PT-SDV")
	_key(KEY_ESCAPE)
	_check(not app.tunnel and app.menu.visible and app.menu.cursor==home and root.disable_3d==was_disabled,"volta ao menu")
	app.depart(0)
	_check(app.sortie.f.gravity==5. and app.sortie.f.air_profile.p==78000.,"voo livre modificado")
	app.depart(3)
	_check(app.sortie.f.gravity>9. and app.sortie.f.air_profile.is_empty(),"missão isolada")
	app.home()
	app.open_tunnel()
	ui = app.tunnel
	ui._tab(1)
	ui._activate(ui.panel.items[6])
	_check(app.sortie.free_air.is_empty(),"restaurar ISA")
	ui.close()
	app.menu.library.open(app.menu,false)
	app.menu.accept()
	app.menu.library.finish(app.menu,true)
	var rec := app.recorder
	var source := app.sortie.f
	var at := app.review.impact_tick+180
	app.review._jump(app,at)
	_check(source.perforation.w>0. and app.menu.screen=="review","instante com avaria")
	var checkpoint := rec._frame.capture()
	_tap(JOY_BUTTON_TOUCHPAD)
	var curve := app.review.telemetry.curve
	_check(app.review.telemetry.active and curve.size()>400,"dados da caixa-preta")
	_check(curve.size()==1+floori((rec.end-rec.start)*1./rec.SNAPSHOT_STRIDE),"histórico a 4 Hz")
	_check(rec.tick==at and checkpoint==rec._frame.capture(),"medição sem alterar o estado")
	_key(KEY_ENTER)
	_check(app.review.telemetry.delta.mark==at,"marcar velocidade antes do túnel")
	_tap(JOY_BUTTON_BACK)
	ui = app.tunnel
	b = ui.bench
	_check(ui.from_review and ui.paused and ui.sample_s==source.time_s,"ensaio extraído do voo")
	_check(b.wind.distance_to(-source.air_local)<.0001 and absf(b.rho-source.rho)<.00001,"ar no corpo")
	_check(b.f.rpm==source.rpm and b.f.power==source.power and b.f.perforation.is_equal_approx(source.perforation),"eixo e asa")
	_check(b.f.aileron==source.aileron and b.f.rudder==source.rudder and b.f.elevator==source.elevator,"comandos do voo")
	_check(b.f.position==Vector3.ZERO and b.f.omega==Vector3.ZERO and b.f!=source,"suporte independente")
	var trails := ui.stage.trails
	for i in 240:
		if trails.field: break
		await _render()
	_check(trails.current_skin(b)!=null and trails.field.kinds.count(trails.field.LEAK)==7,
		"o primeiro fluxo já reflete os comandos e o furo do voo")
	_key(KEY_SPACE)
	_key(KEY_3)
	for i in 127: app._physics_process(DT)
	_key(KEY_ESCAPE)
	_check(not app.tunnel and app.menu.screen=="review" and rec.tick==at,"volta ao mesmo ponto")
	_check(not rec.playing and checkpoint==rec._frame.capture(),"a bancada não afeta a gravação")
	_check(app.review.telemetry.delta.mark==at and app.review.telemetry.delta.reference==source.cg_velocity(),"o túnel preserva a comparação")
	_key(KEY_ENTER)
	_key(KEY_T)
	_check(not app.review.telemetry.active,"ocultar os dados")
	_key(KEY_T)
	_key(KEY_F2)
	_check(app.tunnel and app.tunnel.from_review,"ensaio pelo teclado")
	check_pending_trails()
	_key(KEY_ESCAPE)
	_check(app.menu.screen=="archive","retorno aos voos salvos")
	for i in 4: await process_frame
	print("WIND_LAB checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))


func check_pending_trails() -> void:
	var first := app.tunnel.stage.trails
	var id := first._task
	var pending: WeakRef = weakref(first._job)
	_key(KEY_ESCAPE)
	_check(id>=0 and app._lab_groups.get(id)==pending.get_ref(),"recolher o grupo de linhas após a saída")
	_check(first._task<0 and not first._job,"desvincular o traçado da cena anterior")
	_key(KEY_F2)
	var second := app.tunnel.stage.trails
	_check(second._job!=pending.get_ref(),"reabrir com um novo traçado")
	app._poll_lab_jobs(true)
	_check(app._lab_groups.is_empty() and not pending.get_ref(),"liberar os dados do grupo encerrado")
	_check(second._job and second._task>=0 and not second.field,"preservar o cálculo da nova bancada")
	_key(KEY_ESCAPE)


func check_series() -> void:
	var folder := "res://../.cache/ensaios"
	var b := ui.bench
	ui.select(1)
	ui.speed_index = 0
	ui._record_series(folder)
	_check(ui.series.active and ui.series.tick==0,"início da série")
	var filename := ui.series.path
	b.rupture_line()
	ui.paused = true
	for i in 60: ui.physics(DT)
	_check(ui.series.tick==0,"pausa não grava")
	ui.paused = false
	for i in 120: ui.physics(DT)
	_check(b.f.fire>0. and ui.series.tick==120,"vazamento na série")
	b.valve = false
	for i in 480: ui.physics(DT)
	_check(b.f.fire==0.,"extinção na série")
	ui.select(4)
	ui.physics(DT)
	ui._record_series(folder)
	_check(not ui.series.active,"fim da série")
	var log_ := FileAccess.open(filename,FileAccess.READ)
	if not log_:
		_check(false,"abertura da série")
		return
	var keys := log_.get_csv_line()
	var flame := -1
	var stop := -1
	var good := true
	for i in 602:
		var row := log_.get_csv_line()
		if row.size()!=keys.size():
			good = false
			break
		good = good and row[0].to_int()==i and absf(row[1].to_float()-DT*i)<1.e-8 and row[2].to_int()==int(i==601)
		if row[keys.find("fire")].to_float()>0.:
			if flame<0: flame = i
		elif flame>0 and stop<0: stop = i
	_check(good and log_.get_position()==log_.get_length(),"602 linhas e dois trechos em ordem")
	log_.close()
	_check(flame==38 and stop>120 and stop<600,"cronologia do incêndio no CSV")
	ui._record_series(folder)
	_check(ui.series.path!=filename,"sem substituir o arquivo anterior")
	ui._record_series(folder)


func check_probe_stations() -> void:
	var probe := ui.panel.probe
	ui._trainer()
	ui._tab(3)
	_key(KEY_2)
	_check("F2" in ui._panel_hint() and "hélice" in ui._panel_hint(),"descobrir a sonda em Motor")
	_key(KEY_F2)
	_check(ui.panel.group==6 and probe.name_=="Hélice","F2 chega à hélice")
	_key(KEY_1)
	_check(probe.name_=="Hélice" and probe.point==probe.anchors(ui.bench)["Hélice"],
		"trocar o ensaio mantém a sonda automática no disco")
	_key(KEY_F2)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(ui.panel.group==3 and "R1 + Quadrado" in ui._panel_hint(),"descobrir o mapa da hélice no controle")
	_button(JOY_BUTTON_RIGHT_SHOULDER,true)
	_tap(JOY_BUTTON_X)
	_button(JOY_BUTTON_RIGHT_SHOULDER,false)
	_check(ui.cut and ui.cut.plane==1 and ui.cut_metric==1 and probe.name_=="Hélice",
		"R1 e Quadrado mostram o giro no plano frontal")
	_tap(JOY_BUTTON_B)
	_check(not ui.cut and ui.panel.group==6,"Círculo retorna à sonda")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_key(KEY_F2)
	_check("posição escolhida" in ui._panel_hint(),"dica respeita outro ponto de leitura")
	_key(KEY_M)
	_check(probe.name_=="Sobre a asa E" and ui.cut.plane==0,"uma estação escolhida tem prioridade sobre o disco")
	_key(KEY_ESCAPE)
	_key(KEY_6)
	_key(KEY_F2)
	_check(probe.name_=="Abertura","ensaio de furo prevalece sobre a estação do motor")
	ui._trainer()
	ui._tab(3)
	_key(KEY_RIGHT)
	_key(KEY_F2)
	_check(ui.panel.group==6 and probe.name_=="Jato 1","F2 localiza o bocal do turbojato")
	_key(KEY_LEFT)
	_check(probe.name_=="Admissão 1","admissão ao lado da saída")
	_key(KEY_3)
	_check(ui.panel.group==6 and probe.name_=="Admissão 1","novo ensaio mantém a posição escolhida")
	_key(KEY_F2)
	_check(ui.panel.group==3 and ui.panel.cursor==0,"F2 retorna à instalação")
	_key(KEY_RIGHT)
	for i in 3: _tap(JOY_BUTTON_RIGHT_SHOULDER)
	_check(ui.panel.group==6 and probe.name_=="Admissão 1" and probe.point==probe.anchors(ui.bench)["Admissão 1"],
		"R1 chega à admissão escolhida, atualizada para a instalação dupla")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(probe.name_=="Admissão 2","admissão direita")
	for i in 2: _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(probe.name_=="Jato 2","escape direito")
	_tap(JOY_BUTTON_BACK)
	_check(ui.scenario==3 and probe.name_=="Jato 2","Create conserva a estação")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(probe.name_=="Sobre a asa E","retorno ao início da lista")
	ui._tab(3)
	_key(KEY_LEFT)
	_key(KEY_F2)
	_check(probe.name_=="Sobre a asa E","a estação escolhida tem prioridade sobre o bocal")
	_key(KEY_DOWN)
	_key(KEY_LEFT)
	var old := probe.point
	_key(KEY_2)
	_check(probe.name_=="Livre" and probe.point==old,"preservar coordenada livre")
	_key(KEY_UP)
	_key(KEY_LEFT)
	_check(probe.name_=="Jato 1","esquerda da posição livre vai ao fim da lista")
	_key(KEY_6)
	_key(KEY_F2)
	_check(ui.panel.group==6 and probe.name_=="Abertura" and probe.point==ui.bench.bore_center,
		"Asa perfurada prioriza a abertura")
	_key(KEY_2)
	_check(probe.name_=="Jato 1","sem a abertura, a sonda volta ao jato")
	_key(KEY_F2)
	ui._tab(3)
	_key(KEY_RIGHT)
	ui._activate({"id":&"tuning"})
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_key(KEY_F2)
	_check(probe.name_=="Jato 2" and probe.point==probe.anchors(ui.bench)["Jato 2"],"sondar o motor em ajuste")
	ui._trainer()


func check_component_display() -> void:
	var b := ui.bench
	var s := ui.stage
	var old_details := ui.details
	var old_labels := s.show_labels
	var old_linear := s.proportional
	var old_factor := s.factor
	var old_dense := s.trails.dense
	s.show_labels = true
	s.proportional = false
	s.factor = 1.
	ui.details = true
	_key(KEY_6)
	_check("M abre" in ui._panel_hint(),"atalho do mapa na abertura")
	s.orbit(Vector2(.3,0.))
	var manual := s.camera.transform
	_key(KEY_V)
	_check(s.view==4 and s.camera.transform==manual,"preservar câmera ajustada na abertura")
	_key(KEY_6)
	_key(KEY_V)
	_check(s.view==0 and s.vector_mode==1,"enquadrar o CG fora do detalhe da abertura")
	_key(KEY_Z)
	_check(ui.wide and ui.mode_s>0.,"indicar modos na vista ampla")
	ui.mode_s = 0.
	_tap(JOY_BUTTON_X)
	_check(ui.wide and s.vector_mode==2 and ui.mode_s>0.,"Quadrado indica a resultante")
	ui.mode_s = 0.
	_tap(JOY_BUTTON_LEFT_STICK)
	_check(ui.wide and ui.mode_s>0.,"L3 indica as linhas")
	_tap(JOY_BUTTON_B)
	_check(not ui.wide and ui.mode_s==0. and "R1 + Quadrado" in ui._panel_hint(),"atalho do mapa no controle")
	ui.select(1)
	ui._tab(0)
	s.reset_view(1)
	s.vector_mode = 1
	ui._set_value(2,-12.)
	var before := b.snapshot()
	ui.tick(.01)
	var values := {}
	var ratio := 0.
	for entry in s.labels:
		values[entry.label] = entry.n
		var length := b.cg.distance_to(entry.point)/sqrt(absf(entry.n))
		if ratio==0.: ratio = length
		_check(is_equal_approx(length,ratio),"escala comum de "+entry.label)
		_check(ui._label_area().has_point(ui._project(entry.point)),"ponta visível de "+entry.label)
	_check(s.vector_fit>0. and s.vector_fit<1. and b.snapshot()==before,"enquadramento sem alterar a balança")
	_check(values.get("Sustentação")==b.lift and b.lift<0. and values.get("Peso")==b.weight.y,"sustentação negativa e peso")
	ui._set_value(1,20.)
	ui.tick(.01)
	values.clear()
	for entry in s.labels: values[entry.label] = entry.n
	_check(values.get("Lateral")==b.side and b.side<0.,"sinal da componente lateral")
	ui._action("scale")
	ui.tick(.01)
	_check(s.proportional and s.vector_fit==1.,"escala linear manual")
	b.set_drive(b.TWIN_JET)
	for jet in b.jets: jet.aim(deg_to_rad(20.),deg_to_rad(-30.))
	b.equilibrate()
	ui.tick(.01)
	values.clear()
	for entry in s.labels: values[entry.label] = entry.n
	_check(s.oblique() and values.get("Propulsão total")==b.propulsion.length() and b.thrust<b.propulsion.length(),
		"propulsão inclinada separa módulo e tração em −Z")
	s.proportional = old_linear
	s.factor = old_factor
	s.show_labels = old_labels
	s.trails.dense = old_dense
	ui.details = old_details
	ui._trainer()
	ui.select(1)
	ui._tab(3)
	_check(not ui._windmill() and ui._details()[0]=="Hélice e eixo","rotação sob potência")
	b.ignition = false
	b.equilibrate()
	_check(ui._windmill() and ui._details()[0]=="Hélice em molinete" and b.thrust<0. and b.power_w<0.,
		"vento sustenta a rotação com a ignição desligada")
	s.vector_mode = 0
	s.show_labels = true
	s.sync(0.)
	values.clear()
	for entry in s.labels: values[entry.label] = entry.n
	_check(values.get("Hélice")==b.thrust,"tração negativa na etiqueta da hélice")
	s.show_labels = old_labels
	ui._activate({"id":&"tuning"})
	var data := ui._details()
	_check(data[0]=="Hélice em molinete" and data[2][0]=="Torque do eixo" and data[3][0]=="Potência no eixo" and
		ui._force(b.f._aero.blade_torque,"N·m") in ui._panel_hint(),"distinguir torque resistente das pás e potência do eixo")
	b.f.rpm = 0.
	b.evaluate()
	_check(not ui._windmill() and ui._details()[0]=="Desempenho do eixo","hélice parada mesmo com vento de frente")
	ui._tab(6)
	var station := ui.panel.probe.anchors(b).keys().find("Hélice")
	ui.panel.probe.place(b,station)
	_check(station>=0 and "Frontal XY" in ui._panel_hint() and "Vertical" in ui._panel_hint(),"rota para o giro do ar no mapa")
	ui._trainer()


func check_axes() -> void:
	var original := ui.bench.generic
	ui._activate(ui.panel.items[-1])
	var config := ui.panel.mount
	_check(config!=null and config.rotation().is_equal_approx(Basis.IDENTITY),"origem do GLB")
	for up in 6:
		var seen := {}
		for forward in 4:
			var matrix := config.rotation()
			var top: Vector3 = config.V[config.up]
			var nose: Vector3 = config.V[config.front]
			_check(matrix*top==Vector3.UP and matrix*nose==Vector3.FORWARD and is_equal_approx(matrix.determinant(),1.),"orientação sem espelhamento")
			seen[config.front] = true
			ui._activate(ui.panel.items[2])
		_check(seen.size()==4,"quatro opções de frente por eixo")
		ui._activate(ui.panel.items[1])
	_tap(JOY_BUTTON_B)
	_check(not ui.panel.mount and ui.bench.generic==original,"cancelar preserva montagem")
	var path := ProjectSettings.globalize_path("res://../.cache/ensaios/placa.obj").simplify_path()
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string("v 0 0 0\nv 200 0 0\nv 200 100 0\nv 0 100 0\nf 1 2 3 4\n")
	file.close()
	ui._drop(PackedStringArray([path]))
	_check(ui.panel.mount and ui.bench.generic==original,"revisão de unidades antes de abrir OBJ")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	_check(ui.panel.mount==null and ui.panel.kind==2 and ui.stage.model.bounds.size.distance_to(Vector3(2,1,0))<.0001,
		"centímetros do OBJ convertidos em metros")
	_check(absf(ui.bench.generic.projected_area-2.)<.1 and ui.bench.drag>0.,"área projetada na orientação inicial")
	ui._activate(ui.panel.items[-1])
	ui._activate(ui.panel.items[1],2)
	_check(ui.panel.mount.up==2 and ui.panel.mount.unit==1,"remontagem preserva unidades")
	ui._activate(ui.panel.items[3])
	_check(ui.stage.model.bounds.size.distance_to(Vector3(2,0,1))<.0001,"Z para cima gira o modelo")
	_check(ui.bench.generic.projected_area<.1,"a balança acompanha a rotação")
	ui._tab(1)
	_check(ui._details()[0]=="Ar seco","atmosfera também para modelos externos")


func _read_cut() -> void:
	for i in 200:
		if ui.cut_ready: break
		app._process(1./60.)
		await process_frame
	_check(ui.cut_ready,"corte pronto")


func check_cut() -> void:
	_button(JOY_BUTTON_RIGHT_SHOULDER,true)
	_tap(JOY_BUTTON_X)
	_button(JOY_BUTTON_RIGHT_SHOULDER,false)
	_check(ui.cut!=null and ui.panel.group==6,"corte via R1 e Quadrado")
	if not ui.cut: return
	var b := ui.bench
	var frozen := b.snapshot()
	for i in 180: app._physics_process(DT)
	await _read_cut()
	if not ui.cut_ready:
		_key(KEY_ESCAPE)
		return
	var section := ui.cut
	var k := section.index(section.MID)
	_check(b.snapshot()==frozen and section.flow[k].distance_to(ui.panel.probe.velocity)<.0001,"relógio imóvel e mesma sonda")
	_tap(JOY_BUTTON_Y)
	_check(ui.cut_metric==1,"componente vertical")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(ui.cut_at==Vector2i(49,24),"mover mira")
	_tap(JOY_BUTTON_X)
	_check(not ui.cut_arrows,"ocultar setas")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _read_cut()
	_check(ui.cut.plane==1 and ui.cut_at==section.MID,"mudar plano")
	_key(KEY_C)
	await _read_cut()
	_check(ui.cut.plane==2 and b.snapshot()==frozen,"planta")
	var folder := "res://../.cache/ensaios"
	_check(ui.save_cut(folder),"salvar corte")
	ui._finish_cut_file(true)
	var file := FileAccess.open(folder.path_join(ui.saved_at),FileAccess.READ)
	if file:
		var fields := file.get_csv_line()
		var valid := true
		var n := 0
		var rows := section.W*section.H
		for i in rows:
			var row := file.get_csv_line()
			valid = valid and row.size()==fields.size() and row[0]=="XZ" and row[1].to_int()+row[2].to_int()*section.W==i
			if not valid: break
			if row[3]=="0": valid = row[7]=="" and row[11]==""
			else:
				n += 1
				var v := Vector3(row[7].to_float(),row[8].to_float(),row[9].to_float())
				valid = valid and v.distance_to(ui.cut.flow[i])<.0001 and absf(row[11].to_float()-.5*b.rho*v.length_squared())<.0001
		_check(valid and n==ui.cut.samples and file.get_position()==file.get_length(),"grade completa e unidades do CSV")
		file.close()
	else: _check(false,"ler corte")
	_key(KEY_ESCAPE)
	_key(KEY_M)
	await _read_cut()
	_key(KEY_UP)
	var target := ui.cut.position(48,23)
	_tap(JOY_BUTTON_RIGHT_STICK)
	_check(not ui.cut and ui.panel.probe.point==target and ui.panel.group==6,"reposicionar mira 3D")
	ui.panel.probe.place(b)
	ui.panel.rebuild()


func check_beam_stations() -> void:
	var b := ui.bench
	var s := ui.stage
	var diameter := b.bore_diameter
	for i in 4: _tap(JOY_BUTTON_X)
	await _render()
	_check(s.view==3 and ui._station_panel() and s.wing_loads.size()==10,"carga nas asas do treinador pelo controle")
	if s.wing_loads.size()!=10: return
	_check(s.near_hole(s.wing_station),"maior assimetria no furo")
	var cut := s.wing_loads.duplicate()
	for side in 2:
		var total := 0.
		for i in 5: total += cut[i+5*side]
		var reaction := b.f._aero.right_reaction if side else b.f._aero.left_reaction
		_check(absf(total-reaction.dot(b.lift_dir))<.01,"carga da viga fecha por semiasa")
	b.set_hole(0.)
	s.sync(0.)
	var full := s.wing_loads.duplicate()
	b.set_hole(diameter)
	s.sync(0.)
	for i in 10:
		_check((absf(cut[i]-full[i])>.01)==s.near_hole(i),"variação localizada da carga "+str(i))
	_key(KEY_V)
	s.reset_view(4)
	await _render()
	_check(not ui._station_panel() and s.wing_loads.is_empty(),"distribuição recolhida")


func check_line_stations() -> void:
	var b := ui.bench
	var s := ui.stage
	for i in 3: _key(KEY_V)
	await _render()
	_check(s.vector_mode==4 and ui._station_panel() and s.wing_loads.size()==32,"gráfico do planador")
	if s.wing_loads.size()!=32: return
	for i in 16:
		_check(absf(s.wing_loads[i]-s.wing_loads[i+16])<.001,"estações simétricas "+str(i))
	ui._set_value(0,75.)
	await _render()
	var loads := s.wing_loads.duplicate()
	var data := b.lifting.wing_stations()
	var peak := s.wing_station
	_check(absf(loads[peak]-loads[peak+16])>50. and s.labels.size()<=2,"par de maior assimetria destacado")
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	await _render()
	_check(ui.station_focus==(peak+1)%16 and s.wing_station==ui.station_focus and loads==s.wing_loads,
		"direcional consulta o próximo par sem mudar o aileron")
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	await _render()
	_check(ui.station_focus<0 and ui.panel.cursor==0 and s.wing_station==peak,"direcional devolve o foco à aba")
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_B)
	_check(ui.station_focus<0 and app.tunnel==ui,"círculo sai do gráfico")
	for side in 2:
		var lift := 0.
		var reaction := Vector3.ZERO
		var torque := Vector3.ZERO
		var x := 0.
		for i in range(16*side,16*(side+1)):
			lift += loads[i]
			reaction += data.forces[i]
			torque += data.moments[i]
			_check(absf(data.arms[i].x)>x and (data.arms[i].x>0.)==bool(side),"ordem raiz-ponta "+str(i))
			x = absf(data.arms[i].x)
		var wing := b.points[side]
		_check(wing.id==&"foil" and absf(lift-wing.force.dot(b.lift_dir))<.01,"soma das barras em N")
		_check(reaction.distance_to(wing.force)<.01 and torque.distance_to(wing.moment)<.01,"integrais de força e de momento")
	var initial := b.moment
	var center := b.cg
	b.cg += Vector3(.17,-.02,.4)
	b.evaluate()
	s.sync(0.)
	_check(s.wing_loads==loads and (initial-(b.cg-center).cross(b.force)).distance_to(b.moment)<.01,
		"mover CG preserva estações e transporta o momento")
	b.cg = center
	b.evaluate()
	for j in [0,8,15]:
		var position := Lab.STATION_PLOT.position+Vector2((j+.5)*Lab.STATION_PLOT.size.x/16.,40.)
		_click(position)
		await _render()
		_check(s.wing_station==j and s.wing_loads==loads,"apontar uma estação preserva a medição")
	_click(Vector2(1888,962))
	ui._set_value(0,0.)
	var incidence := b.incidence
	b.incidence = -incidence
	b.evaluate()
	s.sync(0.)
	_check(s.wing_loads[0]<0. and not s.labels.is_empty() and s.labels[0].n<0.,"rótulos e barras preservam o sinal")
	b.incidence = incidence
	b.evaluate()
	for i in 2: _key(KEY_V)
	await _render()


func check_glider() -> void:
	ui._tab(5)
	ui._activate({"id":&"glider"})
	var b := ui.bench
	_check(ui.panel.kind==3 and ui.panel.channels.size()==4 and ui.panel.group==2,"exemplo de GLB articulado")
	if ui.panel.kind!=3: return
	var start := b.snapshot()
	_check(b.lifting!=null and b.lift>2000. and b.ref_area>15.5 and b.mass==245.,"linha sustentadora e massa da ficha")
	await check_line_stations()
	var original := b.generic
	ui.mark_reference()
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(b.generic!=original and b.generic==ui.stage.model.solver and b.aileron>0.,"comando substitui balança")
	_check(ui.reference_scan.current==start,"base anterior preservada")
	ui._set_value(1,50.)
	ui._set_value(2,-75.)
	ui._set_value(3,35.)
	_check(is_equal_approx(b.elevator,.5) and is_equal_approx(b.rudder,-.75) and is_equal_approx(rad_to_deg(b.flap_angle),35.),"cursos declarados")
	_check(b.force.is_finite() and absf(b.lift-start.lift_n)>1.,"articulação altera forças")
	_check(b.mass==start.mass_kg and b.ref_area==start.ref_area_m2,"referências fixas ao articular")
	ui._activate(ui.panel.items[-1])
	_check(b.snapshot()==start,"neutralizar recupera a balança")
	ui.select(2)
	_check(is_equal_approx(rad_to_deg(b.flap_angle),30.) and b.generic==ui.stage.model.solver,"condição ajusta o GLB")
	ui._tab(5)
	ui._activate(ui.panel.items[3])
	var loads := b.force
	var cl_ := b.cl
	ui._set_value(3,b.ref_area*.5)
	_check(b.force==loads and is_equal_approx(b.cl,2.*cl_),"área muda só coeficientes")
	ui._activate(ui.panel.items[-2])
	_check(b.ref_area==start.ref_area_m2 and b.ref_length==start.ref_length_m,"restaurar área e corda")
	ui._activate(ui.panel.items[-1])
	_key(KEY_M)
	await _read_cut()
	_check(ui.cut.samples>0,"corte do GLB articulado")
	_tap(JOY_BUTTON_B)


func check_cad_read() -> void:
	var folder := "res://../.cache/ensaios"
	var path := ProjectSettings.globalize_path(folder.path_join("placa-longa.obj")).simplify_path()
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(("# "+"geometria ".repeat(10)+"\n").repeat(1100))
	file.store_string("v 0 0 0\nv 2 0 0\nv 2 1 0\nv 0 1 0\nf 1 2 3 4\n")
	file.close()
	ui._record_series(folder)
	var saved := ui.bench.snapshot()
	var glider := ui.bench.generic
	ui._drop(PackedStringArray([path]))
	ui._activate(ui.panel.items[3])
	_check(ui.cad.busy() and ui.panel.mount!=null,"arquivo grande em segundo plano")
	for i in 200: app._physics_process(DT)
	_key(KEY_6)
	ui._drop(PackedStringArray(["res://art/plane/visitante.glb"]))
	_tap(JOY_BUTTON_B)
	for i in 600:
		if not ui.cad.busy(): break
		await _render()
	_check(ui.cad.cancelled and ui.panel.mount!=null and glider==ui.bench.generic,"cancelar no controle mantém o planador")
	_check(saved==ui.bench.snapshot() and ui.series.active and ui.series.tick==0,"montagem não avança a série")
	ui._activate(ui.panel.items[3])
	for i in 600:
		if not ui.cad.busy(): break
		await _render()
	_check(not ui.cad.busy() and ui.panel.mount==null and ui.panel.channels.is_empty(),"nova leitura sem metadados antigos")
	_check(ui.stage.model.title=="placa-longa" and ui.stage.model.bounds.size==Vector3(2,1,0),"arquivo grande instalado")
	ui._record_series(folder)
