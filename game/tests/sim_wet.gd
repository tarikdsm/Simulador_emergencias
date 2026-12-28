# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Frenagem a partir do mesmo estado de solo, isolando pista e velocidade.
## O vento permanece nulo mesmo na tempestade desta bancada.

const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const DT := 1.0 / 120.0
const COMMAND := {"assisted": false, "brake": 1.0, "throttle": 0.0}


class WeatherSurface extends Env:
	var weather := 0


class CountingSurface extends Env:
	var queries := 0
	var weather: int:
		get:
			queries += 1
			return 2


var checks := 0
var failures := 0


func _init() -> void:
	_forces()
	_distances()
	_drift()
	if OS.get_cmdline_user_args().has("perf"):
		_timing()
	if checks < 120:
		printerr("FAIL incomplete wet-surface suite")
		failures += 1
	print("WET checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _ground(env, speed: float, side: float) -> Flight:
	var f := Flight.new(env)
	f.fail(&"engine")
	# Isolar a aderência. O corte de um motor em rotação transfere momento
	# às rodas e é medido separadamente em sim_shaft.gd.
	f.rpm = 0.0
	f.velocity = Vector3(side, 0.0, -speed)
	f._read_state()
	f.brake_l = 1.0
	f.brake_r = 1.0
	return f


func _reaction(env, speed: float, side: float, brake := 1.0) -> Vector3:
	var f := _ground(env, speed, side)
	f.brake_l = brake
	f.brake_r = brake
	f._contacts.support(f, DT)
	return f._contacts.force


func _forces() -> void:
	var env := WeatherSurface.new()
	var dry := _reaction(env, 25.0, 2.0)
	_check(_reaction(Env.new(), 25.0, 2.0) == dry, "missing weather is dry")
	env.weather = 1
	_check(_reaction(env, 25.0, 2.0) == dry, "crosswind alone keeps dry friction")
	env.weather = 2
	var rain := _reaction(env, 25.0, 2.0)
	_check(dry.z > rain.z and rain.z > 0.0, "wet braking reduction")
	_check(dry.x < rain.x and rain.x < 0.0, "wet cornering reduction")
	_check(is_equal_approx(dry.y, rain.y), "normal force unchanged")
	_check(rain.dot(Vector3(2.0, 0.0, -25.0)) <= 0.0, "passive friction")
	var back := _reaction(env, -25.0, -2.0)
	_check(absf(back.x + rain.x) < 0.1 and absf(back.z + rain.z) < 0.1, "reverse motion")
	_check(_reaction(env, 25.0, 0.0, 0.0) == _reaction(Env.new(), 25.0, 0.0, 0.0), "free rolling")
	var slow := _reaction(env, 1.0, 0.0)
	var slow_dry := _reaction(Env.new(), 1.0, 0.0)
	_check(absf(slow.z / slow_dry.z - 1.0) < 0.01, "low-speed paved grip")
	var fast := _reaction(env, 25.0, 0.0)
	var fast_dry := _reaction(Env.new(), 25.0, 0.0)
	_check(fast.z / fast_dry.z < 0.80, "speed-dependent loss on pavement")
	var combined := _reaction(env, 4.0, 2.0)
	var lateral_only := _reaction(env, 4.0, 2.0, 0.0)
	var wet_limit := 0.74 * (1.0 - 0.45 * 20.0 / 245.0)
	_check(Vector2(combined.x, combined.z).length() <= combined.y * wet_limit + 0.01, "friction circle")
	_check(absf(combined.x) < absf(lateral_only.x), "less cornering available under hard braking")
	var no_wind := _reaction(env, 21.0, 0.3)
	env.air = Vector3(7.0, 0.3, -12.0)
	_check(_reaction(env, 21.0, 0.3) == no_wind, "ground-relative wheel speed")
	env.kind = &"dirt"
	var dirt := _reaction(env, 25.0, 0.0)
	env.weather = 0
	_check(_reaction(env, 25.0, 0.0) == dirt, "bare soil unchanged")
	var counted := CountingSurface.new()
	var probe := _ground(counted, 25.0, 0.0)
	probe._contacts.support(probe, DT)
	_check(counted.queries == 1, "single weather lookup on ground")
	probe.reset(Vector3.UP * 100.0, 80.0)
	for i in 120:
		probe.step(DT, COMMAND)
	_check(counted.queries == 1, "no weather lookup for tires in flight")
	print("FORCE vx=2 vz=-25 dry_N=%s wet_N=%s" % [dry, rain])


func _stop(kind: StringName, weather: int, speed: float, side := 0.0, switch_at := -1,
		steer := false) -> Dictionary:
	var env := WeatherSurface.new()
	env.kind = kind
	env.weather = weather
	var f := _ground(env, speed, side)
	var command := COMMAND.duplicate()
	var peak := 0.0
	var steps := 0
	var heading := 0.0
	while steps < 3600 and f.gs_kt >= 0.25:
		if steps == switch_at:
			env.weather = 2
		if steer and steps % 12 == 0:
			var heading_error := wrapf(-f.heading_deg, -180.0, 180.0)
			command.yaw = clampf(heading_error * 0.06 - 0.035 * f.position.x, -0.5, 0.5)
		f.step(DT, command)
		steps += 1
		peak = maxf(peak, absf(f.position.x))
		heading = maxf(heading, absf(wrapf(f.heading_deg, -180.0, 180.0)))
	var distance := -f.position.z
	_check(f.on_ground and f.gs_kt < 0.25 and not f.crashed and is_zero_approx(f.damage.values().max()),
			"undamaged stop %s %d %.1f" % [kind, weather, speed])
	_check(absf(f.time_s - steps * DT) < 0.000001 and steps > 0, "fixed step count")
	var stopped := f.position
	for i in 240:
		f.step(DT, COMMAND)
	_check(f.gs_kt < 0.04 and f.position.distance_to(stopped) < 0.12, "settles without creep")
	return {"d": distance, "steps": steps, "drift": peak, "heading": heading}


func _distances() -> void:
	for kind in [&"paved", &"grass"]:
		var prior := 1.0
		for speed in [2.0, 15.0, 25.0, 30.0]:
			var dry := _stop(kind, 0, speed)
			var wet := _stop(kind, 2, speed)
			var ratio: float = wet.d / dry.d
			print("STOP %s v=%.1f dry_m=%.3f wet_m=%.3f ratio=%.4f steps=%d/%d" %
					[kind, speed, dry.d, wet.d, ratio, dry.steps, wet.steps])
			_check(ratio >= 1.0 and wet.steps >= dry.steps, "longer wet stop")
			_check(ratio > prior - 0.001, "loss grows with speed")
			if speed == 25.0:
				_check(ratio > 1.10 and ratio < 1.65, "measurable wet penalty")
				var mixed := _stop(kind, 0, speed, 0.0, 120)
				_check(dry.d < mixed.d and mixed.d < wet.d, "storm during rollout")
			elif speed == 2.0 and kind == &"paved":
				_check(ratio < 1.02, "taxi speed braking")
			prior = ratio


func _drift() -> void:
	for kind in [&"paved", &"grass"]:
		var dry := _stop(kind, 0, 25.0, 2.0)
		var rain := _stop(kind, 2, 25.0, 2.0)
		var opposite := _stop(kind, 2, 25.0, -2.0)
		var controlled := _stop(kind, 2, 25.0, 2.0, -1, true)
		print("DRIFT %s dry_m=%.3f wet_m=%.3f mirror_m=%.3f heading_deg=%.3f controlled_m=%.3f" %
				[kind, dry.drift, rain.drift, opposite.drift, rain.heading, controlled.drift])
		_check(rain.drift > dry.drift, "increased lateral excursion")
		_check(rain.drift < 12.0 and rain.heading < 15.0, "bounded drift")
		_check(controlled.drift < 4.0 and controlled.drift < rain.drift * 0.5, "rudder reduces drift")
		_check(absf(rain.drift - opposite.drift) < 0.10, "symmetric drift")


func _timing() -> void:
	# Alternar os estados no mesmo processo. Medir só a função de suporte
	# com o mesmo peso, velocidade e comandos. Usar lotes para reduzir ruído.
	var env := WeatherSurface.new()
	var f := _ground(env, 25.0, 1.0)
	var samples := [PackedFloat64Array(), PackedFloat64Array()]
	for j in 2100:
		for k in 2:
			var wet := (j + k) % 2
			env.weather = 2 * wet
			var start := Time.get_ticks_usec()
			for i in 8:
				f._contacts.support(f, DT)
			var elapsed := Time.get_ticks_usec() - start
			if j >= 100:
				samples[wet].append(elapsed / 8.0)
	for k in 2:
		samples[k].sort()
		print("SUPPORT wet=%d p50_us=%.3f p95_us=%.3f n=%d" %
				[k, samples[k][1000], samples[k][1900], samples[k].size() * 8])
