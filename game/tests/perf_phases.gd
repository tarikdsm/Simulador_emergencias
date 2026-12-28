extends SceneTree
## Fast verification of the actual benchmark route, independent of GPU timing.
## Pass -- --test so the game does not read or overwrite local preferences.

const Main := preload("res://main.gd")
const Runner := preload("res://bench/benchmark.gd")
const HZ := 120
var failures := 0


func _init() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		printerr("Use -- --test for a read-only game session.")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	var game := Main.new()
	root.add_child(game)
	var runner := Runner.new()
	game._bench = runner
	if "--sweep" in OS.get_cmdline_user_args():
		_try_approaches(game)
	for phase in runner.phases:
		game.benchmark_phase(phase)
		var flight := game.sortie.f
		var start := flight.position
		var first_damage := -1.0
		var crash := -1.0
		var damaged := {}
		var struck_pole := false
		var minimum := flight.agl_m
		for tick in 12 * HZ:
			game._physics_process(1.0 / HZ)
			minimum = minf(minimum, flight.agl_m)
			for event in flight.events:
				if event.type in [&"damage", &"detach"]:
					damaged[event.part] = event.kind
					if event.part == &"wing_l" and event.kind == &"pole":
						struck_pole = true
					if first_damage < 0.0:
						first_damage = flight.time_s
				if event.type == &"crash" and crash < 0.0:
					crash = flight.time_s
		print("PHASE %s start=%s end=%s min_agl=%.2f damage_s=%.3f crash_s=%.3f impacts=%s" %
			[phase, start, flight.position, minimum, first_damage, crash, damaged])
		if (not flight.position.is_finite() or game.camera.cockpit != (phase == &"cockpit")
				or (phase == &"impact" and (not struck_pole or crash < 0 or not flight.detached.wing_l))
				or (phase != &"impact" and flight.crashed)):
			failures += 1
			printerr("Unexpected outcome ", phase)
	game._bench = null
	runner.free()
	print("PHASES failures=%d" % failures)
	quit(1 if failures else 0)


func _try_approaches(game: Node) -> void:
	for x in [147, 152, 166]:
		for height in [9, 12, 15, 18, 21]:
			game.benchmark_phase(&"impact")
			var f = game.sortie.f
			f.reset(Vector3(x, height, 480), 91.0, 0.0, 2050.0, 0)
			f.fail(&"engine")
			game.pilot.reset(f)
			var initial := {}
			for tick in 7 * HZ:
				game.sortie.step(1.0 / HZ, game.pilot.command)
				for event in f.events:
					if initial.is_empty() and event.type in [&"damage", &"detach"]:
						initial = {"t": f.time_s, "part": event.part, "kind": event.kind}
				if f.crashed:
					break
			print("APPROACH x=%s y=%s first=%s crashed=%s t=%.3f" % [x, height, initial, f.crashed, f.time_s])
