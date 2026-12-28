extends RefCounted
## Optional timeline, flying the same scene from recorded input.
const Recorder = preload("res://play/recorder.gd")
const Pilot = preload("res://play/pilot.gd")
const GOLD := Color("ffb656")
const PAPER := Color("f5f3eb")
const INK := Color("091920")
const DIM := Color("abd2d3")
const SEMI := preload("res://art/fonts/Barlow-SemiBold.ttf")
const TALL := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")

var incidents: Array[Dictionary] = []
var original_cockpit := false
var original_look := Vector2.ZERO
var max_height := 0.
var _axis := 0.
var _mouse := Vector2.ZERO
var _drag := false
var _timeline := Rect2()
var _keys: Array[Rect2] = []


func open(game) -> void:
	var rec: Recorder = game.recorder
	if rec.end <= rec.start: return
	original_cockpit = game.camera.cockpit
	original_look = game.camera.look
	incidents = game.sortie.events.duplicate(true)
	if rec._crash>=0:
		incidents.append({"t":rec._crash*rec.DT,"what":"Acidente"})
	max_height = 1.
	for mark in rec.marks: max_height = maxf(max_height,mark.height)
	_axis = 0.
	_mouse = Vector2.ZERO
	_drag = false
	game.menu.show_page("review")
	rec.open()
	_place(game,true)


func _place(game,reset := false) -> void:
	var f = game.sortie.f
	game.plane.reset()
	game.sound.reset()
	game.effects.reset()
	game._pose = Transform3D(f.basis,f.position)
	game.plane.global_transform = game._pose
	var look: Vector2 = game.camera.look
	game.camera.reset(original_cockpit if reset else game.camera.cockpit)
	game.camera.look = original_look if reset else look
	game.plane.sync(f,0.,game.camera.cockpit)
	game.camera.follow(f,game.plane,game.region,0.)


func _jump(game,at: int) -> void:
	game.recorder.playing = false
	game.recorder.seek(at)
	_place(game)


func _action(game,action: int) -> void:
	var rec: Recorder = game.recorder
	match action:
		0:
			if rec.tick==rec.end: _jump(game,rec.start)
			rec.playing = not rec.playing
		1,2: _jump(game,rec.tick+(-1 if action==1 else 1)*rec.HZ)
		3,4: rec.rate = clampi(rec.rate+(-1 if action==3 else 1),0,rec.RATES.size()-1)
		5: game.camera.reset(not game.camera.cockpit)
		6:
			if game.sortie.f.crashed: return
			var pilot: Pilot = game.pilot
			pilot.reset(game.sortie.f)
			pilot.command = rec.take_over()
			pilot.command.starter = false
			pilot.trim_steps = roundi(pilot.command.trim*pilot.MAX_TRIM)
			game.controls.clear()
			game._has_result = true
			_place(game)
			game.resume()
		7:
			rec.exit()
			_place(game,true)
			game.menu.back()
		8,9: _jump(game,rec.tick+(-5 if action==8 else 5)*rec.HZ)
		10: game.camera.look = Vector2.ZERO


func _point(game,mouse: Vector2) -> void:
	var fraction := clampf((mouse.x-_timeline.position.x)/_timeline.size.x,0.,1.)
	_jump(game,roundi(lerpf(game.recorder.start,game.recorder.end,fraction)))


func handle(event: InputEvent,game) -> void:
	if event is InputEventJoypadButton and event.pressed:
		var id: int = {JOY_BUTTON_A:0,JOY_BUTTON_DPAD_LEFT:1,JOY_BUTTON_DPAD_RIGHT:2,JOY_BUTTON_DPAD_DOWN:3,
			JOY_BUTTON_DPAD_UP:4,JOY_BUTTON_Y:5,JOY_BUTTON_X:6,JOY_BUTTON_B:7,JOY_BUTTON_START:7,
			JOY_BUTTON_LEFT_SHOULDER:8,JOY_BUTTON_RIGHT_SHOULDER:9,JOY_BUTTON_RIGHT_STICK:10}.get(event.button_index,-1)
		_action(game,id)
	elif event is InputEventKey and event.pressed:
		var id: int = {KEY_SPACE:0,KEY_LEFT:1,KEY_RIGHT:2,KEY_DOWN:3,KEY_UP:4,KEY_C:5,KEY_F5:6,
			KEY_ESCAPE:7,KEY_BACKSPACE:7,KEY_Q:8,KEY_E:9,KEY_V:10}.get(event.keycode,-1)
		if not event.echo or id in [1,2,8,9]: _action(game,id)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			_drag = event.pressed and _timeline.has_point(event.position)
			if _drag:
				_point(game,event.position)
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
	game.camera.orbit(p.camera_axis,_mouse,p.camera_sensitivity,dt)
	_mouse = Vector2.ZERO
	_axis += p.stick.x*dt*12.
	if absf(_axis) >= 1.:
		_jump(game,rec.tick+int(_axis)*rec.HZ)
		_axis -= int(_axis)
	var from := rec.tick
	rec.advance(dt)
	var step := float(rec.tick-from)/rec.HZ
	game.plane.global_transform = Transform3D(f.basis,f.position)
	game.plane.sync(f,step,game.camera.cockpit)
	game.camera.follow(f,game.plane,game.region,dt)
	if step>0.:
		for event in f.events: game.effects.event(event,f)
	game.menu.queue_redraw()


func _time(t: int) -> String:
	var total := int(t/120.)
	return "%02d:%02d" % [int(total/60.),total%60]


func draw(m) -> void:
	var rec: Recorder = m.app.recorder
	var f = m.s.f
	var pad: bool = m.pilot.prefer_pad
	var width: float = m.right-m.left
	var span := float(maxi(rec.end-rec.start,1))
	var progress := float(rec.tick-rec.start)/span
	var h: float = m.top+820.
	m.draw_rect(Rect2(0.,h,m.size.x,m.size.y-h),Color(INK,.89))
	m._rule(0,820,width,Color(PAPER,.16))
	var speed := str(rec.RATES[rec.rate]).trim_suffix(".0").replace(".",",")
	m._txt("CAIXA-PRETA",0,869,24,GOLD,SEMI)
	m._txt(("Reproduzindo" if rec.playing else "Pausado")+"   /   "+speed+"×",185,869,22,DIM,SEMI)
	m._txt(_time(rec.tick)+"   /   "+_time(rec.end),width-256.,871,33,PAPER,TALL,256,HORIZONTAL_ALIGNMENT_RIGHT)
	var error := ""
	for ev in incidents:
		if ev.t<=m.s.elapsed and m.s.elapsed-ev.t<6.: error = ev.what
	m._txt(error,455,869,23,GOLD,SEMI)
	var metrics := "%d kt     %d m AGL      %+.0f pés/min     %d%% potência" % [
		roundi(f.ias_kt),roundi(f.agl_m),f.vsi_fpm,roundi(f.power*100.)]
	m._txt(metrics,width-857,869,23,PAPER,SEMI,610,HORIZONTAL_ALIGNMENT_RIGHT)
	_timeline = Rect2(m.left,h+66.,width,70.)
	m.draw_rect(_timeline,Color(PAPER,.052))
	var trace := PackedVector2Array()
	for mark in rec.marks:
		var h_norm := clampf(mark.height/max_height,0.,1.)
		trace.append(Vector2(m.left+width*(mark.tick-rec.start)/span,h+126.-49.*h_norm))
	if trace.size()>1: m.draw_polyline(trace,Color(DIM,.72),2.,true)
	m._rule(0,956,width,Color(PAPER,.35),2.)
	m._rule(0,956,width*progress,GOLD,3.)
	for ev in incidents:
		var fraction: float = (ev.t*rec.HZ-rec.start)/span
		if fraction>=0. and fraction<=1.:
			var e := Vector2(m.left+width*fraction,h+70.)
			m.draw_line(e,e+Vector2(0,65),Color(GOLD,.63),2.)
			m.draw_circle(e,5.,GOLD)
	var cur := Vector2(m.left+width*progress,h+65)
	m.draw_line(cur,cur+Vector2(0,71),PAPER,3.)
	m.draw_circle(cur+Vector2(0,71),7.,GOLD)
	var labels := ["Pausar" if rec.playing else "Reproduzir","Câmera","Assumir daqui" if not f.crashed else "Volte no tempo","Voltar"]
	var buttons := ["Cruz","Triângulo","Quadrado","Círculo"] if pad else ["Espaço","C","F5","Esc"]
	var positions := [0.,301.,width-586.,width-175.]
	_keys.clear()
	for i in 4:
		var x: float = positions[i]
		var display: String = buttons[i]
		var w := SEMI.get_string_size(display,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+37.
		m._badge(x,1014,display)
		m._txt(labels[i],x+w,1022,23,GOLD if i==2 and not f.crashed else PAPER,SEMI)
		_keys.append(Rect2(m.left+x-11,m.top+984.,w+177,60))
	m._txt("←  →   Tempo       ↑  ↓   Velocidade       "+("L1  R1" if pad else "Q  E")+"   5 s",535,1022,22,DIM,SEMI)
