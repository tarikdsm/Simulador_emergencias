extends Node3D
## Composition root. The model runs at 120 Hz and knows nothing about menus or rendering.

const Region = preload("res://world/region.gd")
const Landscape = preload("res://world/landscape.gd")
const Scenery = preload("res://world/scenery.gd")
const Forest = preload("res://world/forest.gd")
const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Settings = preload("res://play/settings.gd")
const Commands = preload("res://play/commands.gd")
const Trainer = preload("res://aircraft/trainer.gd")
const Chase = preload("res://play/view.gd")
const FlightSound = preload("res://audio/flight_sound.gd")
const Menu = preload("res://ui/menu.gd")
const WindLab = preload("res://ui/tunnel.gd")
const HUD = preload("res://ui/hud.gd")
const Effects = preload("res://world/effects.gd")
const Benchmark = preload("res://bench/benchmark.gd")

var region := Region.new()
var landscape := Landscape.new()
var scenery := Scenery.new()
var forest := Forest.new()
var camera := Chase.new()
var plane := Trainer.new()
var sortie := Sortie.new(region)
var cfg := Settings.new()
var pilot := Pilot.new()
var controls := Commands.new()
var recorder := preload("res://play/recorder.gd").new()
var review := preload("res://ui/review.gd").new()
var sound := FlightSound.new()
var menu := Menu.new()
var tunnel: WindLab
var _lab_jobs: Dictionary[int,RefCounted] = {}
var _lab_groups: Dictionary[int,RefCounted] = {}
var hud := HUD.new()
var effects := Effects.new()
var flock := preload("res://world/flock.gd").new()
var meteor_fx := preload("res://world/meteor_fx.gd").new()
var hazard_fx := preload("res://world/hazard_fx.gd").new()
var _bench: Benchmark
var _pose := Transform3D.IDENTITY
var _display_clock := 0.0
var _ready_for_flight := false
var _last_ice := -1.
var _has_result := false
var _test_phase := &""
var _intro_center := Vector3(-910.,410.,-2220.)
var _automated := false
var launcher


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_automated = "--benchmark" in args or "--test" in args
	cfg.write_enabled = not _automated
	menu.library.files.write_enabled = not _automated
	sortie.cases.write_enabled = cfg.write_enabled
	sortie.cases.load_slots()
	cfg.load_from_disk(pilot)
	if _automated:
		for arg in args:
			if arg in ["--quality=0", "--quality=1", "--quality=2"]:
				cfg.quality = arg.trim_prefix("--quality=").to_int()
	pilot.connect_pad()
	Input.joy_connection_changed.connect(_gamepad_changed)
	for node in [landscape,scenery,forest,camera,plane,sound]:
		add_child(node)
	plane.environment = region
	if launcher:
		launcher.stage(.5,"Montando a serra")
		await get_tree().process_frame
	landscape.build(region)
	if launcher:
		launcher.stage(.63,"Preparando o aeródromo e as fazendas")
		await get_tree().process_frame
	scenery.build(region,landscape.terrain_material.get_shader_parameter("elevation"),forest)
	forest.sun = landscape.sun
	if launcher:
		launcher.stage(.76,"Distribuindo a vegetação")
		await get_tree().process_frame
	forest.build(region)
	add_child(effects)
	effects.bind_windows(plane.parts.Windows)
	add_child(flock)
	add_child(meteor_fx)
	add_child(hazard_fx)
	hazard_fx.bind(plane,landscape)
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.set_elevation(landscape.terrain_material.get_shader_parameter("elevation"))
	ui.add_child(menu)
	menu.bind(self)
	apply_settings(false)
	home()
	if launcher:
		launcher.stage(1.,"Verificando os comandos")
		await get_tree().process_frame
		launcher.finish(self)
		launcher = null
	_ready_for_flight = true
	if "--benchmark" in args:
		_bench = Benchmark.new()
		_bench.context = {"scene": "game", "quality": cfg.quality}
		add_child(_bench)
	print("Serra do Vento | ", forest.tree_count," árvores | controle ", Input.get_joy_name(pilot.pad) if pilot.pad >= 0 else "teclado")
	if _automated and "--smoke" in args:
		for i in 10: await get_tree().process_frame
		menu.library.open(menu,false)
		menu.accept()
		menu.library.finish(menu,true)
		if menu.screen!="review" or review.impact_tick<1 or sortie.f.perforation.w!=0.:
			printerr("DEMO OPEN ",menu.library.files.error)
			get_tree().quit(3)
			return
		review._jump(self,review.impact_tick)
		if sortie.f.perforation.w<.249:
			get_tree().quit(4)
			return
		review._action(self,12)
		review._action(self,13)
		if not tunnel or not tunnel.paused or tunnel.bench.bore_diameter<.49:
			get_tree().quit(8)
			return
		await get_tree().process_frame
		tunnel._open_sequence()
		if not tunnel.sequence.active or tunnel.sequence.tick!=review.impact_tick:
			get_tree().quit(22)
			return
		tunnel._sequence_action("seek",review.impact_tick-1)
		if tunnel.bench.bore_diameter!=0. or sortie.f.perforation.w<.249:
			get_tree().quit(23)
			return
		tunnel._sequence_action("pause")
		tunnel.physics(recorder.DT)
		if tunnel.bench.bore_diameter<.49:
			get_tree().quit(24)
			return
		tunnel._sequence_action("hold")
		if tunnel.sequence.active or not tunnel.paused or tunnel.panel.b!=tunnel.bench:
			get_tree().quit(25)
			return
		print("SEQUENCE_READY")
		close_tunnel()
		if menu.screen!="review" or recorder.tick!=review.impact_tick:
			get_tree().quit(9)
			return
		print("SAMPLE_READY")
		review._action(self,14)
		review._action(self,15)
		await get_tree().process_frame
		var seat := sortie.f.occupant
		if menu.screen!="occupant" or recorder.trace.values(recorder.tick).size()!=recorder.trace.CHANNELS or (
				absf(recorder.trace.load_g(recorder.tick,seat.HEAD)-seat.acceleration(seat.HEAD).length())>.0001):
			get_tree().quit(15)
			return
		menu.back()
		if menu.screen!="review" or recorder.tick!=review.impact_tick:
			get_tree().quit(16)
			return
		print("PILOT_READY")
		review._jump(self,recorder.end)
		if sortie.final_state!="Missão cumprida" or not sortie.at_runway():
			get_tree().quit(5)
			return
		print("EXAMPLE_READY")
		review._action(self,7)
		if not _check_studies():
			printerr("Falha ao revisar o exemplo ",menu.library.files.demo," ",menu.library.files.error)
			get_tree().quit(19)
			return
		print("STUDIES_READY")
		open_tunnel()
		tunnel.select(5)
		var flow_ready := false
		for i in 420:
			await get_tree().process_frame
			var field := tunnel.stage.trails.field
			if field and field.kinds.count(field.LEAK)==7:
				flow_ready = true
				break
		if not flow_ready or tunnel.bench.f.hole_flow_m3s<=0. or tunnel.bench.f.position!=Vector3.ZERO:
			printerr("TUNNEL failed")
			get_tree().quit(6)
			return
		tunnel._activate({"id":&"compare_hole"})
		for i in 5: await get_tree().process_frame
		if not tunnel.scan_done or tunnel.scan.current.lift_n>=tunnel.reference.lift_n:
			get_tree().quit(7)
			return
		if "--smoke-models" in args:
			tunnel._action("dismiss")
			tunnel._tab(6)
			tunnel._action("slice")
			for i in 500:
				await get_tree().process_frame
				if tunnel.cut_ready: break
			tunnel._volume_action()
			for i in 2800:
				await get_tree().process_frame
				if tunnel._volume_task<0: break
			if not tunnel._projected() or tunnel._volume.lines.paths.is_empty() or (
					absf(tunnel._volume.bore_measured_m3s-tunnel.bench.f.hole_flow_m3s)>.001):
				printerr("Falha na projeção do túnel ",tunnel.message)
				get_tree().quit(17)
				return
			tunnel._toggle_spatial()
			tunnel._move_depth(1)
			for i in 5: await get_tree().process_frame
			if not tunnel.spatial or not tunnel.spatial.section.position.is_equal_approx(tunnel.cut.center):
				get_tree().quit(18)
				return
			tunnel._close_cut()
			print("VOLUME_READY")
			if not await _check_exhaust():
				printerr("Falha na projeção do escape ",tunnel.message)
				get_tree().quit(20)
				return
			print("JET_READY")
			var models := OS.get_executable_path().get_base_dir().path_join("modelos")
			for file in ["visitante.glb","placa.obj","placa.stl"]:
				tunnel._drop(PackedStringArray([models.path_join(file)]))
				if tunnel.panel.mount: tunnel._apply_import()
				var mounted := tunnel.stage.model
				if not tunnel.bench.generic or not mounted.error.is_empty() or mounted.title!=file.get_basename():
					printerr("Falha ao montar ",file," ",mounted.error)
					get_tree().quit(10)
					return
				if file!="visitante.glb" and mounted.bounds.size.distance_to(Vector3(2.,1.,0.))>.0001:
					get_tree().quit(11)
					return
				for i in 4: await get_tree().process_frame
			tunnel._glider()
			if tunnel.panel.kind!=3 or tunnel.panel.channels.size()!=4 or not tunnel.bench.lifting:
				printerr("Planador não encontrado ",tunnel.stage.model.error)
				get_tree().quit(12)
				return
			var before := tunnel.bench.force
			tunnel._set_value(3,25.)
			if tunnel.bench.force.distance_to(before)<1. or tunnel.bench.generic!=tunnel.stage.model.solver:
				get_tree().quit(13)
				return
			print("GLIDER_READY")
			tunnel._action("slice")
			for i in 500:
				await get_tree().process_frame
				if tunnel.cut_ready: break
			if not tunnel.cut_ready or tunnel.cut.samples==0:
				get_tree().quit(14)
				return
			tunnel._close_cut()
			print("SECTION_READY")
			if not _check_conditions(models):
				printerr("Falha ao reproduzir a condição do modelo ",tunnel.message)
				get_tree().quit(21)
				return
			print("CONDITIONS_READY")
			print("MODELS_READY")
		close_tunnel()
		print("TUNNEL_READY")
		depart(3)
		for i in 25: await get_tree().process_frame
		if sortie.elapsed<=0. or not menu.screen=="flight":
			get_tree().quit(2)
		else:
			print("FLIGHT_READY")
			get_tree().quit(0)


func _check_studies() -> bool:
	const Files := preload("res://play/archive.gd")
	const Seat := preload("res://sim/occupant.gd")
	var outcome := [Seat.State.WELL,Seat.State.WELL,Seat.State.DEAD,Seat.State.INJURED]
	for study in [Files.Demo.DIVE,Files.Demo.SMOKE,Files.Demo.CRASH]:
		menu._nav(1,0)
		menu.accept()
		menu.library.finish(menu,true)
		if menu.screen!="review" or menu.library.files.demo!=study or not recorder.practice: return false
		if study==Files.Demo.DIVE:
			if recorder.tick!=Files.DIVE_MINIMUM or review.telemetry.delta.mark!=Files.DIVE_REFERENCE: return false
			review._action(self,16)
			if not review.study: return false
			review.study.poll(true)
			if review.study.view.phase!="ready" or absf(review.study.total+22.87053)>.001: return false
			review._action(self,15)
			if review.study or recorder.tick!=Files.DIVE_MINIMUM: return false
			print("FORCES_READY")
		elif not review.telemetry.pilot: return false
		if study==Files.Demo.SMOKE:
			review._jump(self,10*recorder.HZ)
			var original := recorder._frame.capture()
			review._action(self,12)
			review._action(self,13)
			if not tunnel or not tunnel.paused or not tunnel.bench.carried_line or tunnel.bench.f.fire<=0.: return false
			tunnel.bench.valve = false
			for i in 3*recorder.HZ: tunnel.bench.step(recorder.DT)
			if tunnel.bench.f.fire>0. or tunnel.bench.extinguished_s<=0.: return false
			close_tunnel()
			if recorder.tick!=10*recorder.HZ or recorder._frame.capture()!=original: return false
			print("THERMAL_READY")
		review._jump(self,recorder.end)
		if sortie.f.occupant.state!=outcome[study]: return false
		if recorder.trace.values(recorder.tick).size()!=recorder.trace.CHANNELS: return false
		review._action(self,7)
	menu._nav(1,0)
	return menu.screen=="archive" and menu.library.files.demo==Files.Demo.LANDING


# Apenas na pasta temporária da cópia extraída pelo teste do pacote.
func _check_conditions(models: String) -> bool:
	tunnel.slot_folder = models.get_base_dir().path_join("ensaio-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	var glider := tunnel.bench.snapshot()
	if tunnel._save_slot(0)!="": return false
	var panel := {}
	for file in ["painel-integro.obj","painel-perfurado.obj","painel-integro.obj"]:
		tunnel._drop(PackedStringArray([models.path_join(file)]))
		if not tunnel.panel.mount: return false
		tunnel._apply_import()
		if tunnel.panel.kind!=2 or tunnel.stage.model.title!=file.get_basename(): return false
		if panel.is_empty():
			tunnel.bench.speed = 23.5
			tunnel.bench.evaluate()
			panel = tunnel.bench.snapshot()
			if tunnel._save_slot(1)!="": return false
		elif file=="painel-perfurado.obj":
			if tunnel._restore_slot(1)!=WindLab.Conditions.WRONG_MODEL: return false
		elif tunnel._restore_slot(1)!="" or tunnel.bench.snapshot()!=panel or not tunnel.paused: return false
	if tunnel._restore_slot(0)!="" or tunnel.panel.kind!=3 or tunnel.bench.snapshot()!=glider: return false
	return true


func _check_exhaust() -> bool:
	tunnel.select(1)
	tunnel._tab(3)
	var b := tunnel.bench
	b.set_drive(b.SINGLE_JET)
	b.throttle = 1.
	b.equilibrate()
	tunnel._tab(6)
	tunnel.panel.probe.place(b,-1)
	tunnel._probe_sample()
	tunnel.panel.rebuild()
	tunnel._open_cut(0)
	for i in 500:
		await get_tree().process_frame
		if tunnel.cut_ready: break
	if not tunnel.cut_ready: return false
	tunnel._volume_action()
	for i in 2800:
		await get_tree().process_frame
		if tunnel._volume_task<0: break
	if not tunnel._projected() or tunnel._volume.ports.size()!=1: return false
	var port := tunnel._volume.ports[0]
	var jet := b.jets[0]
	var ok := bool(port.resolved) and absf(port.measured_kg_s-jet.air_kg_s-jet.fuel_kg_s)<.000001
	tunnel._close_cut()
	return ok


func _gamepad_changed(_device: int,_connected: bool) -> void:
	if tunnel: tunnel.cancel_gesture()
	pilot.connect_pad()
	menu.queue_redraw()


func apply_settings(store := true) -> void:
	if store: cfg.save(pilot)
	sound.volume = pow(cfg.audio*.01,1.55)
	if DisplayServer.get_name() == "headless": return
	if not _automated:
		if cfg.fullscreen and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not cfg.fullscreen and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if cfg.vsync else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	vp.scaling_3d_scale = .8 if cfg.quality == 0 else 1.
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if cfg.quality == 0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.msaa_3d = Viewport.MSAA_4X if cfg.quality == 2 else (Viewport.MSAA_2X if cfg.quality == 1 else Viewport.MSAA_DISABLED)
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if cfg.quality == 0 else Viewport.SCREEN_SPACE_AA_DISABLED


func home() -> void:
	if tunnel: close_tunnel()
	menu.library.restore_settings(sortie)
	controls.clear()
	sound.reset()
	menu.show_page("home")
	region.hazards.reset()
	region.select_sky(0)
	region.clock = 0.
	region.wind_offset = Vector3.ZERO
	sortie.f.configure_air({})
	sortie.f.reset(_intro_center,94.,129.)
	plane.reset()
	if effects: effects.reset()
	_display_clock = 0.
	_showcase(0.0)
	_set_cursor(true)


func open_tunnel(from_review := false) -> void:
	if tunnel: return
	if from_review:
		if menu.screen!="review": return
		recorder.playing = false
	sound.reset()
	menu.show_page("tunnel")
	menu.visible = false
	hud.visible = false
	tunnel = WindLab.new()
	tunnel.app = self
	tunnel.from_review = from_review
	menu.get_parent().add_child(tunnel)
	_set_cursor(true)


func close_tunnel() -> void:
	if not tunnel: return
	var lab := tunnel
	tunnel = null
	lab.release_jobs(_lab_jobs)
	lab.stage.trails.release_group(_lab_groups)
	lab.get_parent().remove_child(lab)
	lab.queue_free()
	if lab.from_review:
		menu.back()
		sound.reset(sortie.f)
		return
	menu.show_page("home",Menu.HOME.find("Teste de vento"))


func _poll_lab_jobs(wait := false) -> void:
	# Grupos de trajetórias e tarefas individuais usam filas distintas.
	for id in _lab_groups.keys():
		if not wait and not WorkerThreadPool.is_group_task_completed(id): continue
		WorkerThreadPool.wait_for_group_task_completion(id)
		_lab_groups.erase(id)
	for id in _lab_jobs.keys():
		if not wait and not WorkerThreadPool.is_task_completed(id): continue
		WorkerThreadPool.wait_for_task_completion(id)
		var job := _lab_jobs[id]
		# O ensaio já fechou. Registrar a conclusão sem avisar outra bancada.
		if job is WindLab.CutExport: print("Teste de vento  ·  ",WindLab.export_notice(job))
		_lab_jobs.erase(id)


func _showcase(dt: float) -> void:
	_display_clock += dt
	var t := _display_clock
	var f := sortie.f
	f.time_s = t
	f.prop_angle = fposmod(-t * TAU * f.rpm / 60., TAU)
	region.clock = t
	f.position = _intro_center + Vector3(163.*sin(.086*t),12.*sin(t*.21),236.*sin(t*.05))
	f.basis = Basis(Vector3.UP, deg_to_rad(-129.+3.*sin(t*.094))) * Basis(Vector3.BACK,deg_to_rad(6.5+3.1*sin(t*.19)))
	plane.global_transform = Transform3D(f.basis, f.position)
	plane.sync(f,dt,false)
	camera.showcase(plane,t,menu.screen!="home")


func depart(id: int, repeat := false) -> void:
	if tunnel: close_tunnel()
	_last_ice = -1.
	if not repeat and not _automated: sortie.random_seed = randi()
	sound.reset()
	sortie.begin(id)
	controls.clear()
	camera.reset(cfg.start_cockpit)
	plane.reset()
	if effects: effects.reset()
	pilot.reset(sortie.f)
	if id==0 and sortie.origin==6: pilot.system_index = 4
	var previous := menu.library.reader.hold_frames(recorder)
	recorder.begin(sortie,pilot.command)
	menu.library.reader.discard_frames(previous)
	_pose = Transform3D(sortie.f.basis,sortie.f.position)
	plane.global_transform = _pose
	plane.sync(sortie.f,0.,camera.cockpit)
	camera.follow(sortie.f,plane,region,0.)
	menu.show_page("flight")
	_has_result = false
	_set_cursor(false)


func pause_game() -> void:
	menu.show_page("pause")
	_set_cursor(true)


func resume(overlay := &"") -> void:
	menu.show_page("flight")
	controls.overlay = overlay
	pilot.inhibit_brake = pilot.held(JOY_BUTTON_A) or pilot.key(KEY_SPACE)
	_set_cursor(false)


func _set_cursor(show_cursor: bool) -> void:
	if not _automated:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if show_cursor else Input.MOUSE_MODE_HIDDEN


func quit_game() -> void:
	cfg.save(pilot)
	get_tree().quit()


func _exit_tree() -> void:
	menu.library.drain()
	_poll_lab_jobs(true)
	review.poll_forces(true)
	recorder.trace.drain()


func _input(event: InputEvent) -> void:
	if not _ready_for_flight or _bench != null: return
	if event is InputEventJoypadButton:
		if event.device != pilot.pad: return
		pilot.prefer_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pilot.prefer_pad = false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		cfg.fullscreen = not cfg.fullscreen
		apply_settings()
		return
	if tunnel: tunnel.handle(event)
	elif menu.screen == "flight": controls.handle(event,self)
	elif menu.screen == "review": review.handle(event,self)
	else: menu.handle(event)


func _physics_process(dt: float) -> void:
	if tunnel:
		tunnel.physics(dt)
		return
	if not _ready_for_flight or menu.screen != "flight": return
	var f := sortie.f
	_pose = Transform3D(f.basis,f.position)
	var previous := f.occupant.state
	var cmd := pilot.command if _bench != null else pilot.sample(dt,controls.overlay!=&"faults")
	var start := Time.get_ticks_usec() if _bench != null else 0
	sortie.step(dt,cmd)
	recorder.record(cmd)
	if _bench != null: _bench.record_physics_step(Time.get_ticks_usec()-start, f.events)
	var h := region.hazards
	if h.hail_last_s>_last_ice+.11 and h.hail_last_s>f.time_s-.012 and h.hail_hit>.42:
		_last_ice = h.hail_last_s
		camera.shake = maxf(camera.shake,.073*h.hail_hit)
		if not _automated: pilot.shake(.22*h.hail_hit,.055)
	for event in f.events:
		var strength: float = event.severity
		sound.contact(event)
		if event.type == &"ignition":
			controls.notify("Fogo no motor  ·  Combustível vazou sobre o escape quente",5.)
		elif event.type == &"extinction":
			controls.notify("Chamas extintas  ·  A linha continua rompida",3.)
		elif event.type == &"failure" and event.part == &"fuel_line":
			controls.notify("Linha de combustível rompida no motor",3.)
		if event.type==&"damage" and event.kind==&"meteor":
			var shock := smoothstep(0.,7200.,sortie.meteor.spent_j)
			camera.shake = maxf(camera.shake,.68*shock)
			if not _automated: pilot.shake(.78*shock,.22)
			continue
		if event.type in [&"touchdown",&"crash",&"detach"]:
			camera.shake = maxf(camera.shake,strength)
			if not _automated: pilot.shake(strength,.2+strength*.36)
		elif event.type == &"damage" and strength > .065:
			camera.shake = maxf(camera.shake,strength*.7)
		if effects: effects.event(event,f)
	# Somente mudanças críticas ocupam a faixa de aviso já existente.
	var seat := f.occupant
	if previous!=seat.state:
		if seat.state==seat.State.DEAD:
			controls.notify("Piloto morto  ·  "+seat.CAUSES[seat.cause]+"  ·  Consulte o relatório",5.)
		elif seat.state==seat.State.UNCONSCIOUS:
			controls.notify("Piloto inconsciente  ·  "+seat.CAUSES[seat.cause],4.)
		elif previous==seat.State.UNCONSCIOUS:
			controls.notify("O piloto recobrou a consciência",2.5)
	if not _has_result and sortie.final_state == "Missão cumprida":
		var id := sortie.score_key()
		cfg.best[id] = minf(cfg.best.get(id,9999.), sortie.score())
		cfg.save(pilot)
		_has_result = true


func _sync_antialiasing(front: bool) -> void:
	# Temporal accumulation reduces tree shimmer, but smears moving needles
	# inside the aircraft. Keep only multisampling on the cockpit camera.
	var temporal := cfg.quality>0 and (front or not camera.cockpit)
	var vp := get_viewport()
	if vp.use_taa != temporal: vp.use_taa = temporal


func _process(dt: float) -> void:
	if not _ready_for_flight: return
	if menu.library.pending(): menu.library.finish(menu)
	if not _lab_jobs.is_empty() or not _lab_groups.is_empty(): _poll_lab_jobs()
	if review.study or not review._pending.is_empty(): review.poll_forces()
	if tunnel:
		tunnel.tick(dt)
		return
	var flying := menu.screen == "flight"
	var replaying := menu.screen == "review"
	var front := not flying and not replaying and menu.screen not in ["pause","report","occupant","store","replace"]
	if menu.screen in ["options","calibrate","credits"]:
		for item in menu.history:
			if item[0] == "pause": front = false
	var f := sortie.f
	if not replaying: menu.tick(dt)
	if front:
		_showcase(dt)
	elif replaying:
		review.update(dt,self)
	elif flying:
		controls.update(dt,self)
		var current := Transform3D(f.basis,f.position)
		var alpha := Engine.get_physics_interpolation_fraction()
		if _pose.origin.distance_squared_to(f.position) > 400.0: _pose = current
		plane.global_transform = _pose.interpolate_with(current,alpha)
		plane.sync(f,dt,camera.cockpit)
		camera.follow(f,plane,region,dt)
	if DisplayServer.get_name() != "headless": _sync_antialiasing(front)
	landscape.set_weather(region.weather,region.daylight)
	landscape.sync_water(f)
	landscape.update_view(camera.position,cfg.quality)
	scenery.update_view(camera.position,cfg.quality)
	scenery.approach.observe(plane.global_transform * Trainer.EYE)
	forest.reviewing = replaying
	forest.update_view(camera.position,cfg.quality)
	flock.sync(sortie,front)
	var live := flying or (replaying and recorder.playing)
	var rate: float = review.effective_rate if replaying else 1.
	hazard_fx.sync(f,region,camera,camera.cockpit,front,rate)
	if effects: effects.update(camera,f,region,dt,live,front,hazard_fx.local_rain)
	sound.locate(plane.global_transform,camera,dt,rate)
	sound.update(f,dt,camera.cockpit,region.weather==2,live,front,hazard_fx.local_rain,region.hazards.microburst)
	var lag := (1.-Engine.get_physics_interpolation_fraction())*recorder.DT if flying else 0.
	if replaying: lag = review.display_lag
	meteor_fx.sync(sortie.meteor,f,camera,front,rate,lag)
	if not front:
		var crossing := review.crossing_rate(recorder) if replaying else 1.
		sound.wing.sync(f,sortie.meteor,camera,camera.cockpit,dt,live,crossing,lag)
		sound.wing.weather(f,region.hazards,camera.cockpit,dt,live,rate)
	if hud:
		hud.visible = flying
		if flying: hud.refresh(sortie,pilot,cfg,camera.cockpit,controls.overlay,controls.fault,controls.toast,camera)


func benchmark_phase(phase: StringName) -> void:
	_test_phase = phase
	sortie.custom_failure = -1
	sortie.random_failures = false
	sortie.origin = 2
	sortie.custom_speed = 87.
	sortie.custom_height = 480.
	depart(5 if phase == &"cockpit" else 0)
	var f := sortie.f
	match phase:
		&"external": f.reset(Vector3(-1420.,443.,-1980.),107.,167.)
		&"cockpit": camera.reset(true)
		&"low": f.reset(Vector3(72.,26.,664.),95.,0.,55.,0)
		&"impact":
			f.reset(Vector3(152.,9.,480.),91.,0.,2050.,0)
			f.fail(&"engine")
	pilot.reset(f)
	recorder.begin(sortie,pilot.command)
	_pose = Transform3D(f.basis,f.position)
	plane.global_transform = _pose
