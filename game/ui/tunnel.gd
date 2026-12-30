# SPDX-License-Identifier: GPL-3.0-only
extends "res://ui/tunnel_analysis.gd"
## Estação de ensaio. O relógio do laboratório recebe passos de 1/120 s
## da raiz. A câmera e o painel leem a balança no ritmo do desenho.
const ImportCAD := preload("res://aircraft/lab_model_import.gd")
const Conditions := preload("res://play/lab_conditions.gd")
var slot_folder := Conditions.DIRECTORY
const CANCEL_IMPORT := Rect2(847.,591.,226.,54.)
const BASE_NOTICE := "Base registrada. Altere o ensaio e compare em Análise e CSV ou no Mapa 2D."
var cad := ImportCAD.new()
var _drag := ""
var _drag_row := -1
var _carry := 0.
var _root_view: Viewport
var _restore_3d := false
var _entry: LineEdit
var _file: FileDialog
var _repeat := 0.
var _held := Vector2i.ZERO
var _wake_key := KEY_NONE
var _pan_button := 0
var _last_size := Vector2i.ZERO
var _resized_wide := false
var _in_dialog := false
var _return_group := 0
var _return_cursor := 0
var _installation: LabPanel.Mount
var _rig_command := Vector4.ZERO
var archive := preload("res://ui/tunnel_archive.gd").new()
var _before_sequence := {}
const SEQUENCE_VIEW := ["view","target","distance","yaw","pitch","_adjusted","_from_hole",
	"vector_mode","show_labels","draw_grid","proportional","factor"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_view = get_viewport()
	_restore_3d = _root_view.disable_3d
	_root_view.disable_3d = true
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = _root_view.msaa_3d
	vp.screen_space_aa = _root_view.screen_space_aa
	add_child(vp)
	_resize()
	stage.bench = bench
	vp.add_child(stage)
	panel.b = bench
	panel.applied = not app.sortie.free_air.is_empty()
	# A primeira tarefa do escoamento já deve usar a amostra da revisão.
	if from_review: copy_sample(app.sortie.f)
	else: panel.rebuild()
	_prepare_glow()
	get_window().files_dropped.connect(_drop)
	get_window().focus_exited.connect(cancel_gesture)
	stage.sync(0.)


func _resize() -> void:
	if _last_size==_root_view.size and _resized_wide==wide: return
	_resized_wide = wide
	_last_size = _root_view.size
	var pixels := get_viewport().get_stretch_transform().get_scale().x
	vp.size = Vector2i((camera_rect().size*clampf(pixels,.5,2.)).round())
	if stage.is_inside_tree(): stage.orbit(Vector2.ZERO)


func _exit_tree() -> void:
	sequence.close()
	_before_sequence.clear()
	_end_volume()
	_finish_cut_file(true)
	cad.drain()
	if series.active: series.stop()
	if is_instance_valid(_root_view):
		_root_view.disable_3d = _restore_3d
	if get_window() and get_window().files_dropped.is_connected(_drop): get_window().files_dropped.disconnect(_drop)
	if get_window() and get_window().focus_exited.is_connected(cancel_gesture): get_window().focus_exited.disconnect(cancel_gesture)


func cancel_gesture() -> void:
	sequence_ui.cancel()
	_drag = ""
	_drag_row = -1
	tool_focus = -1
	station_focus = -1
	_held = Vector2i.ZERO
	_wake_key = KEY_NONE
	_held_cell = Vector2i.ZERO
	_held_depth = 0
	_turning = false
	_zoom_axis = 0
	_shoulder = 0


func _change_context(expand := false) -> void:
	# Entre dois desenhos podem chegar o fim de um arraste, outro clique
	# ou a repetição do direcional. Não os aplicar ao controle que o substitui.
	cancel_gesture()
	hits.clear()
	if wide!=expand:
		wide = expand
		mode_s = 3. if wide else 0.
		_last_size = Vector2i.ZERO
		_resize()
		queue_redraw()


func close() -> void:
	app.close_tunnel()


func copy_sample(source: Lab.Flight) -> void:
	sample_s = source.time_s
	paused = true
	scenario = -1
	var exact := bench.sample_flight(source)
	panel.rebuild()
	mark_reference()
	stage.reset_view()
	var note := "Suporte nivelado, sem giro. Furo e estado do motor preservados."
	if bench.drive==Lab.BARE:
		note = "Motor ou hélice desprendido no voo. Ensaio sem propulsão, com a massa de referência."
	elif bench.carried_line:
		note = "Linha já rompida no voo. Use Motor → Ensaio de vazamento para testar o corte."
	elif bench.has_motor_fault():
		note = bench.motor_status()+" no voo. Para reparar, use Motor → Ensaio de vazamento."
	if not exact: note += " Ar limitado à faixa da bancada."
	notify(note)
	message_s = 7.


func open_scan() -> void:
	_change_context()
	if message==BASE_NOTICE: message_s = 0.
	super.open_scan()


func physics(dt: float) -> void:
	if sequence.active:
		sequence.advance()
		paused = not sequence.playing
		return
	if paused or manual or scan or cut or _in_dialog or cad.busy(): return
	_carry += SPEEDS[speed_index]
	if _carry>=1.-1.e-8:
		_carry = maxf(0.,_carry-1.)
		var interlock := bench.interlock
		bench.step(dt)
		if sample_s>=0.: modified = true
		if series.active:
			var saved := series.record(bench)
			if not series.active: _finished_series(saved)
		if bench.interlock and not interlock:
			panel.rebuild()
			notify("Proteção do suporte  ·  Alimentação interrompida por avaria grave no motor.")


func _record_series(folder := "user://ensaios") -> void:
	if series.active:
		_finished_series(series.stop())
	elif series.start(bench,folder):
		notify("Gravando a 120 Hz em ensaios. Use Encerrar para salvar. Limite de 120 s simulados.")
	else: notify("Falha ao iniciar a gravação. Confira o espaço e a pasta de ensaios.")


func _finished_series(saved: bool) -> void:
	if saved:
		export_path = ProjectSettings.globalize_path(series.path.get_base_dir())
		notify("Série salva em ensaios   ·   "+series.path.get_file())
	else: notify("Falha na gravação. O arquivo da série pode estar incompleto.")


func tick(dt: float) -> void:
	_resize()
	_check_volume()
	_check_pair()
	_finish_cut_file()
	if _shoulder: _shoulder_s += dt
	if not _shoulder_hint(): message_s -= dt
	moving_s = maxf(0.,moving_s-dt)
	mode_s = maxf(0.,mode_s-dt)
	if cad.busy():
		if cad.completed():
			if cad.accept(stage.model):
				_installation = panel.mount
				_install(false)
				stage.sync(0.)
			elif cad.cancelled: notify("Leitura cancelada. A montagem anterior foi preservada.")
			else: notify(cad.error)
		queue_redraw()
		return
	if cut:
		stage.sync(0.)
		_cut_tick(dt)
		queue_redraw()
		return
	if scan and not scan_done: _advance_scan()
	if not _entry and not _in_dialog:
		if _held!=Vector2i.ZERO:
			_repeat -= dt
			if _repeat<=0.:
				_nav(_held.x,_held.y)
				_repeat = .08
		if not scan and not manual: _axes(dt)
	var moving := not paused and not scan and not manual and not _in_dialog
	stage.wing_hover = station_focus
	stage.wing_ruler = details or wide
	if stage.vector_mode==4 and not app.pilot.prefer_pad and not scan and not manual:
		stage.wing_hover = _station_at(pointer)
	if stage.vector_mode in [1,2]:
		var area := camera_rect()
		var room := _label_area()
		var top := room.position.y+18.
		if not wide: top = maxf(top,215. if details else 182.)
		stage.vector_window = Vector2(top-area.position.y,room.end.y-19.-area.position.y)/area.size.y
	var pace: float = sequence.RATES[sequence.rate] if sequence.active else SPEEDS[speed_index]
	stage.sync(dt*pace if moving else 0.)
	if not sequence.active and panel.group==6: _probe_sample()
	queue_redraw()


func _axes(dt: float) -> void:
	var pilot = app.pilot
	pilot.read_axes()
	var move: Vector2 = pilot.camera_axis*pilot.camera_sensitivity
	move += Vector2(int(pilot.key(KEY_D))-int(pilot.key(KEY_A)),int(pilot.key(KEY_S))-int(pilot.key(KEY_W)))
	if move.length_squared() > .00001: stage.orbit(move*dt*1.9)
	var zoom: float = -pilot.power_axis + int(pilot.key(KEY_MINUS))-int(pilot.key(KEY_EQUAL))
	if absf(zoom)>.02: stage.zoom(zoom*dt*1.45)
	if not pilot.stick.is_zero_approx(): stage.pan(-pilot.stick*dt*435.)
	if move.length_squared()>.00001 or absf(zoom)>.02 or not pilot.stick.is_zero_approx(): moving_s = .42


func _tab(index: int) -> void:
	_change_context()
	panel.mount = null
	panel.dimensions = false
	if wrapi(index,0,LabPanel.GROUPS.size())==6 and panel.group!=6:
		_return_group = panel.group
		_return_cursor = panel.cursor
	panel.group = wrapi(index,0,LabPanel.GROUPS.size())
	panel.cursor = 0
	if panel.group==6:
		stage.trails.active = true
		if _return_group==3 and _auto_propeller():
			panel.probe.place(bench,-1)
		elif panel.probe.name_.is_empty(): panel.probe.place(bench)
		_probe_sample()
	panel.rebuild()


func select(index: int) -> void:
	_change_context()
	panel.mount = null
	sample_s = -1.
	message_s = 0.
	if bench.generic and index==5:
		notify("O ensaio de perfuração monta a asa do PT-SDV.")
		_trainer()
	scenario = wrapi(index,0,Lab.PRESETS.size())
	bench.preset(scenario)
	if bench.generic: _articulate()
	_restore_station(scenario==5)
	if scenario==5:
		_tab(4)
		stage.vector_mode = 0
		stage.trails.active = true
		stage.reset_view(4)
	elif stage.view>=4:
		stage.reset_view()
	modified = false
	panel.rebuild()


func _trainer() -> void:
	_change_context()
	panel.mount = null
	_installation = null
	sample_s = -1.
	_forget_flow()
	bench.mount()
	stage.model.unmount()
	panel.channels.clear()
	panel.dimensions = false
	panel.probe.reset_mount()
	_probe_chosen = false
	panel.tuning = false
	panel.thermal = false
	panel.kind = 0
	stage.reset_view()
	scenario = 1
	modified = false
	panel.rebuild()


func _install(is_canopy: bool) -> void:
	var model := stage.model
	if model.error!="":
		notify(model.error)
		return
	var paired := not is_canopy and _same_box(model.bounds.size)
	if not paired: _forget_flow()
	bench.mount(model.solver,model.mass_kg,model.cg_local,model.diameter,model.lifting)
	_rig_command = Vector4.ZERO
	panel.channels = model.controls.duplicate()
	panel.max_flap = model.flaps_max
	bench.elevator = 0.
	sample_s = -1.
	panel.probe.reset_mount()
	_probe_chosen = false
	if paired: _resume_measurement()
	_articulate()
	if is_canopy:
		_installation = null
		bench.speed = 6.1
		bench.altitude = 0.
		bench.incidence = PI*.5
		bench.equilibrate()
	scenario = -1
	panel.kind = 1 if is_canopy else 2
	stage.vector_mode = 1
	stage.reset_view()
	_tab(5)
	modified = false
	if paired:
		notify("Base mantida  ·  Ensaio pausado no mesmo vento. Confira eixos, comandos e massa.")
	else:
		notify("Modelo montado  ·  "+model.title+"  ·  Confira massa e centro de gravidade.")


func _articulate() -> void:
	# A carga e os motores permanecem no suporte entre duas posições.
	# O solver antigo pode pertencer a uma referência ou a um traçado.
	var b := bench
	var model := stage.model
	if not "aileron" in panel.channels: b.aileron = 0.
	if not "elevator" in panel.channels: b.elevator = 0.
	if not "rudder" in panel.channels: b.rudder = 0.
	b.flap_angle = minf(b.flap_angle,panel.max_flap)
	if model.set_controls(b.aileron,b.elevator,b.rudder,b.flap_angle):
		_rig_command = Vector4(b.aileron,b.elevator,b.rudder,b.flap_angle)
		b.generic = model.solver
	else:
		b.aileron = _rig_command.x
		b.elevator = _rig_command.y
		b.rudder = _rig_command.z
		b.flap_angle = _rig_command.w
		notify(model.error)
	b.evaluate()
	panel.rebuild()


func _glider() -> bool:
	# O GLB original acompanha o pacote, inclusive os metadados dos eixos.
	var path := "res://art/plane/planador.glb"
	if not OS.has_feature("editor"):
		path = OS.get_executable_path().get_base_dir().path_join("modelos/planador.glb")
	if not import_glb(path): return false
	panel.kind = 3
	stage.model.title = "Planador"
	if not _frozen_flow:
		bench.speed = 32.
		bench.incidence = deg_to_rad(6.)
		bench.equilibrate()
	_tab(2)
	if not _frozen_flow: notify("Planador de ensaio   ·   Mova os comandos para testar o GLB articulado.")
	return true


func import_glb(path: String) -> bool:
	if not stage.model.load_glb(path):
		notify(stage.model.error)
		return false
	_installation = LabPanel.Mount.new(path)
	_install(false)
	return true


func _prepare_import(path: String, edit := false) -> void:
	var direct := not edit and path.get_extension().to_lower()=="glb"
	var pending := direct and ImportCAD.is_large(path)
	if direct and not pending and import_glb(path): return
	_tab(5)
	panel.mount = LabPanel.Mount.new(path)
	if edit and _installation:
		panel.mount.up = _installation.up
		panel.mount.front = _installation.front
		panel.mount.unit = _installation.unit
	panel.rebuild()
	if pending: _apply_import()


func _apply_import() -> void:
	var config := panel.mount
	if not config or cad.busy(): return
	if ImportCAD.is_large(config.path):
		_change_context()
		message_s = 0.
		if not cad.start(config.path,config.METRES[config.unit],config.rotation()): notify(cad.error)
		return
	var model := stage.model
	if not model.load_geometry(config.path,config.METRES[config.unit],config.rotation()):
		notify(model.error)
		return
	_installation = config
	_install(false)


func _drop(paths: PackedStringArray) -> void:
	if sequence.active or scan or manual or cut or _entry or _in_dialog or cad.busy(): return
	if paths.size()!=1 or paths[0].get_extension().to_lower() not in ["glb","obj","stl"]:
		notify("Arraste um único modelo GLB, OBJ ou STL.")
		return
	_prepare_import(paths[0])


func _finished_file(path := "") -> void:
	_in_dialog = false
	if not path.is_empty(): _prepare_import(path)


func _open_file() -> void:
	_change_context()
	if not _file:
		_file = FileDialog.new()
		_file.use_native_dialog = true
		_file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file.access = FileDialog.ACCESS_FILESYSTEM
		_file.add_filter("*.glb,*.obj,*.stl","Modelo 3D")
		_file.title = "Abrir modelo para ensaio"
		_file.file_selected.connect(_finished_file)
		_file.canceled.connect(_finished_file)
		add_child(_file)
	_in_dialog = true
	_file.popup_centered_ratio(.7)


func _edit(index: int) -> void:
	cancel_gesture()
	_entry = LineEdit.new()
	_entry.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_entry.add_theme_font_override("font",SEMI)
	_entry.add_theme_font_size_override("font_size",24)
	_entry.position = offset()+Vector2(224.,TOP+index*_row_step()-2.)
	_entry.size = Vector2(150.,45.)
	_entry.text = _num(panel.items[index].value,panel.items[index].digits)
	_entry.max_length = 14
	_entry.text_submitted.connect(_submit)
	add_child(_entry)
	_entry.grab_focus()
	_entry.select_all()


func _submit(text: String) -> void:
	var raw := text.strip_edges().replace(",",".")
	if raw.is_valid_float() and is_finite(raw.to_float()):
		_set_value(panel.cursor,raw.to_float())
	else:
		notify("Informe um número com vírgula ou ponto decimal.")
	_end_edit()


func _end_edit() -> void:
	if not _entry: return
	_entry.release_focus()
	_entry.queue_free()
	_entry = null


func _set_value(index: int, value: float) -> void:
	var item := panel.items[index]
	if item.id==&"diameter" and value>0. and value<3.:
		value = 3. if value>item.value else 0.
	panel.set_value(item,value)
	if panel.group==6:
		_probe_chosen = true
		return
	if panel.group==2 and bench.generic: _articulate()
	if item.id in [&"jet_span",&"jet_x",&"jet_y",&"jet_z",&"tilt",&"jet_yaw",&"area",&"disk"]:
		_follow_port()
	elif item.id in [&"diameter",&"span",&"chord"]:
		_restore_station()
	if item.id in [&"span",&"chord"] and stage.view>=4:
		stage.target = bench.bore_center
		stage.orbit(Vector2.ZERO)
	modified = true


func _restore_station(opening := false, remount := false) -> void:
	# O ensaio de perfuração começa no furo. Nas demais trocas, dar
	# preferência ao ponto escolhido, inclusive a uma coordenada livre.
	var probe := panel.probe
	if not opening:
		if probe.name_=="Livre": return
		# Ao comparar dois ensaios com a sonda aberta, manter a mira
		# na mesma fração do disco, mesmo que a entrada tenha sido por F2.
		if panel.group==6 and probe.name_=="Hélice" and _auto_propeller():
			_follow_port()
			return
		if _probe_chosen and probe.anchors(bench).has(probe.name_):
			if remount: _follow_port()
			elif probe.name_=="Abertura": probe.place(bench)
			return
	_probe_chosen = false
	if bench.bore_diameter>0.: probe.place(bench)
	elif not bench.jets.is_empty():
		var index := mini(panel.jet_id,bench.jets.size()-1)
		probe.place(bench,index-bench.jets.size())
	else: probe.name_ = ""


func _follow_port() -> void:
	var name_ := panel.probe.name_
	if name_!="Hélice" and not name_.begins_with("Jato") and not name_.begins_with("Admissão"): return
	var i := panel.probe.anchors(bench).keys().find(name_)
	if i>=0: panel.probe.place(bench,i)
	else: panel.probe.name_ = ""


func _activate(item: Dictionary, delta := 1) -> void:
	var b := bench
	match item.id:
		&"mode": b.gas_mode = wrapi(b.gas_mode+delta,0,4)
		&"archive":
			_change_context()
			_in_dialog = true
			archive.open([_slot_info(0),_slot_info(1),_slot_info(2)],series.active)
			return
		&"still":
			b.speed = 0.
			b.gust = 0.
		&"apply_air":
			app.sortie.free_air = {} if panel.applied else b.profile()
			panel.applied = not app.sortie.free_air.is_empty()
			notify("Referência aplicada ao voo livre desta sessão." if panel.applied else "Voo livre com atmosfera padrão.")
		&"neutral":
			b.elevator = 0.
			b.aileron = 0.
			b.rudder = 0.
			b.flap_angle = 0.
			if b.generic: _articulate()
		&"trim":
			if Scan.new().trim(b):
				notify("Ajustados profundor, fluxo vertical e manete. Saldo longitudinal e arfagem próximos de zero.")
			else: notify("Sem equilíbrio possível. Confira a velocidade, a hélice, o vento de frente e as rajadas.")
		&"drive":
			_change_context()
			var kind := wrapi(b.drive+delta,1 if b.generic else 0,4)
			b.set_drive(kind)
			_restore_station(false,true)
		&"ignition": b.ignition = not b.ignition
		&"ignition_r": b.ignition_r = not b.ignition_r
		&"equilibrate": b.equilibrate()
		&"positioning":
			_change_context()
			panel.positioning = not panel.positioning
			panel.cursor = 0
			panel.rebuild()
			return
		&"tuning":
			_change_context()
			panel.tuning = not panel.tuning
			panel.cursor = 0
			panel.rebuild()
			return
		&"jet_id":
			panel.jet_id = 1-panel.jet_id
			_restore_station()
		&"factory":
			if b.drive==Lab.PISTON: b.f.rotor = Lab.Propeller.Mount.new()
			else: b.jets[panel.jet_id].copy_specs(Lab.Jet.new())
			b.equilibrate()
			_follow_port()
		&"thermal":
			_change_context()
			panel.thermal = not panel.thermal
			panel.cursor = 0
			panel.rebuild()
			return
		&"valve":
			if b.interlock: notify("Repare o motor para liberar o combustível.")
			else: b.valve = not b.valve
		&"pump": b.pump = not b.pump
		&"rupture":
			if b.rupture_s<0.: b.rupture_line()
			else: b.service()
		&"cold": b.service(true)
		&"repair":
			b.set_hole(0.)
			_restore_station()
		&"compare_hole":
			if b.bore_diameter==0.:
				notify("A asa está íntegra. Defina o diâmetro da abertura para comparar.")
				return
			var diameter := b.bore_diameter
			b.set_hole(0.)
			mark_reference()
			b.set_hole(diameter)
			open_scan()
			return
		&"inspect",&"below":
			if b.bore_diameter==0.: notify("A asa está íntegra. Aumente o diâmetro do furo para inspecionar.")
			else:
				stage.vector_mode = 0
				stage.reset_view(4 if item.id==&"inspect" else 5)
			return
		&"trainer":
			_trainer()
			return
		&"glider":
			_glider()
			return
		&"dimensions":
			_change_context()
			panel.dimensions = not panel.dimensions
			panel.cursor = 0
			panel.rebuild()
			return
		&"default_dimensions":
			b.ref_area = b.lifting.area if b.lifting else b.generic.area
			b.ref_length = b.lifting.chord if b.lifting else b.diameter
		&"kind":
			var cycle := [0,1,3]
			var start := maxi(0,cycle.find(panel.kind))
			var pick: int = cycle[wrapi(start+delta,0,cycle.size())]
			if panel.kind==2 and delta>0: pick = 0
			match pick:
				0: _trainer()
				1:
					stage.model.make_canopy()
					_install(true)
				3: _glider()
			return
		&"import":
			_open_file()
			return
		&"remount":
			if _installation: _prepare_import(_installation.path,true)
			return
		&"cancel":
			_tab(5)
			return
		&"mount":
			_apply_import()
			return
		&"units",&"upright",&"nose":
			if item.id==&"units": panel.mount.unit = wrapi(panel.mount.unit+delta,0,panel.mount.UNITS.size())
			else: panel.mount.orient(item.id==&"upright",delta)
			panel.rebuild()
			return
		&"station",&"axis":
			var probe := panel.probe
			_probe_chosen = true
			if item.id==&"axis": probe.axis = wrapi(probe.axis+delta,0,3)
			else:
				var index := probe.anchors(b).keys().find(probe.name_)
				if index<0 and delta<0: index = 0
				probe.place(b,index+delta)
				if stage.view>=4 and probe.name_!="Abertura": stage.reset_view()
			panel.rebuild()
			return
		&"profile":
			if not app._automated: save_profile()
			return
	b.evaluate()
	panel.rebuild()
	if item.id!=&"apply_air": modified = true


func _nav(x: int,y: int, fast := false) -> void:
	if manual: return
	if scan:
		chart = wrapi(chart+y,0,3)
		selected = clampi(selected+x*(5 if fast else 1),0,scan.angles.size()-1)
		return
	# Preservar a linha de origem e não repetir a passagem entre painéis.
	if station_focus>=0:
		if y:
			station_focus = -1
			_held = Vector2i.ZERO
		else: station_focus = wrapi(station_focus+x,0,stage.wing_loads.size()/2)
		return
	if tool_focus>=0:
		if y:
			tool_focus = -1
			_held = Vector2i.ZERO
		else: tool_focus = wrapi(tool_focus+x,0,TOOLS.size())
		return
	if app.pilot.prefer_pad and (details or _station_panel()) and (panel.cursor+y<0 or panel.cursor+y>=panel.items.size()):
		if details: tool_focus = 0
		else: station_focus = stage.wing_station
		_held = Vector2i.ZERO
		return
	panel.cursor = wrapi(panel.cursor+y,0,panel.items.size())
	if not x: return
	var item := panel.items[panel.cursor]
	if item.type==&"number": _set_value(panel.cursor,item.value+item.step*x*(10 if fast else 1))
	elif item.type==&"choice": _activate(item,x)


func _action(key: String,index := 0) -> void:
	if wide and key in ["flow","vector"]: mode_s = 3.
	match key:
		"sequence": _open_sequence()
		"wide": _change_context(not wide)
		"details":
			details = true if wide else not details
			_change_context()
		"pause": paused = not paused
		"back","dismiss":
			if tool_focus>=0 or station_focus>=0:
				cancel_gesture()
				return
			if wide:
				_change_context()
				return
			_change_context()
			if manual: manual = false
			elif scan: scan = null
			elif panel.mount: _tab(5)
			else: close()
		"preset": select(index)
		"tab": _tab(index)
		"slice":
			if panel.group!=6: _tab(6)
			_change_context()
			if panel.probe.name_=="Hélice":
				cut_metric = 1
				_open_cut(1)
			else: _open_cut()
		"probe":
			if panel.group==6:
				_tab(_return_group)
				panel.cursor = mini(_return_cursor,panel.items.size()-1)
			else: _tab(6)
		"camera": stage.reset_view((stage.view+1)%(6 if bench.bore_diameter>0. else 4))
		"reset": stage.reset_view()
		"flow":
			if not stage.trails.active:
				stage.trails.active = true
				stage.trails.dense = false
			elif stage.trails.dense: stage.trails.active = false
			else: stage.trails.dense = true
		"labels": stage.show_labels = not stage.show_labels
		"grid": stage.draw_grid = not stage.draw_grid
		"vector":
			if station_focus>=0: cancel_gesture()
			stage.next_vectors()
		"scale":
			if not stage.proportional:
				stage.proportional = true
			else:
				stage.proportional = false
				stage.factor = {1.:.5,.5:.25,.25:2.,2.:1.}.get(stage.factor,1.)
		"rate": speed_index = (speed_index+1)%SPEEDS.size()
		"reference":
			mark_reference()
			notify(BASE_NOTICE)
		"scan": open_scan()
		"series":
			if not app._automated: _record_series()
		"chart": chart = index
		"csv":
			if not app._automated: save_csv()
		"folder":
			if export_path!="" and not app._automated: OS.shell_open(export_path)
		"item":
			var item := panel.items[panel.cursor]
			if item.type==&"number":
				if not app.pilot.prefer_pad: _edit(panel.cursor)
			else: _activate(item)


func _slide(pos: Vector2) -> void:
	if _drag_row<0 or _drag_row>=panel.items.size() or panel.items[_drag_row].type!=&"number":
		cancel_gesture()
		return
	var item := panel.items[_drag_row]
	var value := lerpf(item.low,item.high,clampf((pos.x-LEFT)/WIDTH,0.,1.))
	_set_value(_drag_row,snappedf(value,item.step))


func _mouse(event: InputEventMouse) -> void:
	pointer = event.position-offset()
	if event is InputEventMouseMotion:
		match _drag:
			"slider": _slide(pointer)
			"pan": stage.pan(event.relative*Vector2(vp.size)/camera_rect().size)
			"orbit": stage.orbit(event.relative*.0065)
			"probe": _move_probe(pointer)
		if _drag in ["pan","orbit"] and not event.relative.is_zero_approx(): moving_s = .42
		if scan_done and scan and PLOT.has_point(pointer):
			selected = roundi((scan.samples.size()-1)*(pointer.x-PLOT.position.x)/PLOT.size.x)
		return
	if not event is InputEventMouseButton: return
	if not event.pressed:
		if event.button_index==_pan_button: _drag = ""
		return
	var wheel := int(event.button_index==MOUSE_BUTTON_WHEEL_UP)-int(event.button_index==MOUSE_BUTTON_WHEEL_DOWN)
	if wheel and scan:
		_nav(wheel,0)
		return
	for h in hits:
		if not h.rect.has_point(pointer): continue
		if h.key=="item":
			if h.index>=panel.items.size(): return
			panel.cursor = h.index
			if wheel:
				_nav(wheel,0,event.shift_pressed)
				return
			var item := panel.items[panel.cursor]
			if item.type==&"number":
				if event.button_index==MOUSE_BUTTON_LEFT:
					if event.double_click: _edit(panel.cursor)
					elif pointer.y-h.rect.position.y>33.:
						_drag = "slider"
						_pan_button = event.button_index
						_drag_row = panel.cursor
						_slide(pointer)
				return
		if event.button_index==MOUSE_BUTTON_LEFT: _action(h.key,h.index)
		return
	if manual or scan: return
	if camera_rect().has_point(pointer):
		if wheel:
			stage.zoom(-.117*wheel)
			moving_s = .42
		else:
			_pan_button = event.button_index
			if not sequence.active and panel.group==6 and _pan_button==MOUSE_BUTTON_LEFT and _project(panel.probe.point).distance_to(pointer)<32.:
				_drag = "probe"
			else: _drag = "pan" if _pan_button==MOUSE_BUTTON_MIDDLE else "orbit"


func _key(event: InputEventKey) -> void:
	if event.keycode==_wake_key:
		if event.pressed and event.echo: return
		_wake_key = KEY_NONE
	if not event.pressed: return
	# O primeiro comando de navegação revela a seleção sem ajustar um
	# controle oculto. A câmera e os atalhos de exibição continuam ativos.
	if wide and event.keycode in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_TAB,KEY_ENTER,KEY_KP_ENTER]:
		_change_context()
		_wake_key = event.keycode
		return
	match event.keycode:
		KEY_UP: _nav(0,-1)
		KEY_DOWN: _nav(0,1)
		KEY_LEFT: _nav(-1,0,event.shift_pressed)
		KEY_RIGHT: _nav(1,0,event.shift_pressed)
	if event.echo: return
	match event.keycode:
		KEY_ESCAPE,KEY_BACKSPACE: _action("back")
		KEY_ENTER,KEY_KP_ENTER: _action("dismiss" if manual else ("csv" if scan else "item"))
		KEY_F1:
			if not scan:
				_change_context()
				manual = not manual
		_:
			if manual or scan: return
			match event.keycode:
				KEY_Z: _action("wide")
				KEY_I: _action("details")
				KEY_TAB: _tab(panel.group+(-1 if event.shift_pressed else 1))
				KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6: select(event.keycode-KEY_1)
				KEY_SPACE: _action("pause")
				KEY_R: _action("reset")
				KEY_C: _action("camera")
				KEY_V: _action("vector")
				KEY_F: _action("flow")
				KEY_F2: _action("probe")
				KEY_F3: _action("sequence")
				KEY_M: _action("slice")
				KEY_G: _action("grid")
				KEY_B: _action("reference")
				KEY_P: _action("scan")
				KEY_H: _action("labels")
				KEY_T: _action("rate")
				KEY_E: _activate({"id":&"equilibrate"})
				KEY_L: _action("series")
				KEY_X: _action("scale")


func _pad(event: InputEventJoypadButton) -> void:
	if event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		# Ao combinar L1/R1 com Cruz não trocar a aba de origem.
		var direction := -1 if event.button_index==JOY_BUTTON_LEFT_SHOULDER else 1
		if not scan and not manual:
			if event.pressed:
				_shoulder = direction
				_shoulder_s = 0.
			elif _shoulder==direction:
				if wide: _change_context()
				else: _tab(panel.group+direction)
		return
	var dirs := {JOY_BUTTON_DPAD_LEFT:Vector2i.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2i.RIGHT,
		JOY_BUTTON_DPAD_UP:Vector2i.UP,JOY_BUTTON_DPAD_DOWN:Vector2i.DOWN}
	if dirs.has(event.button_index):
		if wide and event.pressed:
			_change_context()
			return
		_held = dirs[event.button_index] if event.pressed else Vector2i.ZERO
		_repeat = .35
		if event.pressed: _nav(_held.x,_held.y)
		return
	if not event.pressed: return
	match event.button_index:
		JOY_BUTTON_B: _action("back")
		JOY_BUTTON_TOUCHPAD:
			if not scan:
				_change_context()
				manual = not manual
		JOY_BUTTON_A:
			if manual: _action("dismiss")
			elif scan: _action("csv")
			elif _shoulder:
				_action("reference" if _shoulder<0 else "scan")
				_shoulder = 0
			elif wide: _change_context()
			elif station_focus>=0: cancel_gesture()
			elif tool_focus>=0: _action(TOOLS[tool_focus])
			else: _action("item")
		_:
			if manual or scan: return
			match event.button_index:
				JOY_BUTTON_START: _action("pause")
				JOY_BUTTON_Y:
					if _shoulder: _action("wide" if _shoulder>0 else "details")
					else: _action("camera")
				JOY_BUTTON_X:
					if _shoulder<0:
						_shoulder = 0
						_action("series")
					elif _shoulder>0: _action("slice")
					else: _action("vector")
				JOY_BUTTON_RIGHT_STICK: _action("reset")
				JOY_BUTTON_LEFT_STICK: _action("flow")
				JOY_BUTTON_BACK:
					if _shoulder<0:
						_shoulder = 0
						_action("sequence")
					else: select((scenario+1)%6)


func _open_sequence() -> void:
	if not from_review or sample_s<0. or bench.generic or panel.mount:
		notify("Abra o túnel a partir de Dados do voo para rever a sequência.")
		return
	if series.active:
		notify("Encerre a gravação da série antes de rever o voo.")
		return
	if not sequence.open(app.recorder,app.review.telemetry.delta.mark,roundi(sample_s*sequence.HZ)):
		notify("Este trecho da caixa-preta não está disponível.")
		return
	# A bancada de trabalho fica intocada. Só Congelar troca o modelo de
	# medição e a condição do painel. A base de comparação é independente.
	_before_sequence = {"bench":bench,"paused":paused,"wide":wide,"active":stage.trails.active,"dense":stage.trails.dense}
	for field in SEQUENCE_VIEW: _before_sequence[field] = stage.get(field)
	bench = sequence.bench
	stage.bench = bench
	paused = true
	message_s = 0.
	_change_context(true)
	stage.sync(0.)


func _end_sequence(hold: bool) -> void:
	var prior := _before_sequence
	if hold:
		sample_s = sequence.tick/float(sequence.HZ)
		paused = true
		modified = false
		scenario = -1
		_carry = 0.
		panel.b = bench
		panel.rebuild()
		_restore_station(bench.bore_diameter>0. and panel.probe.name_!="Livre",true)
		if panel.group==6 and panel.probe.name_.is_empty(): panel.probe.place(bench)
		if bench.drive==Lab.BARE: notify("Condição congelada sem propulsão. O conjunto se soltou no voo.")
		elif not sequence.exact: notify("Condição congelada. Ar limitado à faixa da bancada.")
		else: notify("Condição congelada. Ajuste o ensaio ou marque outra base.")
	else:
		bench = prior.bench
		stage.bench = bench
		paused = prior.paused
		for field in SEQUENCE_VIEW: stage.set(field,prior[field])
		stage.trails.active = prior.active
		stage.trails.dense = prior.dense
		stage.orbit(Vector2.ZERO)
	sequence.close()
	_change_context(false if hold else prior.wide)
	_before_sequence.clear()
	if panel.group==6: _probe_sample()
	stage.sync(0.)
	queue_redraw()


func _sequence_action(key: String,at := 0) -> void:
	if not sequence.active: return
	match key:
		"pause": sequence.toggle()
		"rate": sequence.change_rate()
		"seek": sequence.seek(at)
		"cancel","hold":
			_end_sequence(key=="hold")
			return
	paused = not sequence.playing
	queue_redraw()


func _sequence_input(event: InputEvent) -> void:
	if event is InputEventMouse: pointer = event.position-offset()
	if sequence_ui.handle(self,event): return
	# Deixar somente as funções de visualização chegarem à bancada.
	if event is InputEventMouse:
		_mouse(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R: _action("reset")
			KEY_C: _action("camera")
			KEY_V: _action("vector")
			KEY_F: _action("flow")
			KEY_G: _action("grid")
			KEY_H: _action("labels")
			KEY_X: _action("scale")
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_Y: _action("camera")
			JOY_BUTTON_X: _action("vector")
			JOY_BUTTON_RIGHT_STICK: _action("reset")
			JOY_BUTTON_LEFT_STICK: _action("flow")


func _archive_input(event: InputEvent) -> void:
	if event is InputEventMouse: pointer = event.position-offset()
	var action := archive.handle(event,pointer)
	if action==&"": return
	var notice := ""
	if action==&"save":
		archive.message = _save_slot(archive.slot)
		notice = "Condição salva no espaço %d." % (archive.slot+1)
	elif action==&"restore":
		archive.message = _restore_slot(archive.slot)
		notice = "Condição %d restaurada. Ensaio pausado." % (archive.slot+1)
	if action!=&"back" and not archive.message.is_empty(): return
	archive.visible = false
	_in_dialog = false
	_change_context()
	if not notice.is_empty(): notify(notice)


func handle(event: InputEvent) -> void:
	if sequence.active:
		_sequence_input(event)
		return
	if archive.visible:
		_archive_input(event)
		return
	if _in_dialog: return
	if (tool_focus>=0 or station_focus>=0) and (event is InputEventMouseButton or event is InputEventKey) and event.pressed:
		cancel_gesture()
	if cad.busy():
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE: cad.cancel()
		if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_B: cad.cancel()
		if event is InputEventMouse:
			pointer = event.position-offset()
			if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and CANCEL_IMPORT.has_point(pointer): cad.cancel()
		return
	if cut:
		if event is InputEventMouse: _cut_mouse(event)
		elif event is InputEventKey: _cut_key(event)
		elif event is InputEventJoypadButton: _cut_pad(event)
		elif event is InputEventJoypadMotion: _cut_axis(event)
		return
	if _entry:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			_end_edit()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and not _entry.get_global_rect().has_point(event.position):
			_submit(_entry.text)
		return
	if event is InputEventMouse: _mouse(event)
	elif event is InputEventKey:
		_key(event)
		if _entry: get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton: _pad(event)


func _draw() -> void:
	super._draw()
	if archive.visible:
		archive.draw(self)
		return
	if not cad.busy(): return
	hits.clear()
	draw_rect(Rect2(-offset(),size),Color(DEEP,.80))
	draw_rect(Rect2(553,369,814,310),BLUE)
	_line(553,369,814,MINT,4.)
	_txt(cad.status(),606,448,39,PAPER,TALL)
	_right(str(roundi(cad.progress()*100.))+" %",1315,448,30,MINT)
	_txt(panel.mount.name_short(),606,501,23,DIM)
	_line(606,540,708,RULE,6.)
	_line(606,540,708*cad.progress(),MINT,6.)
	_button("cancel_import","Cancelar   ·   "+("Círculo" if app.pilot.prefer_pad else "Esc"),
		CANCEL_IMPORT.position.x,CANCEL_IMPORT.position.y,CANCEL_IMPORT.size.x,CANCEL_IMPORT.size.y)


func _slot_info(index: int) -> Dictionary:
	return Conditions.info(slot_folder,index)


func _save_slot(index: int) -> String:
	if cad.busy(): return "Aguarde a montagem do modelo."
	var data := Conditions.capture(bench,panel.kind,stage.model.setup_id,stage.model.title)
	return Conditions.save(slot_folder,index,data)


func _restore_slot(index: int) -> String:
	if series.active: return "Encerre a série antes de restaurar uma condição."
	if cad.busy(): return "Aguarde a montagem do modelo."
	var data := Conditions.load_slot(slot_folder,index)
	if data.is_empty(): return Conditions.INVALID
	if data.kind==2 and (panel.kind!=2 or stage.model.setup_id!=data.id):
		return Conditions.WRONG_MODEL
	if data.kind!=panel.kind:
		match data.kind:
			0: _trainer()
			1:
				stage.model.make_canopy()
				_install(true)
			3:
				if not _glider(): return "Não foi possível montar o planador."
	var error := Conditions.restore(bench,data,panel.kind,stage.model.setup_id)
	if not error.is_empty(): return error
	# Abrir parado mantém a fase da rajada e os transientes dos eixos.
	# Reter a base atual permite comparar dois espaços salvos.
	paused = true
	_carry = 0.
	scenario = -1
	sample_s = -1.
	modified = true
	if bench.generic: _articulate()
	_restore_station(bench.bore_diameter>0.,true)
	if stage.view>=4 and bench.bore_diameter<=0.: stage.reset_view()
	_tab(0)
	return ""
