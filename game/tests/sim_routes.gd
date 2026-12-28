extends SceneTree
## Integração no relevo real. Sem argumentos, valida os cenários completos.
## Com "-- wind" ou "-- engine", mostra a telemetria de uma única trajetória.

const Flight := preload("res://sim/flight.gd")
const Region := preload("res://world/region.gd")
const DT := 1.0 / 120.0

var env := Region.new()
var opts := OS.get_cmdline_user_args()
var failures := 0
var tracing := false


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _init() -> void:
	if opts.has("populated"):
		# Carregamento opcional após a importação dos modelos e texturas.
		var forest = load("res://world/forest.gd").new()
		var scenery = load("res://world/scenery.gd").new()
		scenery.build(env,null,forest)
		forest.build(env)
		print("Obstacle grid loaded, trees=", forest.tree_count)
		forest.free()
		scenery.free()
		opts.remove_at(opts.find("populated"))
	tracing = not opts.is_empty()
	var tests := ["takeoff", "neutral", "engine", "fuel", "pump", "wind"]
	if tracing and opts[0] == "terrain":
		for z in range(-1000, 7000, 200):
			print("z %5d  y %7.2f  %s" % [z, env.ground(0.0, z), env.surface(0.0, z)])
		quit()
		return
	if tracing and not opts[0] in tests:
		printerr("Use ", tests)
		quit(1)
		return
	for mode in tests:
		if not tracing or mode == opts[0]:
			_run(mode)
	print("ROUTES failures=%d" % failures)
	quit(1 if failures else 0)


func _run(mode: String) -> void:
	env.weather = 0
	env.clock = 0.0
	var f := Flight.new(env)
	var c := {}
	var flare := 0.8 if mode == "wind" else 0.7
	var rounds := 240
	match mode:
		"takeoff", "neutral":
			f.reset(Vector3(0.0, 0.0, 561.0))
			rounds = 55
		"engine", "fuel":
			var tank := 0.03135 if mode == "fuel" else Flight.TANK_L
			f.reset(Vector3(0.0, env.ground(0.0, 4400.0) + 400.0, 4400.0), 70.0, 0.0, 0.0, 0, tank)
		"pump":
			f.reset(Vector3(0.0, env.ground(0.0, 3600.0) + 400.0, 3600.0), 88.0)
			rounds = 32
		"wind":
			env.weather = 2
			f.reset(Vector3(0.0, env.ground(0.0, 2400.0) + 100.0, 2400.0), 69.0, -10.2, 390.0, 20)
			rounds = 135
	var was_air := not f.on_ground
	var touched := false
	var flare_active := false
	var contact := Vector3.ZERO
	var min_clear := 1.0e6
	var saw_stop := false
	var cutoff := -1.0
	var on_runway := true
	if tracing:
		print("START %s %.2f %.2f %.2f %.2f %.3f %s" % [mode, f.position.x, f.position.y, f.position.z, f.ias_kt, f.throttle, f.wind])
	for i in range(rounds * 120):
		env.clock = i * DT
		if mode in ["takeoff", "neutral"]:
			c.throttle = minf(1.0, env.clock * 0.4)
			c.pitch = 1.0 if mode == "takeoff" and f.ias_kt >= 55.0 and not was_air else 0.0
			if not f.on_ground and not was_air:
				print("LIFTOFF t=%.2f x=%.2f z=%.2f v=%.2f" % [f.time_s, f.position.x, f.position.z, f.ias_kt])
				_check(f.position.z > 40.0 and f.ias_kt > 52.0 and absf(f.position.x) < 5.0, "takeoff rotation")
				was_air = true
			if mode == "neutral" and f.position.z < -600.0:
				print("END field x=%.2f z=%.2f agl=%.2f v=%.2f ground=%s" % [f.position.x, f.position.z, f.agl_m, f.ias_kt, f.on_ground])
				break
		else:
			if i == 600 and mode in ["engine", "pump"]:
				f.fail(StringName(mode))
			if i == 1200 and mode == "pump":
				c.pump = true
			if f.agl_m < 8.0 and f.position.z < 1500.0:
				flare_active = true
			if f.position.z > 600.0:
				min_clear = minf(min_clear, f.agl_m)
			if flare_active and not touched:
				c.pitch = flare
				c.throttle = 0.0
			if touched:
				c.pitch = 0.0
				c.brake = 1.0
				c.throttle = 0.0
			if mode == "wind" and f.agl_m <= 3.0:
				var heading_error := wrapf(-f.heading_deg, -180.0, 180.0)
				c.yaw = clampf(0.07 * heading_error, -0.5, 0.5)
			if touched and f.gs_kt < 0.25:
				break
		f.step(DT, c)
		if not saw_stop and not f.engine_running:
			cutoff = f.time_s
			print("CUTOFF %s t=%.3f fuel=%.6f" % [mode, cutoff, f.fuel_l])
		saw_stop = saw_stop or not f.engine_running
		if f.on_ground:
			on_runway = on_runway and absf(f.position.x) <= 15.0
		if f.touchdowns > 0 and not touched:
			touched = true
			contact = f.position
			print("TOUCH t=%.2f %+6.2f x %7.2f z %6.1f fpm %5.1f KIAS %6.2f pitch %5.1f bank %5.1f hdg" %
				[f.time_s, f.position.x, f.position.z, f.touchdown_fpm, f.ias_kt, f.pitch_deg, f.bank_deg, f.heading_deg])
		if tracing and i % 600 == 0:
			print("t=%6.2f %6.2f x %8.1f z %6.1f y %6.1f AGL %5.1f KIAS %5.0f VSI %6.2f pitch %5.1f bank %5.1f hdg %6.3f power %d RPM %s" %
				[f.time_s, f.position.x, f.position.z, f.position.y, f.agl_m, f.ias_kt, f.vsi_fpm, f.pitch_deg, f.bank_deg, f.heading_deg, f.power, f.rpm, f.surface])
		if f.crashed:
			print("CRASH t=%.2f pos=%s damage=%s" % [f.time_s, f.position, f.damage])
			break
	print("END %s t=%.2f x=%.2f y=%.2f z=%.2f GS=%.2f KIAS=%.2f" %
		[mode, f.time_s, f.position.x, f.position.y, f.position.z, f.gs_kt, f.ias_kt])
	_check(not f.crashed and on_runway, mode + " terrain or lateral excursion")
	if mode in ["engine", "fuel", "pump"]:
		_check(absf(cutoff - 5.0) < 0.06, mode + " cutoff time")
	match mode:
		"takeoff":
			_check(was_air and not touched and f.agl_m > 55.0 and f.vsi_fpm > 520.0, "takeoff climb")
		"neutral":
			_check(not was_air and f.on_ground and f.ias_kt > 85.0, "neutral yoke")
		"pump":
			_check(saw_stop and f.engine_running and absf(f.ias_kt - 88.0) < 1.0, "pump recovery")
		"engine", "fuel", "wind":
			_check(touched and f.on_ground and f.gs_kt < 0.3, mode + " landing roll")
			_check(absf(contact.z) < 560.0 and min_clear >= 10.0, mode + " threshold")
			_check(f.worst_fpm < 560.0 and f.position.z > -570.0, mode + " touchdown")
			_check(saw_stop == (mode != "wind"), mode + " engine state")
