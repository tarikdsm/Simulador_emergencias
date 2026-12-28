extends SceneTree
## Headless determinism test. Simulate identical 120 Hz inputs, grouping the
## presentation updates as if rendering at 30, 60 or 144 Hz. No FPS estimate.

const Region := preload("res://world/region.gd")
const Forest := preload("res://world/forest.gd")
const Scenery := preload("res://world/scenery.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const View := preload("res://play/view.gd")
const Flight := preload("res://sim/flight.gd")
const HZ := 120
const DT := 1.0 / HZ
var env := Region.new()
var forest := Forest.new()
var scenery := Scenery.new()
var plane := Trainer.new()
var camera := View.new()
var failures := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(forest)
	# A fixture just inside the right wingtip. It exists only in this test.
	forest.add_farm_tree(4.3, 400.0, 16.0, .21)
	forest.build(env)
	root.add_child(scenery)
	scenery.build(env)
	root.add_child(plane)
	plane.environment = env
	root.add_child(camera)
	for scenario in [&"engine", &"strike"]:
		var reference := _replay(scenario, 30, 0)
		for hz in [60, 144]:
			var states := _replay(scenario, hz, 1 if hz == 60 else 2)
			for i in states.size():
				if states[i] != reference[i]:
					failures += 1
					printerr("Divergence in %s at tick %d (%d Hz)" % [scenario, i, hz])
					break
	print("REPLAY failures=%d" % failures)
	quit(1 if failures else 0)


func _replay(scenario: StringName, fps: int, quality: int) -> Array:
	var strike := scenario == &"strike"
	var flight := Flight.new(env)
	env.weather = 0 if strike else 2
	env.clock = 0.0
	if strike:
		flight.reset(Vector3(0, 6.5, 450), 87.0)
	else:
		flight.reset(Vector3(0, 224, 2150), 82.0)
	plane.reset()
	camera.reset(false)
	var states := []
	var tick := 0
	var tree_contact := false
	var seconds := 4 if strike else 10
	var physics_us := 0
	for frame in range(1, seconds * fps + 1):
		var last_tick := floori(float(frame * HZ) / fps)
		while tick < last_tick:
			env.clock = tick * DT
			if not strike and tick == 3 * HZ:
				flight.fail(&"engine")
			var start := Time.get_ticks_usec()
			flight.step(DT, {})
			physics_us += Time.get_ticks_usec() - start
			for event in flight.events:
				if event.kind == &"tree":
					tree_contact = true
			var flex := {}
			for part in flight.flex:
				flex[part] = flight.flex[part].duplicate()
			states.append([flight.position, flight.velocity, flight.basis, flight.omega,
				flight.fuel_l, flight.damage.duplicate(), flight.detached.duplicate(), flex,
				flight.events.duplicate(true)])
			tick += 1
		if frame == fps or frame == 3 * fps:
			camera.reset(not camera.cockpit)
		plane.global_transform = Transform3D(flight.basis, flight.position)
		plane.sync(flight, 1.0 / fps, camera.cockpit)
		camera.follow(flight, plane, env, 1.0 / fps)
		forest.update_view(camera.global_position, quality)
		scenery.update_view(camera.global_position, quality)
	if (not flight.position.is_finite() or tick != seconds * HZ
			or (strike and (not tree_contact or flight.damage[&"wing_r"] <= 0.0))
			or (not strike and not flight.failures.has(&"engine"))):
		failures += 1
		printerr("Invalid replay ", scenario, " ", fps, " Hz")
	print("REPLAY %s %dHz quality=%d ticks=%d tree=%s wing_r=%.4f mean_step_us=%.2f" % [
		scenario, fps, quality, tick, tree_contact, flight.damage[&"wing_r"], float(physics_us) / tick])
	return states
