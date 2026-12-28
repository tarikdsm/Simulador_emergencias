extends RefCounted
## Discrete in-flight actions use the same code paths for keyboard and DualSense.
const Pilot = preload("res://play/pilot.gd")
const Sortie = preload("res://play/sortie.gd")
const BUTTONS := {
	JOY_BUTTON_Y:&"camera", JOY_BUTTON_LEFT_STICK:&"hud", JOY_BUTTON_RIGHT_STICK:&"center",
	JOY_BUTTON_X:&"extend", JOY_BUTTON_B:&"retract", JOY_BUTTON_START:&"pause",
	JOY_BUTTON_BACK:&"map", JOY_BUTTON_TOUCHPAD:&"help", JOY_BUTTON_DPAD_LEFT:&"previous",
	JOY_BUTTON_DPAD_RIGHT:&"next", JOY_BUTTON_DPAD_UP:&"engage", JOY_BUTTON_DPAD_DOWN:&"failures",
}
const KEYS := {
	KEY_C:&"camera", KEY_H:&"hud", KEY_V:&"center", KEY_F:&"extend", KEY_G:&"retract",
	KEY_ESCAPE:&"pause", KEY_TAB:&"map", KEY_F1:&"help", KEY_K:&"previous", KEY_L:&"next",
	KEY_I:&"engage", KEY_B:&"failures", KEY_F2:&"failures", KEY_R:&"reset"
}

var overlay := &""
var fault := 0
var toast := ""
var _fade := 0.
var _notice := 0.
var _mouse := Vector2.ZERO


func clear() -> void:
	overlay = &""
	fault = 0
	toast = ""
	_fade = 0.
	_notice = 0.
	_mouse = Vector2.ZERO


func notify(text: String, duration := 1.65) -> void:
	toast = text
	_notice = duration


func handle(event: InputEvent, app) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		_mouse += event.relative
		return
	var action: StringName
	if event is InputEventJoypadButton and event.pressed:
		action = BUTTONS.get(event.button_index,&"")
	elif event is InputEventKey and event.pressed and not event.echo:
		action = KEYS.get(event.keycode,&"")
	else:
		return
	act(action,app)


func act(action: StringName,app) -> void:
	var p: Pilot = app.pilot
	var s: Sortie = app.sortie
	match action:
		&"camera":
			app.camera.reset(not app.camera.cockpit)
		&"center":
			app.camera.look = Vector2.ZERO
		&"hud":
			app.cfg.hud = not app.cfg.hud
			app.cfg.save(p)
		&"extend", &"retract":
			p.flaps(1 if action == &"extend" else -1)
			notify("Flaps   %d°" % int(p.command.flaps),1.2)
		&"help", &"map":
			overlay = action if overlay != action else &""
		&"pause":
			app.pause_game()
		&"reset":
			if s.f.crashed or not s.final_state.is_empty(): app.depart(s.mission,true)
		&"failures":
			if s.mission == 0:
				overlay = &"faults" if overlay != &"faults" else &""
			else:
				notify("Panes manuais apenas no voo livre")
		&"previous", &"next":
			var d := -1 if action == &"previous" else 1
			if overlay == &"faults":
				fault = wrapi(fault+d,0,Sortie.FAULTS.size())
			else:
				# The first press reveals the currently selected system.
				if overlay == &"systems":
					p.system_index = wrapi(p.system_index+d,0,Pilot.SYSTEMS.size())
				overlay = &"systems"
				_fade = 4.0
		&"engage":
			# Confirmar uma pane fecha o painel antes da próxima amostra do direcional.
			p.inhibit_starter = overlay == &"faults" or p.system_index != 4
			if overlay == &"faults":
				if Sortie.FAULTS[fault]==&"meteor" and (s.meteor.phase!=s.meteor.READY or s.f.detached.wing_l or s.f.crashed):
					notify("Meteorito indisponível neste voo")
					overlay = &""
					return
				if Sortie.FAULTS[fault] in [&"hail",&"microburst"] and not s.env.hazards.can_trigger(Sortie.FAULTS[fault]):
					notify("Fenômeno já em curso")
					overlay = &""
					return
				if app.get("recorder"): app.recorder.manual(Sortie.FAULTS[fault])
				s.trigger(Sortie.FAULTS[fault])
				notify(Sortie.NAMES[Sortie.FAULTS[fault]])
				overlay = &""
			else:
				p.activate_system()
				overlay = &"systems"
				_fade = 3.0


func update(dt: float, app) -> void:
	_notice -= dt
	_fade -= dt
	if _notice <= 0.0: toast = ""
	if overlay == &"systems" and _fade <= 0.: overlay = &""
	app.camera.orbit(app.pilot.camera_axis,_mouse,app.pilot.camera_sensitivity,dt)
	_mouse = Vector2.ZERO
