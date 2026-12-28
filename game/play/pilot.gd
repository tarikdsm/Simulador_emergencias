extends RefCounted
## Raw input is separated from command state to make control curves testable.

const Flight = preload("res://sim/flight.gd")
const SYSTEMS := ["Bomba auxiliar", "Combustível", "Aquecimento do pitot", "Ignição", "Partida", "Mistura", "Compensador"]
const MAX_TRIM := 6
const SYSTEM_KEYS := ["pump","fuel","pitot_heat","ignition","starter","mixture","trim"]

var pad := -1
var prefer_pad := false
var assisted := true
var auto_rudder := false
var deadzone := .11
var sensitivity := .84
var vibration := true
var camera_sensitivity := 1.0
var invert_camera := false
var power_axis := 0.0
var stick := Vector2.ZERO
var camera_axis := Vector2.ZERO
var pedal := 0.0
var trigger_l := 0.
var trigger_r := 0.
var keyboard_stick := Vector2.ZERO
var system_index := 0
var trim_steps := 0
var inhibit_brake := true
var inhibit_starter := false
var command := {}


func connect_pad() -> void:
	var pads := Input.get_connected_joypads()
	pad = pads[0] if pads.size() else -1
	for candidate in pads:
		var id := Input.get_joy_name(candidate).to_lower()
		if id.contains("dualsense") or id.contains("ps5"):
			pad = candidate
			break
	prefer_pad = pad >= 0


func reset(f: Flight) -> void:
	command = {"pitch":0., "roll":0., "yaw":0., "brake":0., "throttle":f.throttle,
			"flaps":f.flap_target, "trim":0., "assisted":assisted, "fuel":true, "pump":false,
			"pitot_heat":false, "mixture":1.0, "starter":false,"ignition":true,"auto_rudder":auto_rudder}
	keyboard_stick = Vector2.ZERO
	system_index = 0
	trim_steps = 0
	pedal = 0.
	inhibit_brake = held(JOY_BUTTON_A) or key(KEY_SPACE)
	inhibit_starter = held(JOY_BUTTON_DPAD_UP) or key(KEY_I)


func assistance() -> int:
	return 2 if assisted else (1 if auto_rudder else 0)


func set_assistance(level: int) -> void:
	assisted = level==2
	auto_rudder = level==1


func axis(id: int) -> float:
	return Input.get_joy_axis(pad, id as JoyAxis) if pad >= 0 else 0.0


func held(id: int) -> bool:
	return pad >= 0 and Input.is_joy_button_pressed(pad, id as JoyButton)


func key(id: int) -> bool:
	return Input.is_physical_key_pressed(id as Key)


func shape(value: Vector2, zone: float, curve: float) -> Vector2:
	var length := value.length()
	if length <= zone: return Vector2.ZERO
	var scaled := clampf((length-zone)/(1.-zone),0.,1.)
	return value / length * lerpf(scaled*scaled,scaled,curve)


func read_axes() -> void:
	stick = shape(Vector2(axis(JOY_AXIS_LEFT_X),axis(JOY_AXIS_LEFT_Y)),deadzone,clampf(sensitivity-.35,.12,1.))
	camera_axis = shape(Vector2(axis(JOY_AXIS_RIGHT_X),axis(JOY_AXIS_RIGHT_Y)),deadzone,.42)
	if invert_camera: camera_axis.y *= -1.
	trigger_r = clampf(axis(JOY_AXIS_TRIGGER_RIGHT),0.,1.)
	trigger_l = clampf(axis(JOY_AXIS_TRIGGER_LEFT),0.,1.)
	power_axis = trigger_r - trigger_l
	if absf(power_axis) < .024: power_axis = 0.


func sample(dt: float, allow_system := true) -> Dictionary:
	read_axes()
	var keys := Vector2(float(key(KEY_D) or key(KEY_RIGHT))-float(key(KEY_A) or key(KEY_LEFT)),
			float(key(KEY_DOWN))-float(key(KEY_UP)))
	keyboard_stick = keyboard_stick.move_toward(keys,dt*(3.45 if keys.length()>.01 else 5.6))
	var combined := (stick + keyboard_stick).limit_length()
	var rudder := float(held(JOY_BUTTON_RIGHT_SHOULDER) or key(KEY_E))-float(held(JOY_BUTTON_LEFT_SHOULDER) or key(KEY_Q))
	pedal = move_toward(pedal,rudder,dt*(3.25 if rudder else 5.8))
	var change := clampf(power_axis + float(key(KEY_W)) - float(key(KEY_S)),-1.0,1.0)
	command.throttle = clampf(command.throttle + change * dt * .40,0.0,1.0)
	var stopping := held(JOY_BUTTON_A) or key(KEY_SPACE)
	if not stopping: inhibit_brake = false
	command.brake = float(stopping and not inhibit_brake)
	command.roll = combined.x
	command.pitch = combined.y
	command.yaw = pedal
	command.assisted = assisted
	command.auto_rudder = auto_rudder
	var engage := held(JOY_BUTTON_DPAD_UP) or key(KEY_I)
	if not engage: inhibit_starter = false
	elif not allow_system or system_index != 4: inhibit_starter = true
	command.starter = (engage and not inhibit_starter) or key(KEY_J)
	return command


func flaps(amount: int) -> void:
	command.flaps = clampi(roundi(command.flaps) + 10 * amount, 0, 30)


func activate_system(direction := 1) -> void:
	var id: String = SYSTEM_KEYS[system_index]
	match system_index:
		4: return
		5: command.mixture = 0. if command.mixture > .5 else 1.
		6:
			trim_steps = wrapi(trim_steps + direction, -MAX_TRIM, MAX_TRIM+1)
			command.trim = float(trim_steps) / MAX_TRIM
		_: command[id] = not command[id]


func system_state() -> String:
	var value = command[SYSTEM_KEYS[system_index]]
	match system_index:
		0,3: return "LIGADA" if value else "DESLIGADA"
		1: return "ABERTO" if value else "FECHADO"
		4: return "GIRANDO" if value else "SEGURE"
		5: return "RICA" if value > .5 else "CORTE"
		6: return "%+d" % trim_steps
	return "LIGADO" if value else "DESLIGADO"


func shake(power: float, duration: float) -> void:
	if pad >= 0 and vibration:
		Input.start_joy_vibration(pad,clampf(power*.6,0.,1.),clampf(power,0.,1.),duration)
