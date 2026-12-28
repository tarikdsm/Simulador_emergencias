extends SceneTree
## Non-interactive OS/SDL probe. No identifiers or Bluetooth addresses are logged.

var frames := 0


func _process(_dt: float) -> bool:
	frames += 1
	if frames < 45:
		return false
	print("Controles reconhecidos pelo Godot: ", Input.get_connected_joypads().size())
	for id in Input.get_connected_joypads():
		print(Input.get_joy_name(id), "  mapeado=", Input.is_joy_known(id))
		print("L=", Vector2(Input.get_joy_axis(id, JOY_AXIS_LEFT_X), Input.get_joy_axis(id, JOY_AXIS_LEFT_Y)),
				" R=", Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)),
				" L2=", Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT), " R2=", Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT))
	quit()
	return true
