# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Água calma, forças localizadas, sinais e tolerância aos comandos da missão.
## Opções após "--" incluem matrix, stress e perf, combináveis.

const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const Region := preload("res://world/region.gd")
const Sortie := preload("res://play/sortie.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const DT := 1.0 / 120.0
const UNPOWERED := {"assisted": false, "throttle": 0.0}


class Shore extends Env:
	func surface(x: float, _z: float) -> StringName:
		return &"water" if x <= 0.0 else &"grass"


var options := OS.get_cmdline_user_args()
var checks := 0
var failures := 0


func _init() -> void:
	_wheel_probes()
	_hull_probes()
	_wing_probes()
	_dynamic()
	_mission()
	_stress(160 if options.has("stress") else 16)
	if checks < 40:
		printerr("FAIL incomplete ditching suite")
		failures += 1
	print("WATER checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _fixture(h: float, bank: float, pitch: float, speed: float, sink: float, turn := 0.0) -> Flight:
	var env := Env.new()
	env.kind = &"water"
	var f := Flight.new(env)
	f.reset(Vector3.UP * h, 64.0, 0.0, 0.0, 0, 0.0)
	f.basis = Basis.from_euler(Vector3(deg_to_rad(pitch), 0.0, -deg_to_rad(bank)))
	f.velocity = Vector3(0.0, -sink, -speed)
	f.omega.z = turn
	f._read_state()
	return f


func _probe(f: Flight) -> Flight:
	f._contacts.support(f, DT)
	return f


func _wheel_probes() -> void:
	var dry := _probe(_fixture(1.34, 0, 0, 35, 0))
	var skim := _probe(_fixture(1.28, 0, 0, 35, 0))
	var wheel := _probe(_fixture(1.16, 0, 0, 35, 0))
	var slow := _probe(_fixture(1.16, 0, 0, 15, 0))
	var missing := _fixture(1.16, 0, 0, 35, 0)
	for part in [&"gear_l", &"gear_r", &"gear_n"]:
		missing.detached[part] = true
	_probe(missing)
	_check(dry._contacts.force == Vector3.ZERO, "clear water")
	_check(skim._contacts.force.z > 0.0 and skim._contacts.force.z < wheel._contacts.force.z,
			"progressive wheel drag")
	_check(wheel._contacts.force.z > 2.0 * slow._contacts.force.z, "quadratic drag contribution")
	_check(wheel._contacts.moment.x < 0.0, "fixed gear produces nose-down moment")
	_check(missing._contacts.force == Vector3.ZERO, "detached wheels exert no force")
	_check(not wheel.in_water and wheel.ditch_time < 0.0 and wheel.touchdowns == 0, "no early wake")
	_check(wheel._structure.legs[0].force.z > 0.0, "load reaches leg")
	var nose := _probe(_fixture(0.85, 0, -20, 20, 1))
	_check(nose._contacts.force.z > 0.0 and not nose.in_water, "nose before cabin")
	print("WHEELS skim_N=%.2f wet_N=%.2f pitch_Nm=%.2f" %
			[skim._contacts.force.z, wheel._contacts.force.z, wheel._contacts.moment.x])


func _hull_probes() -> void:
	var shallow := _probe(_fixture(0.40, 0, 0, 0, 0))
	var deep := _probe(_fixture(0.20, 0, 0, 0, 0))
	var moving := _probe(_fixture(0.20, 0, 0, 35, 0))
	_check(shallow._contacts.force.y < shallow.mass * 9.80665, "partial buoyancy")
	_check(deep._contacts.force.y > deep.mass * 9.80665, "buoyancy rises with draft")
	_check(moving._contacts.force.y > deep._contacts.force.y, "forward pressure generates support")
	_check(moving._contacts.force.z > 0.0, "hull resists motion")
	for side in [-1.0, 1.0]:
		var roll := _probe(_fixture(0.20, 10.0 * side, 0, 0, 0))
		var pitch := _probe(_fixture(0.20, 0, 10.0 * side, 0, 0))
		var spin := _probe(_fixture(0.20, 0, 0, 0, 0, side))
		_check(side * roll._contacts.moment.z > 0.0, "restoring roll")
		_check(side * pitch._contacts.moment.x < 0.0, "restoring pitch")
		_check(side * spin._contacts.moment.z < 0.0, "rotational damping")
	var extreme := _fixture(0.0, 40, 25, 90, 76)
	extreme.omega = Vector3(4.0, -10.0, 20.0)
	_probe(extreme)
	var h := extreme._contacts._hydro
	var f := h.force - h._float_force
	var m := h.moment - h._float_moment
	var power := f.dot(h._speed) + m.dot(extreme.omega)
	var q := f.length_squared() / extreme.mass + m.dot(m / extreme.inertia)
	_check(DT * power + 0.5 * DT * DT * q <= 0.0, "passive drag under fast rotation")
	print("HULL shallow_N=%.2f deep_N=%.2f dynamic_N=%.2f" %
			[shallow._contacts.force.y, deep._contacts.force.y, moving._contacts.force.y])


func _wing_probes() -> void:
	# O centro está na água. A ponta baixa avança sobre a margem direita.
	var shore := _fixture(2.10, 36.0, 0, 31, 3)
	shore.env = Shore.new()
	shore._read_state()
	_probe(shore)
	_check(shore._contacts.force == Vector3.ZERO, "no water force on wing above bank")
	for side in [-1.0, 1.0]:
		var id: StringName = &"wing_r" if side > 0.0 else &"wing_l"
		var other: StringName = &"wing_l" if side > 0.0 else &"wing_r"
		var f := _probe(_fixture(2.10, 36.0 * side, 0, 31, 3))
		_check(f.damage[id] > 0 and f.damage[other] == 0, "submerged wing only")
		_check(f._contacts.moment.y * side < 0.0, "yaw toward submerged wing")
		_check(f._contacts.moment.z * side > 0.0, "upward reaction at wingtip")
		_check(not f.in_water and f.touchdowns == 0, "wing contact precedes cabin")
		var bent := _fixture(2.50, 36.0 * side, 0, 31, 3)
		var straight := _probe(_fixture(2.50, 36.0 * side, 0, 31, 3))
		bent.flex[id][4].y = 0.50
		_probe(bent)
		_check(straight._contacts.force.z > 0 and bent._contacts.force == Vector3.ZERO,
				"tip immersion follows flex")
		var wing := _fixture(3.0, 36.0 * side, 0, 31, 3)
		var fracture := -1.0
		for i in 360:
			wing.step(DT, UNPOWERED)
			if wing.detached[id] and fracture < 0.0:
				fracture = wing.time_s
		_check(fracture > 0.0 and fracture < wing.ditch_time, "wing fails before cabin entry")
		_check(wing.in_water and wing.crashed and not wing.detached[other], "asymmetric damage")
		print("WING %s yaw_Nm=%.1f fracture_s=%.3f cabin_s=%.3f" %
				[id, f._contacts.moment.y, fracture, wing.ditch_time])


func _dynamic() -> void:
	var env := Env.new()
	env.kind = &"water"
	var f := Flight.new(env)
	f.reset(Vector3.UP * 4.0, 64.0, 0.0, 450.0)
	var entry := Vector3.ZERO
	var velocity := Vector3.ZERO
	var time := -1.0
	var timings := PackedInt64Array()
	var perf := options.has("perf")
	for i in 17 * 120:
		var before := Time.get_ticks_usec() if perf else 0
		f.step(DT, {"throttle": 0.0})
		if f.in_water and perf:
			timings.append(Time.get_ticks_usec() - before)
		if time < 0.0 and f.in_water:
			entry = f.ditch_entry
			velocity = f.ditch_speed
			time = f.ditch_time
			_check(time == f.time_s and absf(entry.y) < 0.001, "first contact timestamp and water level")
			_check(absf(-velocity.y * 60.0 / 0.3048 - f.worst_fpm) < 0.01, "entry velocity matches sink")
	_check(f.in_water and not f.engine_running and not f.crashed, "afloat after engine cut")
	_check(f.agl_m > 0.12 and f.agl_m < 0.40 and f.basis.y.y > 0.96, "buoyancy equilibrium")
	_check(f.gs_kt < 1.0 and f.touchdowns == 1, "settled after one contact")
	_check(f.ditch_entry == entry and f.ditch_speed == velocity and f.ditch_time == time, "wake immutable")
	print("CALM y=%.3f t=%.3f fpm=%.2f gs=%.3f" % [f.agl_m, time, f.worst_fpm, f.gs_kt])
	if perf and not timings.is_empty():
		timings.sort()
		print("WATER_STEP us p50=%d p95=%d n=%d" %
				[timings[int(timings.size() * 0.5)], timings[int(timings.size() * 0.95)], timings.size()])
	f.reset(Vector3.UP * 30.0, 65.0)
	_check(not f.in_water and f.ditch_time < 0.0 and f.ditch_entry == Vector3.ZERO and f.ditch_speed == Vector3.ZERO,
			"reset clears wake")
	var hard := _fixture(3.0, 0, -19.0, 40, 8)
	for i in 480:
		hard.step(DT, UNPOWERED)
	_check(hard.crashed and hard.in_water and hard.damage.engine > 0.5, "hard nose entry")
	_check(hard.damage.tail < hard.damage.engine, "localized crushing")
	print("NOSE engine_damage=%.3f tail_damage=%.3f" % [hard.damage.engine, hard.damage.tail])


func _mission() -> void:
	var env := Region.new()
	var heights := [5.0, 6.0, 7.0, 8.0, 9.0] if options.has("matrix") else [7.0]
	var pulls := [0.40, 0.50, 0.58, 0.66, 0.75] if options.has("matrix") else [0.50, 0.58, 0.66]
	var passes := 0
	_check(not _lake(env, 0.0, 7.0), "omitted flare misses mission goal")
	for height in heights:
		for pull in pulls:
			var ok := _lake(env, pull, height)
			passes += int(ok)
			if pull in [0.50, 0.58, 0.66]:
				_check(ok, "usable control window on the lake")
	print("LAKE passed=%d trials=%d" % [passes, heights.size() * pulls.size()])


func _lake(env, pull: float, height: float) -> bool:
	var s := Sortie.new(env)
	s.begin(Sortie.LAKE)
	var p := Pad.new()
	var f := s.f
	p.reset(f)
	var wheel := -1.0
	for i in 120 * 72:
		# Comando mantido por 12 passos, mesma cadência de diversions.gd.
		if i % 12 == 0:
			p.analog = Vector2.ZERO
			p.trigger = 0
			if f.agl_m < height:
				p.trigger = -1 if p.command.throttle > 0.021 else 0
				p.analog.y = roundf(pull * 127.0) / 127.0
			if f.touchdowns:
				p.analog.y = 0.0
				p.braking = true
		s.step(DT, p.sample(DT))
		if wheel < 0.0 and f._contacts.force.length() > 1.0:
			wheel = f.time_s
		if not s.final_state.is_empty():
			break
	var ok := s.final_state == "Missão cumprida"
	_check(wheel > 0.0 and f.ditch_time > wheel and f.in_water, "gear before wake")
	_check(f.touchdowns == 1 and f.gs_kt < 1.6 and not f.detached.values().has(true), "one wet stop")
	_check(ok == (f.worst_fpm <= Sortie.LAKE_FPM), "water outcome follows sink")
	print("LAKE pull=%.2f h=%.2f wheel=%.3f cabin=%.3f fpm=%.2f m=%.2f t=%.3f %s" %
			[pull, height, wheel, f.ditch_time, f.worst_fpm, f.ditch_entry.distance_to(f.position),
			f.time_s, s.final_state])
	return ok


func _stress(count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12820612
	var worst_energy := 0.0
	var deepest := INF
	var fastest := 0.0
	var entries := 0
	for scenario in count:
		var angle := rng.randf_range(-175.0, 175.0)
		var pitch := rng.randf_range(-75.0, 65.0)
		var speed := rng.randf_range(0.0, 78.0)
		var sink := rng.randf_range(2.0, 32.0)
		var f := _fixture(6.50, angle, pitch, speed, sink, rng.randf_range(-2.0, 2.0))
		f.velocity.x = rng.randf_range(-8.0, 8.0)
		f.omega.x = rng.randf_range(-1.2, 1.2)
		f._read_state()
		var initial := _energy(f)
		var stable := true
		for i in 4 * 120:
			f.step(DT, UNPOWERED)
			var ratio := _energy(f) / initial
			var spin := f.omega.length()
			deepest = minf(deepest, f.agl_m)
			worst_energy = maxf(worst_energy, ratio)
			fastest = maxf(fastest, spin)
			if not is_finite(ratio) or not is_finite(spin) or ratio > 1.15 or f.agl_m < -0.8 or spin > 85:
				stable = false
				break
		_check(stable, "water stress %d" % scenario)
		entries += int(f.in_water)
	_check(entries >= int(count * 0.90), "most samples reached the cabin within four seconds")
	print("STRESS max_E=%.4f min_h=%.4f max_spin=%.3f cases=%d entered=%d" %
			[worst_energy, deepest, fastest, count, entries])


func _energy(f: Flight) -> float:
	return f.mass * (0.5 * f.velocity.length_squared() + 9.80665 * f.agl_m) + 0.5 * f.omega.dot(f.omega * f.inertia)
