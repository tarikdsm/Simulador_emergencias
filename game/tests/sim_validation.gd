extends SceneTree
## Testes sem renderização. A saída é 1 se qualquer limite de aceitação falhar.

const Flight := preload("res://sim/flight.gd")
const Aero := preload("res://sim/aero.gd")
const Env := preload("res://tests/sim_env.gd")
const Obstacles := preload("res://world/obstacles.gd")
const HZ := 120
const DT := 1.0 / HZ

var checks := 0
var faults := 0


func _init() -> void:
	_calibration()
	_axes()
	_performance()
	_field()
	_systems()
	_collisions()
	if checks < 100:
		faults += 1
		printerr("FAIL incomplete simulation suite")
	print("SIMULATION checks=%d failures=%d" % [checks, faults])
	quit(1 if faults else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		printerr("FAIL ", label)


func _advance(f, seconds: float, controls: Dictionary = {}) -> void:
	for i in roundi(seconds * HZ):
		f.step(DT, controls)


func _calibration() -> void:
	_check(absf(Aero.density(0) - 1.225) < 0.0001, "ISA sea level")
	_check(absf(Aero.density(3000) - 0.909) < 0.002, "ISA 3000 m")
	var f := Flight.new(Env.new())
	for flap in [0, 10, 20, 30]:
		for indicated in [0.0, 40.0, 48.0, 57.0, 68.0, 110.0, 163.0, 180.0]:
			var cas := Aero.calibrated(indicated, flap)
			_check(absf(Aero.indicated(cas, flap) - indicated) < 0.001, "KIAS/KCAS round trip")
		var crit := Aero.critical_alpha(flap)
		var cl := Aero.wing_cl(crit, flap)
		var vs := sqrt(2.0 * f.mass * Aero.G / (Aero.RHO0 * Aero.S * cl)) / Aero.KT
		var goal: float = {0: 53.0, 10: 50.5, 20: 49.2, 30: 48.0}[flap]
		print("STALL flaps=%d CAS=%.2f IAS=%.2f" % [flap, vs, Aero.indicated(vs, flap)])
		_check(absf(vs - goal) < 0.3, "stall point %d" % flap)
		_check(cl > Aero.wing_cl(crit + 0.09, flap), "post-stall lift")
		_check(Aero.section_drag(cl, flap, 0.85) < Aero.section_drag(cl, flap, 1.0), "ground effect")
	_check(Aero.section_drag(0.8, 30, 1) > Aero.section_drag(0.8, 0, 1), "flap drag")
	_check(absf(Aero.calibrated(68.0, 0.0) - 68.4) < 0.1, "glide calibration")


func _axes() -> void:
	var env := Env.new()
	var f := Flight.new(env)
	_advance(f, 3.0)
	_check(f.on_ground and f.gs_kt < 0.05 and absf(f.position.y - 1.25) < 0.005, "ground equilibrium")
	_check(f.touchdowns == 0 and absf(f.load_g - 1.0) < 0.01, "spawn without impact")
	f.reset(Vector3.UP * 350.0, 80.0, 90.0, 300.0)
	_check(f.velocity.x > 39.0 and absf(f.velocity.z) < 0.01, "heading east")
	_check(absf(f.vsi_fpm + 300.0) < 0.1 and absf(f.agl_m - 350.0) < 0.01, "sink and ground height")
	_check(absf(f.alt_ft - 1100.0 / Aero.FT) < 0.1, "field elevation")
	for sign_axis in [-1.0, 1.0]:
		f.reset(Vector3.UP * 450.0, 80.0)
		var start := f.pitch_deg
		_advance(f, 0.35, {"pitch": sign_axis, "assisted": false})
		_check(sign_axis * (f.pitch_deg - start) > 1.0, "manual pitch")
		f.reset(Vector3.UP * 450.0, 80.0)
		_advance(f, 0.40, {"roll": sign_axis, "assisted": false})
		_check(sign_axis * f.bank_deg > 2.0, "manual roll")
		f.reset(Vector3.UP * 450.0, 80.0)
		_advance(f, 0.30, {"yaw": sign_axis, "assisted": false})
		_check(sign_axis * wrapf(f.heading_deg, -180.0, 180.0) > 0.3, "manual yaw")
	f.reset(Vector3.UP * 450.0, 80.0)
	_advance(f, 5.0, {"roll": 1.0})
	_check(f.bank_deg > 32.0 and f.bank_deg < 45.0 and f.heading_deg > 27.0, "assisted bank")
	_check(f.load_g > 1.17 and absf(f.slip_deg) < 3.0, "turn load and slip")
	_advance(f, 6.0)
	_check(absf(f.bank_deg) < 0.4 and absf(f.basis.determinant() - 1.0) < 0.0001, "wings level")
	f.reset(Vector3.UP * 500.0, 88.0)
	_advance(f, 5.0)
	var track := f.position
	env.air = Vector3(5.0, 0.0, 3.0)
	f.reset(Vector3.UP * 500.0, 88.0)
	_advance(f, 5.0)
	_check(f.position.distance_to(track + env.air * 5.0) < 0.015, "wind relative to air, not ground")


func _performance() -> void:
	var f := Flight.new(Env.new())
	f.elevation = 0.0
	f.reset(Vector3.UP * 25.0, 74.0)
	_advance(f, 25.0, {"throttle": 1.0})
	print("CLIMB IAS=%.2f VSI=%.1f" % [f.ias_kt, f.vsi_fpm])
	_check(absf(f.vsi_fpm - 730.0) < 60.0 and absf(f.ias_kt - 74.0) < 1.0, "climb")
	f.reset(Vector3.UP * 50.0, 129.0)
	_advance(f, 20.0, {"throttle": 1.0})
	print("MAX TAS=%.2f VSI=%.1f" % [f.tas_kt, f.vsi_fpm])
	_check(absf(f.tas_kt - 126.0) < 2.0 and absf(f.vsi_fpm) < 50.0, "maximum level speed")
	f.reset(Vector3.UP * 500.0, 80.0)
	f.fail(&"engine")
	_advance(f, 23.0)
	var start := f.position
	_advance(f, 30.0)
	var glide := (start.z - f.position.z) / (start.y - f.position.y)
	print("GLIDE IAS=%.2f ratio=%.3f VSI=%.1f" % [f.ias_kt, glide, f.vsi_fpm])
	_check(absf(f.ias_kt - 68.0) < 1.0 and absf(glide - 9.1) < 0.55, "power-off glide")
	_check(not f.engine_running and f.rpm > 700 and f.power < 0.001, "windmilling propeller")
	f.reset(Vector3.UP * 500.0, 68.0, 0.0, 768.0)
	f.fail(&"engine")
	start = f.position
	_advance(f, 20.0, {"assisted": false})
	var raw := (start.z - f.position.z) / (start.y - f.position.y)
	print("MANUAL GLIDE IAS=%.2f ratio=%.3f" % [f.ias_kt, raw])
	_check(absf(raw - 9.1) < 0.7 and absf(f.ias_kt - 68.0) < 3.0, "unassisted glide")
	f.reset(Vector3.UP * 500.0, 80.0)
	f.fail(&"engine")
	var warned := false
	var broke := false
	for i in 10 * HZ:
		f.step(DT, {"assisted": false, "pitch": f.time_s * 0.05})
		if f.stalled:
			broke = true
			break
		warned = warned or f.stall_warning
	_check(warned and broke and f.aoa_deg > 14.0, "angle of attack stall and warning")
	_advance(f, 4.0, {"pitch": -0.12})
	_check(not f.stalled and f.position.y > 385.0, "stall recovery")


func _field() -> void:
	var env := Env.new()
	var f := Flight.new(env)
	f.elevation = 0.0
	f.reset(Vector3.ZERO, 0.0, 0.0, 0.0, 10)
	_advance(f, 2.0, {"throttle": 1.0, "brake": 1.0})
	_check(f.rpm >= 2300.0 and f.rpm <= 2400.0, "static RPM")
	var roll := 0.0
	for i in 32 * HZ:
		var pitch := 1.0 if f.ias_kt >= 47.0 and roll == 0.0 else 0.0
		f.step(DT, {"throttle": 1.0, "pitch": pitch})
		if not f.on_ground and roll == 0.0:
			roll = -f.position.z
		if f.agl_m >= 16.49:
			break
	print("TAKEOFF roll=%.1f over_50ft=%.1f IAS=%.2f" % [roll, -f.position.z, f.ias_kt])
	_check(absf(roll - 293.0) < 40.0 and f.touchdowns == 0, "takeoff on pavement")
	_check(absf(-f.position.z - 497.0) < 56.0 and absf(f.ias_kt - 56.0) < 4.0, "50 ft obstacle")
	f.reset(Vector3.UP * 45.0, 68.0, 0.0, 740.0, 30)
	f.fail(&"engine")
	var touchdown := Vector3.ZERO
	for i in 30 * HZ:
		var flare := 0.70 if f.agl_m < 8.0 and f.touchdowns == 0 else 0.0
		f.step(DT, {"pitch": flare, "brake": 1.0 if f.touchdowns else 0.0})
		if f.touchdowns and touchdown == Vector3.ZERO:
			touchdown = f.position
		if f.gs_kt < 0.15:
			break
	var distance := f.position.distance_to(touchdown)
	print("LANDING roll=%.2f sink=%.1f" % [distance, f.touchdown_fpm])
	_check(f.on_ground and f.touchdowns == 1 and f.gs_kt < 0.15, "braked stop")
	_check(absf(distance - 175.0) < 35.0 and f.worst_fpm < 450.0, "flare")
	_check(not f.crashed and f.damage.values().max() < 0.001, "normal landing damage")
	env.kind = &"water"
	f.reset(Vector3.UP * 4.0, 64.0, 0.0, 450.0)
	_advance(f, 17.0, {"throttle": 0.0})
	_check(f.in_water and not f.engine_running and f.gs_kt < 1.0, "ditching")
	_check(f.position.y > 0 and f.position.y < 0.7 and f.touchdowns == 1, "water buoyancy")


func _systems() -> void:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP * 500.0, 88.0)
	f.fail(&"pump")
	_advance(f, 3.0)
	_check(not f.engine_running and f.fuel_flow_lph == 0, "mechanical pump")
	_advance(f, 2.0, {"pump": true})
	_check(f.engine_running and f.power > 0.4, "auxiliary pump")
	f.fail(&"engine")
	_advance(f, 2.0, {"pump": true, "starter": true})
	_check(not f.engine_running, "irrecoverable engine")
	f.reset(Vector3.ZERO)
	_advance(f, 2.0, {"mixture": 0.0})
	_check(f.rpm < 10.0 and not f.engine_running, "mixture cut")
	_advance(f, 1.0, {"mixture": 1.0, "starter": true})
	_check(f.engine_running, "restart")
	f.fail(&"alternator")
	_advance(f, 0.5, {"flaps": 20})
	_check(f.volts < 26.0 and f.battery < 1 and f.flaps > 0.0, "alternator and flap travel")
	f.battery = 0.0
	var stuck := f.flaps
	_advance(f, 1.0)
	_check(f.volts == 0.0 and f.flaps == stuck and f.engine_running, "battery and magnetos")
	f.reset(Vector3.UP * 500.0, 80.0)
	f.fail(&"fire")
	_advance(f, 1.5)
	_check(f.fire > 0.4 and f.damage[&"engine"] > 0, "engine fire")
	_advance(f, 4.0, {"fuel": false})
	_check(f.fire == 0 and not f.engine_running, "fire starvation")
	f.reset(Vector3.UP * 900.0, 80.0)
	f.fail(&"partial")
	f.fail(&"pitot")
	_advance(f, 5.0, {"throttle": 1.0})
	_check(f.engine_running and f.power < 0.5, "partial power")
	_check(absf(f.ias_kt - Aero.indicated(f.cas_kt, f.flaps)) > 1.0, "pitot independent of true air")
	_advance(f, 11.0, {"pitot_heat": true})
	_check(not f.failures.has(&"pitot") and absf(f.ias_kt - Aero.indicated(f.cas_kt, f.flaps)) < 0.001, "pitot heat")
	f.fail(&"flaps")
	f.fail(&"elevator")
	f.fail(&"aileron")
	f.fail(&"brake_l")
	var old := f.elevator
	_advance(f, 0.4, {"pitch": 1.0, "roll": 1.0, "brake": 1.0, "flaps": 10, "assisted": false})
	_check(absf(f.elevator - old) < 0.001 and absf(f.aileron) <= 0.17, "jammed controls")
	_check(f.flaps == 0.0 and f.brake_l == 0.0 and f.brake_r == 1.0, "brake and flap failures")
	f.reset(Vector3.ZERO)
	f.fail(&"fuel_leak")
	_advance(f, 1.0)
	_check(f.fuel_l < Flight.TANK_L - 1.0, "leak")


func _collisions() -> void:
	var env := Env.new()
	var f := Flight.new(env)
	for test in [[1.48, 7.01, 18.35, 16.5], [-12.2, 8.75, 20.91, 16.1], [8.0, 7.19, 17.34, 13.1]]:
		var pavement: bool = test[0] == 1.48
		env.kind = &"paved" if pavement else &"dirt"
		f.reset(Vector3.UP * 1.4, 35.0)
		f.fail(&"engine")
		f.basis = Basis(Vector3.RIGHT, deg_to_rad(test[0]))
		f.velocity = Vector3(0.0, -test[1], -test[2])
		f.omega.x = deg_to_rad(test[3])
		f._read_state()
		_advance(f, 3.0, {"assisted": false})
		print("IMPACT %s pitch=%.1f up=%.2f nose=%.2f tail=%.2f" % [env.kind, test[0], f.basis.y.y, f.damage[&"gear_n"], f.damage[&"tail"]])
		if pavement:
			_check(not f.crashed and f.basis.y.y > 0.9 and f.damage[&"gear_l"] > 0.05, "hard paved touchdown")
		else:
			_check(f.crashed and f.basis.y.y < -0.70 and f.damage[&"gear_n"] > 0.75, "soil nose-over")
	env.kind = &"paved"
	env.obstacles = Obstacles.new()
	env.obstacles.add_tree(Vector3(-5.0, 0.0, -10.0), 16.0, 0.14)
	f.reset(Vector3.UP * 7.0, 105.0)
	var detached := false
	for i in 32:
		f.step(DT, {})
		for event in f.events:
			detached = detached or (event.type == &"detach" and event.part == &"wing_l")
	_check(detached and f.detached[&"wing_l"] and not f.detached[&"wing_r"], "swept tree contact")
	_check(f.dents[&"wing_l"].x < -4.0 and f.bank_deg < 0.0, "local dent and roll")
	f.reset(Vector3.UP * 200.0, 90.0)
	_check(not f.crashed and not f.detached.values().has(true) and f.damage.values().max() == 0.0, "damage reset")
	f.strike(&"wing_r", f.position + Vector3.RIGHT * 4.0, 0.40, &"test")
	_advance(f, 0.16, {"assisted": false})
	_check(f.damage[&"wing_r"] >= 0.40 and f.bank_deg > 0.5, "damage changes lift")
