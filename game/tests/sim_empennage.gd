# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Balanço de potência das superfícies e sinais da esteira em fluxo reverso.
## A balança usa o vento no corpo. O avião usa a velocidade relativa ao ar.
const Flight := preload("res://sim/flight.gd")
const Aero := preload("res://sim/aero.gd")
const Env := preload("res://tests/sim_env.gd")
const Tunnel := preload("res://sim/tunnel.gd")
const Field := preload("res://sim/flow_field.gd")

var env := Env.new()
var f := Flight.new(env)
var ledger := Aero.Balance.new()
var checks := 0
var failures := 0
var peak_ratio := 0.0
var peak_balance := 0.0
var states := 0
var field_count := 0
var peak_force := 0.0
var peak_moment := 0.0
var peak_station := 0.0
var peak_projection := 0.0


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	if failures < 8: printerr("FAIL ", label, " v=", f.air_local, " ω=", f.omega)
	failures += 1


func _initialize() -> void:
	f.reset(Vector3.UP * 1400.0, 90.0)
	f.rho = 1.225
	f.elevator = 1.0
	f.rudder = 1.0
	_direction()
	_passivity()
	_limits()
	if "completo" in OS.get_cmdline_user_args():
		_angular()
		_matrix()
	else:
		_field()
	print("EMPENNAGE checks=%d states=%d active_ratio=%.9f balance=%.9f failures=%d" %
			[checks, states, peak_ratio, peak_balance, failures])
	quit(int(failures != 0))


func _point(id: StringName) -> Vector3:
	for item in ledger.points:
		if item.id == id: return item.force
	return Vector3.ZERO


func _direction() -> void:
	var expected := 0.5 * f.rho * Aero.S * 45.0 * 45.0 * Aero.RUDDER_CY
	for sign_ in [-1.0, 1.0]:
		f.air_local = Vector3(0.0, 0.0, sign_ * 45.0)
		f._aero.evaluate(f, ledger, false)
		check(absf(_point(&"fin").x - sign_ * expected) < 0.01, "autoridade do leme")
		check(_point(&"elevator").y * sign_ > 900.0, "sentido do profundor")
	f.air_local = Vector3(0.0, 3.0, 45.0)
	f._aero.evaluate(f, ledger, false)
	var h := _point(&"elevator")
	check(h.y > 500.0 and h.z < -70.0 and h.dot(f.air_local) < -1600.0, "normal defletida")
	f.air_local = Vector3.DOWN * 45.0
	f._aero.evaluate(f, ledger, false)
	check(_point(&"fin").length() < 0.01, "fluxo paralelo à deriva")
	check(_point(&"elevator").z < -900.0, "fluxo vertical")
	f.air_local = Vector3.ZERO
	f.rpm = 2400.0
	f.power = 0.8
	f._aero.evaluate(f, ledger)
	check(_point(&"fin").x < -100.0 and _point(&"elevator").y < -100.0, "sopro de hélice")


func _work() -> float:
	# Sem rotor. Não confundir potência em relação ao chão com dissipação
	# no ar. As velocidades de aplicação incluem rotação e braço.
	f._aero.evaluate(f, ledger, false)
	var v := f.air_local
	var w := f.omega
	var total := ledger.couple.dot(w)
	for item in ledger.points:
		var force: Vector3 = item.force
		var local := v + w.cross(item.arm)
		var work := force.dot(local)
		total += work
		var ratio := work / maxf(1.0, force.length() * local.length())
		peak_ratio = maxf(peak_ratio, ratio)
		check(ratio < 0.000001, item.id)
	var power := f._aero.force.dot(v) + f._aero.moment.dot(w)
	var gap := absf(power - total) / maxf(1.0, absf(power))
	peak_balance = maxf(peak_balance, gap)
	check(gap < 0.000005, "parcelas e binário")
	check(power <= 0.001, "potência total passiva")
	states += 1
	return power


func _passivity() -> void:
	for angle in range(-180, 181, 3):
		var v := Vector3.FORWARD.rotated(Vector3.RIGHT, -deg_to_rad(angle)) * 45.0
		for control in [-1.0, 0.0, 1.0]:
			f.elevator = control
			f.rudder = -control
			for rate in [-1.0, 0.0, 1.0]:
				f.air_local = v + Vector3.RIGHT * (rate * 4.0)
				f.omega = Vector3(0.6, 0.3, -0.5) * rate
				_work()
	var gains := 0
	for i in 720:
		var s := i / 120.0
		env.air = Vector3(10.0 * sin(3.7 * s), 8.0 * cos(1.5 * s), 22.0 * sin(0.85 * s))
		f.basis = Basis.from_euler(Vector3(0.8 * sin(s), s, 1.5 * cos(s)))
		f.velocity = env.air * 0.7 + Vector3.FORWARD * (4.0 * cos(2.0 * s))
		f.omega = Vector3(3.0 * sin(s), cos(4.0 * s), 2.0 * sin(5.0 * s)) * smoothstep(1.0, 5.0, s)
		f.elevator = sin(3.0 * s)
		f.rudder = cos(4.0 * s)
		f._read_state()
		var power := _work()
		var force := f.basis * f._aero.force
		var ground := force.dot(f.velocity) + f._aero.moment.dot(f.omega)
		if ground > 0.0: gains += 1
		check(absf(ground - power - force.dot(f.wind)) < 0.1, "trabalho da rajada")
	check(gains > 0, "a rajada pode transmitir energia ao avião")


func _limits() -> void:
	f.elevator = 1.0
	f.rudder = 1.0
	for power in [false, true]:
		for rate in [Vector3.ZERO, Vector3(0.04, 0.01, -0.01), Vector3(-4.0, -2.0, 0.2)]:
			f.omega = rate
			for v in [Vector3(12.0, 0.15, -1.0), Vector3(12.0, 0.0, 0.0),
					Vector3(12.0, 0.0, -0.4), Vector3(12.0, -0.24, -0.32)]:
				f.air_local = v - Vector3.BACK * 0.0001
				f._aero.evaluate(f, ledger, power)
				var force := f._aero.force
				var moment := f._aero.moment
				f.air_local = v + Vector3.BACK * 0.0001
				f._aero.evaluate(f, ledger, power)
				check(force.distance_to(f._aero.force) < 0.12, "passagem da força")
				check(moment.distance_to(f._aero.moment) < 0.4, "passagem do momento")


func _field() -> void:
	var t := Tunnel.new()
	t.preset(1)
	t.set_drive(Tunnel.BARE)
	t.set_hole(0.5)
	t.speed = 45.0
	var field := Field.new()
	for condition in [Vector3(90.0, 0.0, 0.0), Vector3(0.0, 180.0, 1.0), Vector3(4.0, 22.0, 1.0)]:
		t.incidence = deg_to_rad(condition.x)
		t.azimuth = deg_to_rad(condition.y)
		t.elevator = condition.z
		t.rudder = condition.z
		_field_sample(t, field)


func _field_sample(t: Tunnel, field: Field) -> void:
	t.equilibrate()
	field.configure(t)
	field_count += 1
	var stations := t.wing_stations()
	for side in 2:
		var sum := Vector3.ZERO
		for i in 5: sum += stations[side * 5 + i]
		var wing := t.f._aero.left_reaction if side == 0 else t.f._aero.right_reaction
		var residual := sum.distance_to(wing)
		peak_station = maxf(peak_station, residual)
		check(residual < 0.01, "carga nas cinco estações")
	# Um filamento ligado e dois ramos por ferradura. Se a projeção
	# for nula, a ferradura da superfície deve estar ausente.
	var axes := [Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.DOWN]
	var loads := [t.f._aero.left_reaction, t.f._aero.right_reaction, Vector3.ZERO, Vector3.ZERO]
	var force := Vector3.ZERO
	var moment := t.ledger.couple
	for item in t.points:
		force += item.force
		moment += (item.arm - t.cg).cross(item.force)
		if item.id == &"elevator": loads[2] = item.force
		if item.id == &"fin": loads[3] = item.force
	peak_force = maxf(peak_force, force.distance_to(t.force))
	peak_moment = maxf(peak_moment, moment.distance_to(t.moment))
	var index := 0
	for k in 4:
		var projection: float = loads[k].dot(t.wind_dir.cross(axes[k]))
		if absf(projection) < 0.01: continue
		if index >= field._strength.size():
			check(false, "ferradura ausente")
			break
		var span := field._a[index].distance_to(field._b[index])
		var measured := field._strength[index] * (4.0 * PI) * t.rho * t.wind.length() * span
		var residual := absf(measured - projection)
		peak_projection = maxf(peak_projection, residual)
		check(residual < 0.01, "circulação projetada")
		index += 3
	check(index == field._strength.size(), "contagem de ferraduras")


func _angular() -> void:
	f.reset(Vector3.UP * 1400.0, 90.0)
	f.rho = 1.225
	f.flaps = 0.0
	var start := states
	for angle in range(-180, 181):
		var v := Vector3(0.0, -45.0 * sin(deg_to_rad(angle)), -45.0 * cos(deg_to_rad(angle)))
		for lateral in [-4.0, 0.0, 4.0]:
			f.air_local = v + Vector3.RIGHT * lateral
			for control in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				f.elevator = control
				f.rudder = control
				for rate in [0.0, 1.0, -1.0]:
					f.omega = Vector3(0.6, 0.3, -0.5) * rate
					_work()
					for item in ledger.points:
						if item.id == &"elevator" or item.id == &"fin":
							var u := f.air_local + f.omega.cross(item.arm)
							check(item.force.dot(u) < 0.1, "potência acima de 0,1 W")
	print("ANGLES states=%d" % (states - start))


func _matrix() -> void:
	var t := Tunnel.new()
	var field := Field.new()
	for i in Tunnel.PRESETS.size():
		t.preset(i)
		_field_sample(t, field)
	t.preset(1)
	t.speed = 45.0
	t.altitude = 0.0
	for diameter in [0.0, 0.5]:
		t.set_hole(diameter)
		for drive in 4:
			t.set_drive(drive)
			for control in [0.0, 1.0]:
				t.elevator = control
				t.rudder = control
				for alpha in [-90, -50, -21, -17, 0, 4, 13, 17, 21, 33, 50, 90]:
					t.incidence = deg_to_rad(alpha)
					for azimuth in [0, 22, 90, 135, 180]:
						t.azimuth = deg_to_rad(azimuth)
						_field_sample(t, field)
	check(peak_force < 0.01 and peak_moment < 0.02, "fechamento da balança")
	print("FIELDS cases=%d force_N=%.7f moment_Nm=%.7f wing_N=%.7f projection_N=%.7f" %
			[field_count, peak_force, peak_moment, peak_station, peak_projection])
