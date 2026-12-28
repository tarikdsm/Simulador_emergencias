# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Ensaio da hélice, do eixo e do motor. Comparação de custo com "-- perf".

const Flight := preload("res://sim/flight.gd")
const Aero := preload("res://sim/aero.gd")
const Prop := preload("res://sim/propeller.gd")
const Env := preload("res://tests/sim_env.gd")
const HZ := 120
const DT := 1.0 / HZ
const FULL := {"throttle":1.0, "brake":1.0, "assisted":false}
const STOP := {"throttle":0.0, "brake":1.0, "assisted":false}
const CRUISE := [
	# Altitude de pressão (ft), KTAS, RPM, % da potência máxima, US gal/h.
	[2000, 90, 2100, 44, 6.6],
	[2000, 104, 2300, 57, 8.1],
	[2000, 115, 2500, 73, 9.9],
	[4000, 109, 2400, 61, 8.5],
	[6000, 101, 2300, 51, 7.4],
	[6000, 119, 2600, 73, 9.9],
]

var checks := 0
var failures := 0


class Airport extends Env:
	var weather := 0


func _init() -> void:
	if "perf" in OS.get_cmdline_user_args():
		_performance()
	else:
		_map()
		_start_stop()
		_axle()
		_rotation()
		for weather in [0, 2]:
			_abort(weather)
		_cruise()
	print("SHAFT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _map() -> void:
	var minimum := INF
	var peak := 0.0
	var trials := 0
	for density in [1.225, 0.85]:
		for rpm in range(0, 4201, 60):
			var n := rpm / 60.0
			for u in range(0, 141):
				var load := Prop.loads(n, u / Prop.DIAMETER, density)
				var p := TAU * n * load.y
				var output := load.x * u
				minimum = minf(minimum, p - output)
				if p > 0.0:
					peak = maxf(peak, output / p)
				trials += 1
				if not load.is_finite():
					_check(false, "non-finite propeller force")
					return
	_check(minimum >= -0.001 and peak < 1.0, "propeller work and losses, including windmilling")
	_check(Prop.loads(0, 0, Aero.RHO0) == Vector2.ZERO, "stopped, no axial speed")
	for ratio in [0.8, 0.95, 1.25]:
		var a := Prop.loads(25.0 * (ratio - 0.00001), 25.0, Aero.RHO0)
		var b := Prop.loads(25.0 * (ratio + 0.00001), 25.0, Aero.RHO0)
		_check(a.distance_to(b) < 0.1, "continuous map at %.2f" % ratio)
	var max_error := 0.0
	for u in [0., 15., 35., 50., 65., 80.]:
		var prior := -INF
		for i in 21:
			var power := 0.05 * i
			var rpm := Prop.equilibrium(u, 1.11, power, true, false)
			var load := Prop.loads(rpm / 60.0, u / Prop.DIAMETER, 1.11)
			_check(load.x >= prior - 0.001, "monotone thrust")
			prior = load.x
			max_error = maxf(max_error, absf(Prop.throttle_for(u, 1.11, load.x) - power))
	_check(max_error < 0.00005, "stationary inverse")
	print("MAP samples=%d min_loss_W=%.6f eta_max=%.4f max_inverse_error=%.8f" % [
			trials, minimum, peak, max_error])


func _start_stop() -> void:
	var f := Flight.new(Env.new())
	f.elevation = 0.0
	f.reset(Vector3.ZERO)
	var idle := f.rpm
	_check(idle > 550 and idle < 800 and f._aero.thrust > 0, "running at idle")
	var n := idle / 60.0
	var load := f._aero.blade_torque
	f.step(DT, FULL)
	var expected := Prop.engine(n, f.power, f.rho, true, false) - load
	var measured := (f.rpm / 60.0 - n) * TAU * Prop.INERTIA / DT
	_check(absf(measured - expected) < 0.002, "angular impulse")
	var at_50 := 0.0
	var at_90 := 0.0
	for i in range(1, 5 * HZ):
		var before := f.rpm
		f.step(DT, FULL)
		_check(f.rpm >= before - 0.02, "static rpm rise")
		if at_50 == 0.0 and f.rpm > lerpf(idle, 2350.0, 0.5):
			at_50 = f.time_s
		if at_90 == 0.0 and f.rpm > lerpf(idle, 2350.0, 0.9):
			at_90 = f.time_s
	print("STATIC idle=%.2f rpm=%.2f thrust_N=%.2f torque_Nm=%.2f t50=%.3f t90=%.3f" % [
			idle, f.rpm, f._aero.thrust, f._aero.shaft_torque, at_50, at_90])
	_check(f.rpm > 2300 and f.rpm < 2400.0 and absf(f._aero.advance_ratio) < 0.005, "static rpm")
	_check(at_50 > 0.15 and at_90 > at_50 and at_90 < 2.0, "rotor inertia")
	var power := f.power
	f.step(DT, {"mixture":0.0, "brake":1.0, "throttle":0.0})
	_check(not f.engine_running and f.rpm > 2250 and f.power < power, "combustion ends before spin")
	_check(f._aero.shaft_torque < 0.0 and f._aero.thrust > 1500.0 and f.fuel_flow_lph == 0.0,
			"rotating inertia after cut")
	for i in 5 * HZ:
		f.step(DT, STOP)
	_check(f.rpm == 0.0 and not f.engine_running and f._aero.thrust <= 0., "stops on cutoff")
	for i in HZ:
		f.step(DT, {"mixture":1.0, "brake":1.0})
	_check(not f.engine_running and f.rpm == 0.0, "no spontaneous ignition below breakaway")
	for i in 2 * HZ:
		f.step(DT, {"starter":true, "brake":1.0})
	print("RESTART t=2s running=%s rpm=%.1f" % [f.engine_running, f.rpm])
	_check(f.engine_running and f.rpm > 670.0 and f.rpm < 900.0, "starter turns shaft")
	_check(f.throttle == 0.0 and f._start_air_s>0., "starter leaves lever at idle")
	for i in 4 * HZ: f.step(DT, {"throttle":0.0, "brake":1.0})
	_check(f._start_air_s == 0.0 and absf(f.rpm-idle)<2.0, "start air returns to normal")
	f.engine_running = false
	f.rpm = 0.0
	for i in HZ: f.step(DT, {"starter":true, "power_limit":.05, "brake":1.0})
	_check(f.engine_running and f.power<=.05 and f._start_air_s>0., "limited during start")
	f.step(DT, {"fuel":false, "brake":1.0})
	_check(not f.engine_running and f._start_air_s==0., "fuel cutoff cancels start")
	f.reset(Vector3.UP * 900.0, 85.0)
	for i in 6 * HZ:
		f.step(DT, {"supply":false})
	_check(f.rpm > 700 and f._aero.blade_torque < 0 and f._aero.thrust < 0, "windmilling")
	var cold_rpm := f.rpm
	for i in 4 * HZ:
		f.step(DT, {"throttle":1.0, "power_limit":0.05})
	_check(f.engine_running and f.power <= 0.051 and f.rpm > cold_rpm, "recovery under power cap")


func _axle() -> void:
	var f := Flight.new(Env.new())
	for i in 4 * HZ:
		f.step(DT, {})
	# Equilíbrio global de forças e momentos no CG. O pequeno ângulo da
	# aeronave sobre as rodas modifica os braços projetados na horizontal.
	var force := f.basis * f._aero.force
	var moment := f.basis * f._aero.moment
	var main_z := (f.basis * Vector3(0.0, -1.25, 0.38)).z
	var nose_z := (f.basis * Vector3(0.0, -1.25, -1.27)).z
	var nose_n := (main_z * (f.mass * Aero.G - force.y) - f.position.y * force.z - moment.x) / (main_z - nose_z)
	var expected := (nose_n - 11343.0 * 0.38 / 1.65) / 47000.0
	var nose := f.flex.gear_n[0].y
	print("AXLE idle_N=%.2f predicted_mm=%.3f observed_mm=%.3f GS=%.4f" % [
			f._aero.thrust, 1000.0 * expected, 1000.0 * nose, f.gs_kt])
	_check(nose > 0.0 and absf(nose - expected) < 0.00015 and f.gs_kt < 0.05, "static nose compression")


func _rotation() -> void:
	var f := Flight.new(Env.new())
	f.rpm = 1920.0
	f.power = 0.72
	f.omega.x = 0.15
	f._aero.evaluate(f)
	var positive := f._aero.moment.y
	f.omega.x *= -1.0
	f._aero.evaluate(f)
	var gyro := 0.5 * (positive - f._aero.moment.y)
	_check(absf(gyro + 0.15 * Prop.INERTIA * TAU * 32.0) < 0.001, "gyroscopic precession sign and magnitude")
	f.omega = Vector3.ZERO
	f.velocity = Vector3.FORWARD * 40.0
	f._read_state()
	f._aero.evaluate(f)
	var fast := f._aero.thrust
	var j := f._aero.advance_ratio
	f.velocity *= 0.5
	f._read_state()
	f._aero.evaluate(f)
	_check(f._aero.thrust > fast and absf(j - 2.0 * f._aero.advance_ratio) < 0.000001, "advance ratio")
	f.in_water = true
	f.step(DT, FULL)
	_check(f.rpm == 0 and f._aero.thrust == 0 and f._aero.roll_torque == 0., "water inhibits propeller")


func _abort(weather: int) -> void:
	var env := Airport.new()
	env.weather = weather
	var f := Flight.new(env)
	for i in 25 * HZ:
		f.step(DT, {"throttle":1.0})
		if f.velocity.length() >= 25.0:
			break
	var at_cut := f.position
	var right := f.velocity.cross(Vector3.UP).normalized()
	var initial := f.rpm
	var torque := f._aero.roll_torque
	var before := float(f.compression.gear_l) - float(f.compression.gear_r)
	_check(f.on_ground and f.velocity.length() >= 25.0 and initial > 2200.0 and torque > 0., "powered roll")
	f.fail(&"engine")
	f.step(DT, STOP)
	var cut := f._aero.roll_torque
	var peak := 0.0
	var after := before
	for i in 25 * HZ:
		f.step(DT, STOP)
		peak = maxf(peak, absf((f.position - at_cut).dot(right)))
		after = minf(after, float(f.compression.gear_l) - float(f.compression.gear_r))
		if f.gs_kt < 0.25:
			break
	print("ABORT wet=%s rpm=%.1f roll_Nm=%.1f/%.1f compression_mm=%.3f/%.3f drift_m=%.3f stop_m=%.2f" % [
			weather, initial, torque, cut, before * 1000.0, after * 1000.0, peak, f.position.distance_to(at_cut)])
	_check(cut < -150.0 and before > 0 and after < 0, "cut transfers load across main wheels")
	_check(not f.crashed and f.gs_kt < 0.25 and f.rpm < 1.0 and peak < 8.0, "safe stop after power cut")


func _cruise() -> void:
	var f := Flight.new(Env.new())
	f.elevation = 0.0
	for row in CRUISE:
		var h: float = row[0] * Aero.FT
		var tas: float = row[1]
		var ias := Aero.indicated(tas * sqrt(Aero.density(h) / Aero.RHO0), 0.)
		f.reset(Vector3.UP * h, ias)
		for i in HZ * 35:
			# O piloto de bancada só corrige potência para zerar o variômetro.
			f.fuel_l = Flight.TANK_L
			f.step(DT, {"throttle":clampf(f.throttle - f.vsi_fpm * DT * 0.0003, 0.0, 1.0)})
		var percent := (f._aero.shaft_torque * f.rpm) / (Prop.RATED_NM * 27.0)
		var gph := f.fuel_flow_lph / 3.785411784
		print("CRUISE ft=%d TAS=%.2f vsi=%.1f rpm=%.1f/%d shaft_pct=%.2f/%d gph=%.2f/%.1f" % [
				row[0], f.tas_kt, f.vsi_fpm, f.rpm, row[2], percent, row[3], gph, row[4]])
		_check(absf(f.tas_kt - tas) < 0.5 and absf(f.vsi_fpm) < 8, "steady cruise")
		_check(absf(f.rpm - row[2]) < 130.0 and absf(percent - row[3]) < 7.0, "cruise prop and power")
		_check(absf(gph - row[4]) < 1.5, "cruise flow")


func _performance() -> void:
	var f := Flight.new(Env.new())
	var times: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	for rep in 17:
		for order in 2:
			var j := (order + rep) % 2
			f.dynamic_propulsion = j == 1
			f.reset(Vector3.UP * 800.0, 85.)
			for tick in HZ * 12:
				if tick == HZ * 6:
					f.fail(&"engine")
				var c := {"throttle":0.55 + 0.40 * sin(0.8 * f.time_s), "roll":0.22 * cos(0.9 * f.time_s)}
				var t := Time.get_ticks_usec()
				f.step(DT, c)
				var elapsed := Time.get_ticks_usec() - t
				if rep > 0:
					times[j].push_back(elapsed)
			_check(not f.crashed and f.position.is_finite(), "performance trajectory")
	for i in 2:
		times[i].sort()
		var count := times[i].size()
		var total := 0.0
		for x in times[i]:
			total += x
		print("CPU dynamic=%s n=%d mean_us=%.2f p50=%d p95=%d p99=%d" % [
				i, count, total / count, times[i][count >> 1], times[i][int(count * 0.95)], times[i][int(count * 0.99)]])
