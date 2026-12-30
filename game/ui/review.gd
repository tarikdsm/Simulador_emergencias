extends RefCounted
## Optional timeline, flying the same scene from recorded input.
const Recorder = preload("res://play/recorder.gd")
const Reader := preload("res://play/archive_reader.gd")
const ForceInterval := preload("res://play/force_interval.gd")
const Pilot = preload("res://play/pilot.gd")
const GOLD := Color("ffb656")
const PAPER := Color("f5f3eb")
const INK := Color("091920")
const DIM := Color("abd2d3")
const SEMI := preload("res://art/fonts/Barlow-SemiBold.ttf")
const TALL := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const INSPECTION_RATE := .025

var incidents: Array[Dictionary] = []
var _contact_marks := PackedFloat32Array()
var seat_events := PackedVector4Array()
var original_cockpit := false
var original_look := Vector2.ZERO
var max_height := 0.
var _axis := 0.
var _stick_centered := false
var _mouse := Vector2.ZERO
var _drag := false
var _timeline := Rect2()
var _keys: Array[Rect2] = []
var impact_tick := -1
var inspecting := false
var underside := false
var penetration := preload("res://aircraft/penetration.gd").new()
var _contact := Vector3.ZERO
var _impact_key := Rect2()
var effective_rate := 1.
var display_lag := 0.
var from_library := false
var telemetry := preload("res://ui/review_data.gd").new()
var study: ForceInterval
var _pending: Array[ForceInterval] = []
var study_folder := "user://ensaios"
var quiet_s := 0.
var _fine := false
var _trigger := false


func crossing_rate(rec: Recorder) -> float:
	# Sound starts before contact. Use the playback speed *at* the crossing
	# to avoid firing a short cue at the beginning of the speed ramp.
	return INSPECTION_RATE if inspecting and rec.rate==0 else rec.RATES[rec.rate]


func resume_inputs(game) -> void:
	_axis = 0.
	_stick_centered = false
	_mouse = Vector2.ZERO
	_drag = false
	quiet_s = 0.
	_fine = game.pilot.axis(JOY_AXIS_TRIGGER_LEFT)>.45
	_trigger = game.pilot.axis(JOY_AXIS_TRIGGER_RIGHT)>.27


func open(game,stored := false,first_tick := -1) -> void:
	var rec: Recorder = game.recorder
	if rec.end <= rec.start: return
	_leave_study()
	from_library = stored
	telemetry.reset()
	resume_inputs(game)
	display_lag = 0.
	original_cockpit = game.camera.cockpit
	original_look = game.camera.look
	inspecting = false
	underside = false
	penetration.reset()
	_impact_key = Rect2()
	var stone = game.sortie.meteor
	impact_tick = roundi(stone.collision_s*rec.HZ)+1
	if impact_tick<rec.start or impact_tick>rec.end or stone.collision_s<0.: impact_tick = -1
	_contact = stone.hole_centre
	incidents = game.sortie.events.duplicate(true)
	seat_events = game.sortie.f.occupant.history.duplicate()
	_prepare_contacts(rec)
	# O evento da perfuração é registrado no começo do passo. Mostrar
	# o diâmetro a partir da primeira amostra em que a asa já tem o furo.
	if impact_tick>=0:
		for ev in incidents:
			if roundi(ev.t*rec.HZ)==impact_tick-1 and ev.what.begins_with("Asa perfurada"):
				ev.t = impact_tick*rec.DT
	if rec._crash>=0 and rec.context_tick(rec._crash)!=rec._crash:
		incidents.append({"t":rec._crash*rec.DT,"what":"Acidente"})
	max_height = 1.
	for mark in rec.marks: max_height = maxf(max_height,mark.height)
	game.menu.show_page("review")
	var start_at := rec.default_tick()
	if stored:
		start_at = rec.start
		if first_tick>=0: start_at = first_tick
		elif impact_tick>=0: start_at = impact_tick-3*rec.HZ
		else:
			if rec._crash>=rec.start: start_at = rec._crash-5*rec.HZ
			for event in incidents:
				var incident_tick := roundi(event.t*rec.HZ)
				if incident_tick>=rec.start:
					start_at = incident_tick-5*rec.HZ
					break
	# Preservar o fim do voo antes da primeira busca. Quando há contato,
	# reconstruir a travessia uma vez e ir direto ao instante de entrada.
	start_at = clampi(start_at,rec.start,rec.end)
	rec.open(impact_tick if impact_tick>=0 else start_at)
	if impact_tick>=0:
		penetration.sample(game.sortie.f,game.sortie.meteor,rec.DT)
		if start_at!=impact_tick: rec.seek(start_at)
	_place(game,true)


func _place(game,reset := false) -> void:
	var f = game.sortie.f
	game.plane.reset()
	game.sound.reset(f)
	game.effects.reset()
	game._pose = Transform3D(f.basis,f.position)
	game.plane.global_transform = game._pose
	var look: Vector2 = game.camera.look
	game.camera.reset(original_cockpit if reset else game.camera.cockpit)
	game.camera.look = original_look if reset else look
	game.plane.sync(f,0.,game.camera.cockpit)
	_observe(game,0.)


func _observe(game,dt: float) -> void:
	if inspecting:
		var r: Recorder = game.recorder
		game.camera.inspect_left(game.sortie.f,game.plane,game.region,_contact,(r.tick-impact_tick)*r.DT-display_lag,underside)
	else:
		game.camera.follow(game.sortie.f,game.plane,game.region,dt)


func _jump(game,at: int) -> void:
	_leave_study()
	game.recorder.playing = false
	game.recorder.scrub(at)
	_place(game)


func _leave_study() -> void:
	if not study: return
	study.cancel()
	if not study.poll(): _pending.append(study)
	study = null
	telemetry.forces = {}


func poll_forces(wait := false) -> void:
	if wait: _leave_study()
	if study: study.poll()
	for i in range(_pending.size()-1,-1,-1):
		if _pending[i].poll(wait): _pending.remove_at(i)


func _inspect_forces(game,rec: Recorder) -> void:
	if not telemetry.active or telemetry.delta.mark<0 or telemetry.delta.mark==rec.tick: return
	if study:
		match study.view.phase:
			"ready","error":
				if study.view.has("total"):
					study.save(study_folder)
					return
				_leave_study()
			"saved":
				if not game._automated: OS.shell_open(study.path.get_base_dir())
				return
			_: return
	rec.playing = false
	_drag = false
	_axis = 0.
	_stick_centered = false
	study = ForceInterval.new()
	if not study.launch(rec,telemetry.delta.mark,telemetry.delta.reference):
		study = null
		return
	telemetry.forces = study.view


func _action(game,action: int) -> void:
	var rec: Recorder = game.recorder
	quiet_s = 0.
	if study and action in [7,15]:
		_leave_study()
		return
	if action in [0,6,12,14]: _leave_study()
	match action:
		0:
			if rec.tick==rec.end: _jump(game,rec.start)
			rec.playing = not rec.playing
		1,2: _jump(game,rec.tick+(-1 if action==1 else 1)*rec.HZ)
		3,4: rec.rate = clampi(rec.rate+(-1 if action==3 else 1),0,rec.RATES.size()-1)
		5:
			game.camera.reset(false if inspecting else not game.camera.cockpit)
			inspecting = false
		6:
			if game.sortie.f.crashed: return
			from_library = false
			var pilot: Pilot = game.pilot
			pilot.reset(game.sortie.f)
			var reader: Reader = game.menu.library.reader
			var previous := reader.hold_frames(rec)
			pilot.command = rec.take_over()
			reader.discard_frames(previous,rec)
			pilot.command.starter = false
			pilot.trim_steps = roundi(pilot.command.trim*pilot.MAX_TRIM)
			game.controls.clear()
			game._has_result = true
			var was_inspecting := inspecting
			inspecting = false
			_place(game,was_inspecting)
			game.resume()
		7:
			rec.exit()
			inspecting = false
			if from_library:
				from_library = false
				game.home()
				game.menu.cursor = game.menu.HOME.find("Voos salvos")
				game.menu.library.open(game.menu,false,game.menu.library.slot+1)
				return
			_place(game,true)
			game.menu.back()
		8,9: _jump(game,rec.tick+(-5 if action==8 else 5)*rec.HZ)
		10: game.camera.look = Vector2.ZERO
		11:
			if impact_tick<0: return
			underside = inspecting and not underside
			inspecting = true
			_axis = 0.
			_stick_centered = false
			game.camera.reset(false)
			_jump(game,impact_tick-roundi(.62*rec.HZ))
			rec.rate = 0
			rec.playing = true
		12:
			telemetry.toggle(rec)
		13:
			if not telemetry.active: return
			_drag = false
			_stick_centered = false
			_axis = 0.
			_mouse = Vector2.ZERO
			game.open_tunnel(true)
		14:
			telemetry.active = false
			telemetry.pilot = not telemetry.pilot
			telemetry.focus = 0
		15:
			if telemetry.active: telemetry.change_mark(rec,game.sortie.f)
			elif telemetry.pilot:
				rec.playing = false
				game.menu.seat.open(game.menu)
		16: _inspect_forces(game,rec)


func _point(game,mouse: Vector2) -> void:
	var fraction := clampf((mouse.x-_timeline.position.x)/_timeline.size.x,0.,1.)
	_jump(game,roundi(lerpf(game.recorder.start,game.recorder.end,fraction)))


func _sensor_action(game,id: int) -> void:
	quiet_s = 0.
	if id in [1,2]: _jump(game,game.recorder.tick+(-1 if id==1 else 1))
	else: telemetry.next_region(1 if id==3 else -1)


func handle(event: InputEvent,game) -> void:
	if event is InputEventJoypadMotion:
		if event.device!=game.pilot.pad: return
		if event.axis==JOY_AXIS_TRIGGER_LEFT: _fine = event.axis_value>.45
		if event.axis==JOY_AXIS_TRIGGER_RIGHT:
			if event.axis_value<.27: _trigger = false
			if event.axis_value>.65 and not _trigger:
				_trigger = true
				game.pilot.prefer_pad = true
				_action(game,14)
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton: quiet_s = 0.
	if event is InputEventJoypadButton and event.pressed:
		var id: int = {JOY_BUTTON_A:0,JOY_BUTTON_DPAD_LEFT:1,JOY_BUTTON_DPAD_RIGHT:2,JOY_BUTTON_DPAD_DOWN:3,
			JOY_BUTTON_DPAD_UP:4,JOY_BUTTON_Y:5,JOY_BUTTON_X:6,JOY_BUTTON_B:7,JOY_BUTTON_START:7,
			JOY_BUTTON_LEFT_SHOULDER:8,JOY_BUTTON_RIGHT_SHOULDER:9,JOY_BUTTON_RIGHT_STICK:10,
			JOY_BUTTON_LEFT_STICK:11,JOY_BUTTON_TOUCHPAD:12,JOY_BUTTON_BACK:13}.get(event.button_index,-1)
		# Reservar L2 + Quadrado para a análise. Fora dos dados do voo,
		# deixar a gravação intacta, inclusive se o gráfico do piloto estiver aberto.
		if _fine and id==6:
			_action(game,16)
		elif _fine and (telemetry.pilot or telemetry.active) and id==0:
			_action(game,15)
		elif _fine and ((telemetry.pilot and id in [1,2,3,4]) or (telemetry.active and id in [1,2])):
			_sensor_action(game,id)
		else: _action(game,id)
	elif event is InputEventKey and event.pressed:
		var id: int = {KEY_SPACE:0,KEY_LEFT:1,KEY_RIGHT:2,KEY_DOWN:3,KEY_UP:4,KEY_C:5,KEY_F5:6,
			KEY_ESCAPE:7,KEY_BACKSPACE:7,KEY_Q:8,KEY_E:9,KEY_V:10,KEY_I:11,KEY_T:12,KEY_F2:13,KEY_P:14,
			KEY_ENTER:15,KEY_KP_ENTER:15,KEY_X:16}.get(event.keycode,-1)
		if event.shift_pressed and ((telemetry.pilot and id in [1,2,3,4]) or (telemetry.active and id in [1,2])):
			_sensor_action(game,id)
		elif not event.echo or id in [1,2,8,9]: _action(game,id)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			_drag = event.pressed and _timeline.has_point(event.position)
			if _drag:
				_point(game,event.position)
			elif event.pressed and telemetry.button.has_point(event.position): _action(game,12)
			elif event.pressed and telemetry.pilot_button.has_point(event.position): _action(game,14)
			elif event.pressed and telemetry.pilot and telemetry.pilot_region.has_point(event.position): telemetry.next_region(1)
			elif event.pressed and telemetry.pilot and telemetry.pilot_details.has_point(event.position): _action(game,15)
			elif event.pressed and telemetry.pilot and telemetry.pilot_plot.has_point(event.position):
				var u: float = (event.position.x-telemetry.pilot_plot.position.x)/telemetry.pilot_plot.size.x
				_jump(game,roundi(lerpf(telemetry.first_tick,telemetry.last_tick,u)))
			elif event.pressed and telemetry.active and telemetry.open_lab.has_point(event.position): _action(game,13)
			elif event.pressed and telemetry.active and telemetry.compare.has_point(event.position): _action(game,15)
			elif event.pressed and telemetry.active and telemetry.inspect_forces.has_point(event.position): _action(game,16)
			elif event.pressed and telemetry.active and telemetry.speed_plot.has_point(event.position):
				var pos := telemetry.speed_plot
				var ratio: float = (event.position.x-pos.position.x)/pos.size.x
				_jump(game,roundi((telemetry.plot_start+ratio*telemetry.plot_span)*Recorder.HZ))
			elif event.pressed and _impact_key.has_point(event.position): _action(game,11)
			elif event.pressed:
				for i in _keys.size():
					if _keys[i].has_point(event.position):
						_action(game,[0,5,6,7][i])
						break
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_action(game,4 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 3)
	elif event is InputEventMouseMotion:
		if _drag: _point(game,event.position)
		elif (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) !=0: _mouse += event.relative


func update(dt: float,game) -> void:
	var p: Pilot = game.pilot
	var rec: Recorder = game.recorder
	var f = game.sortie.f
	p.read_axes()
	if rec.playing and p.camera_axis.is_zero_approx() and p.stick.is_zero_approx(): quiet_s += dt
	else: quiet_s = 0.
	game.camera.orbit(p.camera_axis,_mouse,p.camera_sensitivity,dt)
	_mouse = Vector2.ZERO
	# Ignore the roll still held during the transition or the L3 press.
	if absf(p.stick.x)<.035: _stick_centered = true
	if _stick_centered: _axis += p.stick.x*dt*12.
	if absf(_axis) >= 1.:
		_jump(game,rec.tick+int(_axis)*rec.HZ)
		_axis -= int(_axis)
	var from := rec.tick
	var rate: float = rec.RATES[rec.rate]
	effective_rate = rate
	# Briefly expand the milliseconds of the crossing. Playback still uses
	# every recorded input, even at different monitor refresh rates.
	if inspecting and rec.rate==0:
		var distance := absf(float(rec.tick-impact_tick)+rec._advance)
		effective_rate = lerpf(INSPECTION_RATE,rate,smoothstep(1.6,9.,distance))
	rec.advance(dt*effective_rate/rate)
	var step := float(rec.tick-from)/rec.HZ
	display_lag = clampf(1.-rec._advance,0.,1.)*rec.DT if inspecting else 0.
	var body: Basis = f.basis
	var speed: float = f.omega.length()
	if display_lag>0. and speed>.00001: body *= Basis(f.omega/speed,-speed*display_lag)
	game.plane.global_transform = Transform3D(body,f.position-f.velocity*display_lag)
	if inspecting: penetration.align(f.time_s,display_lag)
	game.plane.sync(f,step,game.camera.cockpit,display_lag,effective_rate,penetration if inspecting else null)
	_observe(game,dt)
	if step>0.:
		for event in rec.advanced_events:
			game.effects.event(event,f)
			game.sound.contact(event,effective_rate)
	game.menu.queue_redraw()


func _time(t: int) -> String:
	var total := int(t/120.)
	return "%02d:%02d" % [int(total/60.),total%60]


func compact(rec: Recorder) -> bool:
	return rec.playing and quiet_s>=3. and not _drag and not telemetry.active and not telemetry.pilot


func _prepare_contacts(rec: Recorder) -> void:
	# Agrupar riscos próximos na faixa de 1728 unidades. A consulta
	# continua usando os passos exatos de cada contato.
	_contact_marks.clear()
	var span := float(maxi(rec.end-rec.start,1))
	for tick in rec.contact_ticks():
		if tick<rec.start or tick>rec.end: continue
		var fraction := (tick-rec.start)/span
		if not _contact_marks.is_empty() and fraction-_contact_marks[-1]<1./144.: continue
		_contact_marks.append(fraction)


func _event_caption(rec: Recorder,seconds: int) -> String:
	var latest := -1
	var caption := ""
	for ev in incidents:
		var tick := roundi(ev.t*rec.HZ)
		if tick<latest or tick>rec.tick or rec.tick-tick>=seconds*rec.HZ: continue
		latest = tick
		caption = ev.what
	var contact := rec.context_tick(rec.tick)
	if contact<0 or contact<latest: return caption
	if contact==impact_tick and contact==latest: return caption
	return rec.context_at(rec.tick)


func draw(m) -> void:
	var rec: Recorder = m.app.recorder
	var f = m.s.f
	var pad: bool = m.pilot.prefer_pad
	var width: float = m.right-m.left
	var span := float(maxi(rec.end-rec.start,1))
	var progress := float(rec.tick-rec.start)/span
	# Ancorar a faixa no limite inferior também em telas 4:3 e 16:10.
	var bottom: float = m.size.y-m.top
	if compact(rec):
		# Recolher controles e gráficos só durante reprodução contínua.
		# Não deixar áreas invisíveis sensíveis a cliques.
		_keys.clear()
		_timeline = Rect2()
		_impact_key = Rect2()
		telemetry.button = Rect2()
		telemetry.pilot_button = Rect2()
		m.draw_rect(Rect2(0.,m.size.y-78.,m.size.x,78.),Color(INK,.78))
		m._rule(0,bottom-76.,width,Color(PAPER,.24),3.)
		m._rule(0,bottom-76.,width*progress,GOLD,3.)
		m._txt("CAIXA-PRETA",0,bottom-28.,22,GOLD,SEMI)
		m._txt(("Cruz" if pad else "Espaço")+"   Pausar",186,bottom-28.,21,PAPER,SEMI)
		m._txt(_event_caption(rec,4),472,bottom-28.,21,GOLD,SEMI,896)
		m._txt(_time(rec.tick)+"   /   "+_time(rec.end),width-260.,bottom-26.,30,PAPER,TALL,260,HORIZONTAL_ALIGNMENT_RIGHT)
		return
	telemetry.draw(m,rec,f,pad)
	var h: float = m.size.y-260.
	m.draw_rect(Rect2(0.,h,m.size.x,m.size.y-h),Color(INK,.89))
	m._rule(0,bottom-260.,width,Color(PAPER,.16))
	var speed := str(rec.RATES[rec.rate]).trim_suffix(".0").replace(".",",")
	m._txt("CAIXA-PRETA",0,bottom-211.,24,GOLD,SEMI)
	var rate_text := "Câmera lenta" if inspecting and rec.rate==0 else speed+"×"
	m._txt(("Reproduzindo" if rec.playing else "Pausado")+"   /   "+rate_text,185,bottom-211.,20,DIM,SEMI)
	m._txt(_time(rec.tick)+"   /   "+_time(rec.end),width-256.,bottom-209.,33,PAPER,TALL,256,HORIZONTAL_ALIGNMENT_RIGHT)
	m._txt(_event_caption(rec,6),480,bottom-211.,23,GOLD,SEMI,424.)
	var metrics := "%d kt     %d m AGL      %+.0f pés/min     %d%% potência" % [
		roundi(f.ias_kt),roundi(f.agl_m),f.vsi_fpm,roundi(f.power*100.)]
	if inspecting and rec.tick>=impact_tick:
		metrics = ("%.1f kJ     %.0f N de perda     %.1f m³/s de ar" % [
			m.s.meteor.energy_j*.001,f.hole_lift_n,f.hole_flow_m3s]).replace(".",",")
	m._txt(metrics,width-857,bottom-211.,23,PAPER,SEMI,610,HORIZONTAL_ALIGNMENT_RIGHT)
	_timeline = Rect2(m.left,h+66.,width,70.)
	m.draw_rect(_timeline,Color(PAPER,.052))
	var trace := PackedVector2Array()
	for mark in rec.marks:
		var h_norm := clampf(mark.height/max_height,0.,1.)
		trace.append(Vector2(m.left+width*(mark.tick-rec.start)/span,h+126.-49.*h_norm))
	if trace.size()>1: m.draw_polyline(trace,Color(DIM,.72),2.,true)
	m._rule(0,bottom-124.,width,Color(PAPER,.35),2.)
	m._rule(0,bottom-124.,width*progress,GOLD,3.)
	for ev in incidents:
		var fraction: float = (ev.t*rec.HZ-rec.start)/span
		if fraction>=0. and fraction<=1.:
			var e := Vector2(m.left+width*fraction,h+70.)
			m.draw_line(e,e+Vector2(0,65),Color(GOLD,.63),2.)
			m.draw_circle(e,5.,GOLD)
	for fraction in _contact_marks:
		var x: float = m.left+width*fraction
		m.draw_line(Vector2(x,h+78.),Vector2(x,h+89.),telemetry.MINT,3.)
	if telemetry.pilot:
		for ev in seat_events:
			var dtick := roundi(ev.x*rec.HZ)-rec.start
			if dtick<0 or dtick>span: continue
			var mark := Vector2(m.left+width*dtick/span,h+123.)
			m.draw_line(mark-Vector2(0,31),mark,Color(telemetry.HOT,.75),2.)
			m.draw_circle(mark,5.,telemetry.HOT,true,-1.,true)
	var cur := Vector2(m.left+width*progress,h+65)
	m.draw_line(cur,cur+Vector2(0,71),PAPER,3.)
	m.draw_circle(cur+Vector2(0,71),7.,GOLD)
	var labels := ["Pausar" if rec.playing else "Reproduzir","Câmera","Assumir daqui","Voltar"]
	var buttons := ["Cruz","Triângulo","Quadrado","Círculo"] if pad else ["Espaço","C","F5","Esc"]
	var positions := [0.,301.,width-586.,width-175.]
	_keys.clear()
	for i in 4:
		var x: float = positions[i]
		if i==2 and f.crashed:
			# F5 / Quadrado só está disponível antes da queda.
			var tip := "←   Recue até antes do acidente" if rec._crash>rec.start else "Sem trecho anterior ao acidente"
			m._txt(tip,x,bottom-58.,23,DIM,SEMI,390.)
			_keys.append(Rect2())
			continue
		var display: String = buttons[i]
		var w := SEMI.get_string_size(display,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+37.
		m._badge(x,bottom-66.,display)
		m._txt(labels[i],x+w,bottom-58.,23,GOLD if i==2 else PAPER,SEMI)
		_keys.append(Rect2(m.left+x-11,m.size.y-96.,w+177,60))
	if impact_tick>=0:
		m._badge(543.,bottom-66.,"L3" if pad else "I")
		var caption := ("Ver por cima" if underside else "Ver por baixo") if inspecting else "Rever impacto"
		m._txt(caption,600.,bottom-58.,23,GOLD,SEMI)
		_impact_key = Rect2(m.left+526.,m.size.y-96.,237.,60.)
		m._txt("←  →   Tempo      ↑  ↓   Velocidade",790,bottom-58.,22,DIM,SEMI)
	else:
		m._txt("←  →   Tempo       ↑  ↓   Velocidade       "+("L1  R1" if pad else "Q  E")+"   5 s",535,bottom-58.,22,DIM,SEMI)
