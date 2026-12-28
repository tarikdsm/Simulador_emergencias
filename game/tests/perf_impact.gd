extends SceneTree
## Diagnostic only. Trace changes in compilation counters around an impact.
## This samples more often than the regular benchmark.

class Trace extends "res://main.gd":
	var previous := Vector3i.ZERO
	var stamp := 0
	var trace: Array[Dictionary] = []
	var skip_damage := false
	var no_damage := {}

	func _ready() -> void:
		super()
		_bench.phases = [&"low", &"impact"]
		_bench.context.scene = "impact_trace"
		skip_damage = "--without-damage-view" in OS.get_cmdline_user_args()
		for part in sortie.f.damage:
			no_damage[part] = 0.0
		_bench.context.damage_view = not skip_damage
		_bench.context.trace = trace
		_bench.context.effects = true
		if "--without-effects" in OS.get_cmdline_user_args():
			effects.queue_free()
			effects = null
			_bench.context.effects = false

	func _process(dt: float) -> void:
		var now := Time.get_ticks_usec()
		var elapsed := (now - stamp) * .001
		stamp = now
		# Only substitute the visual damage levels during the presentation
		# update. The actual physics, contact events and detached pieces remain.
		var current := sortie.f.damage
		if skip_damage:
			sortie.f.damage = no_damage
		super(dt)
		if skip_damage:
			sortie.f.damage = current
		var process_ms := (Time.get_ticks_usec() - now) * .001
		var counts := Vector3i(
			int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)),
			int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)),
			int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)))
		if _test_phase == &"impact" and (counts != previous or elapsed > 24. or process_ms > 8.):
			var f := sortie.f
			trace.append({
				"simulation_s": f.time_s, "elapsed_ms": elapsed, "main_ms": process_ms,
				"rpm": f.rpm, "crashed": f.crashed, "damage": current.duplicate(),
				"draw": counts.x - previous.x, "surface": counts.y - previous.y,
				"specialization": counts.z - previous.z,
			})
		previous = counts


func _init() -> void:
	if "--benchmark" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		printerr("Requires a rendering driver and -- --benchmark.")
		quit(2)
		return
	root.add_child.call_deferred(Trace.new())
