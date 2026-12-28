# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Integridade do operador, reciprocidade, energia e acoplamentos da célula.

const Flight := preload("res://sim/flight.gd")
const Model := preload("res://sim/airframe.gd")
const Env := preload("res://tests/sim_env.gd")
const Grid := preload("res://world/obstacles.gd")
const DT := 1.0 / 120.0

var checks := 0
var failures := 0
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 127074
	_factorization()
	_mapping()
	_recovery()
	_response()
	_physical_impact()
	_energy()
	print("AIRFRAME checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or checks < 50 else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func _sample() -> Vector4:
	return Vector4(rng.randf_range(-1, 1), rng.randf_range(-1, 1),
			rng.randf_range(-1, 1), rng.randf_range(-1, 1))


func _factorization() -> void:
	var m := Flight.new(Env.new())._frame
	var worst := 0.0
	for mask in [0, 1, 2, 3, 0]:
		m.engine_free = (mask & 1) != 0
		m.tail_free = (mask & 2) != 0
		for h in [DT, DT * 0.5, DT * 2.0]:
			for i in Model.COUNT:
				m.velocity[i] = _sample()
			var old := m.velocity.duplicate()
			m._solve(h)
			var op := m._op
			var residual := PackedVector4Array()
			residual.resize(Model.COUNT)
			var kh: float = h * (h + 0.0016)
			for i in Model.COUNT:
				residual[i] = op.mass[i] * (m.velocity[i] * (1.0 + 7.0 * h) - old[i])
				residual[i] += op.root[i] * m.velocity[i] * kh
			for i in Model.RAILS:
				if i >= 2:
					var pair := op.rail[i] * (m.velocity[i] - m.velocity[i - 2]) * kh
					residual[i] += pair
					residual[i - 2] -= pair
				if i % 2:
					var pair := op.ring[i] * (m.velocity[i] - m.velocity[i - 1]) * kh
					residual[i] += pair
					residual[i - 1] -= pair
			for item in residual:
				worst = maxf(worst, item.length())
			_check(worst < 0.0001, "mass/stiffness balance mask=%d" % mask)
	print("OPERATOR residual=%.8f" % worst)


func _mapping() -> void:
	var f := Flight.new(Env.new())
	var m := f._frame
	for i in Model.COUNT:
		m.u[i] = _sample() * 0.17
		if i >= Model.RAILS:
			m.u[i].w = 0.0
	m._publish(f.frame_flex)
	_check(f.frame_flex.engine.size() == 4 and f.frame_flex.fuselage.size() == 8
			and f.frame_flex.tail.size() == 9, "section counts")
	for q in [Vector3(-0.52, 0.65, -1.112), Vector3(0.41, -0.22, -1.112)]:
		_check(f.frame_offset(&"engine", q).distance_to(f.frame_offset(&"fuselage", q)) < 1e-6, "firewall")
	for q in [Vector3(-0.295, 0.344, 2.94), Vector3(0.295, -0.22, 2.94)]:
		_check(f.frame_offset(&"tail", q).distance_to(f.frame_offset(&"fuselage", q)) < 1e-6, "tail seam")
	var worst := 0.0
	for part in Model.PARTS:
		for trial in 48:
			var p := Vector3(rng.randf_range(-1.72, 1.72), rng.randf_range(-0.5, 1.44), 0.0)
			p.z = rng.randf_range(Model.Z[Model.ROOT[part]] - 0.2, Model.Z[Model.LAST[part]] + 0.2)
			var a := _sample()
			var n := Vector3(a.x, a.y, a.z).normalized()
			m._weights(part, p, n)
			var work := 0.0
			for i in Model.COUNT:
				work += m.u[i].dot(m._op.g[i])
			var actual := f.frame_offset(part, p)
			worst = maxf(worst, absf(work - n.dot(actual)))
			_check(actual.length() <= m.reach + 1e-6, "broadphase encloses sampled skin")
	_check(worst < 1e-6, "contact and skin virtual work")
	print("MAPPING max_error=%.9f" % worst)


func _settle(f: Flight) -> void:
	for i in 420:
		if not f._frame.moving:
			break
		f._frame.advance(f, DT)
	_check(not f._frame.moving, "damped vibration converges")


func _recovery() -> void:
	var f := Flight.new(Env.new())
	var m := f._frame
	var p := Vector3(0.53, -0.46, -0.10)
	var n := Vector3(-0.52, 0.82, 0.23).normalized()
	m.impact(&"fuselage", p, n, 180.0, 2600.0)
	m.advance(f, DT)
	var small := f.frame_offset(&"fuselage", p).dot(n)
	_check(small > 0.0005 and small < 0.04, "small transient")
	_settle(f)
	_check(f.frame_offset(&"fuselage", p) == Vector3.ZERO and not m.active, "elastic return")
	var old := 0.0
	for i in 3:
		m.impact(&"fuselage", p, n, 68000.0, 4600.0)
		m.advance(f, DT)
		_settle(f)
		var near := f.frame_offset(&"fuselage", p).dot(n)
		var far := f.frame_offset(&"fuselage", Vector3(-p.x, p.y, p.z)).dot(n)
		print("CABIN hits=%d near=%.5f far=%.5f plastic_J=%.2f" % [i + 1, near, far, m.plastic_work])
		_check(near > old + 0.01 and near > 2.0 * far, "progressive unilateral deformation")
		_check(m.active and f.frame_offset(&"fuselage", p, true) == f.frame_offset(&"fuselage", p), "sleeping shape")
		old = near
	f.reset(Vector3.ZERO)
	_check(not m.moving and not m.active and m.plastic_work == 0.0 and m.reach == 0.0, "reset clears frame")
	_check(f.frame_offset(&"fuselage", p) == Vector3.ZERO and f.frame_offset(&"fuselage", p, true) == Vector3.ZERO,
			"reset clears current and previous")


func _response() -> void:
	var results := PackedVector3Array()
	for sign_x in [-1.0, 1.0]:
		var f := Flight.new(Env.new())
		f.reset(Vector3.UP * 400.0, 90.0)
		var m := f._frame
		var before := f._aero.moment
		var p := Vector3(1.72 * sign_x, 0.23, 5.23)
		var q := Vector3(-p.x, p.y, p.z)
		var n := Vector3(-sign_x * 0.42, 0.91, 0.0).normalized()
		m.impact(&"tail", p, n, 13500.0, 1150.0)
		_settle(f)
		var near := f.frame_offset(&"tail", p)
		var far := f.frame_offset(&"tail", q)
		_check(near.y > 0.035 and near.y > far.y + 0.025, "horizontal tip")
		_check(m.elevator_scale < 0.995 and m.elevator_axis.x * sign_x < 0.0, "horizontal axis")
		f._aero.evaluate(f)
		var change := f._aero.moment - before
		results.append(change)
		print("TIP sign=%.0f near=%s far=%s change_Nm=%s" % [sign_x, near, far, change])
		var steady := f._aero.moment
		f.elevator += 0.35
		f._aero.evaluate(f)
		var e_load := f._aero.moment - steady
		_check(e_load.x > 500.0 and absf(e_load.z) > 0.5, "pitch to roll coupling")
		f.reset(Vector3.UP * 400.0, 90.0)
		p = Vector3(0.0, 1.44, 5.35)
		m.impact(&"tail", p, Vector3(sign_x, -0.50, 0.0).normalized(), 13100.0, 1050.0)
		_settle(f)
		_check(m.fin_axis.y * sign_x < 0.0 and m.fin_scale < 0.997, "fin bend")
		f._aero.evaluate(f)
		steady = f._aero.moment
		f.rudder = 0.45
		f._aero.evaluate(f)
		_check(f._aero.moment.y < steady.y - 500.0 and absf(f._aero.moment.x - steady.x) > 5.0,
				"yaw to pitch coupling")
		f.reset(Vector3.UP * 400.0, 90.0)
		p = Vector3(0.40 * sign_x, -0.15, -2.228)
		m.impact(&"engine", p, Vector3(-sign_x, 0.3, 0.8).normalized(), 75000.0, 4000.0)
		_settle(f)
		_check(f.frame_offset(&"prop", Vector3.ZERO) == f.frame_offset(&"engine", Model.HUB), "hub")
		_check(m.thrust_axis.x * sign_x < -0.01, "bent engine mount")
		f._aero.evaluate(f)
		_check(absf(f._aero.moment.y - before.y) > 2.0, "thrust line affects yaw")
	_check(results[0].distance_to(results[1] * Vector3(1.0, -1.0, -1.0)) < 0.01, "mirrored moments")


class ProbeEnv extends Env:
	var points := PackedVector3Array()

	func may_hit(_a: Vector3, _b: Vector3, _r: float) -> bool:
		return true

	func sweep(a: Vector3, _b: Vector3, _r: float) -> Dictionary:
		points.append(a)
		return {}


func _physical_impact() -> void:
	var env := Env.new()
	env.obstacles = Grid.new()
	env.obstacles.add_tree(Vector3(0.33, 0.0, -2.45), 16.0, 0.14)
	var f := Flight.new(env)
	f.reset(Vector3.UP * 7.0, 80.0)
	f.step(DT, {})
	_check(f.detached.engine and f.detached.prop and f.crashed, "engine release")
	var frozen := f.frame_flex.engine.duplicate()
	_check(frozen[1].z > 0.02 and frozen[1].z > frozen[0].z + 0.01, "localized tree impact")
	print("NOSE left=%s right=%s" % [frozen[0], frozen[1]])
	var cabin_start := f.frame_flex.fuselage.duplicate()
	for tick in 48:
		f.step(DT, {})
	_check(f.frame_flex.engine == frozen and f.frame_flex.fuselage != cabin_start, "independent released part")
	var probe := ProbeEnv.new()
	f = Flight.new(probe)
	f.reset(Vector3.UP * 70.0, 75.0)
	var p := Vector3(-1.26, 0.23, 5.18)
	f._frame.impact(&"tail", p, Vector3.UP, 10800.0, 720.0)
	_settle(f)
	var offset := f.frame_offset(&"tail", p)
	f._contacts.collide(f, f.position, f.basis, DT)
	_check(probe.points.size() == Flight.Contacts.SHELL.size(), "all sweeps")
	_check(offset.length() > 0.02 and probe.points[14].distance_to(f.position + f.basis * (p + offset)) < 1e-5,
			"tail probe follows skin")
	f.strike(&"tail", f.position + f.basis * p, 1.0, &"tree")
	var tip := f.frame_flex.tail.duplicate()
	f._frame.impact(&"fuselage", Vector3(0.2, 0.03, 2.94), Vector3.LEFT, 84000.0, 3100.0)
	_settle(f)
	_check(f.frame_flex.tail == tip, "external release freezes tail")


func _energy() -> void:
	var f := Flight.new(Env.new())
	var m := f._frame
	var worst := 0.0
	var max_deformation := 0.0
	for trial in 72:
		f.reset(Vector3.ZERO)
		var id: StringName = Model.PARTS[trial % 3]
		var pos := _sample()
		var p := Vector3(1.68 * pos.x, 0.38 + 0.94 * pos.y, 0.0)
		p.z = rng.randf_range(Model.Z[Model.ROOT[id]], Model.Z[Model.LAST[id]])
		if id != &"tail":
			p.x *= 0.33
		var n := -Vector3(pos.x, pos.y, pos.z).normalized()
		var work := rng.randf_range(20.0, 215000.0)
		var injected := m.impact(id, p, n, work, 10000.0)
		_check(injected > 0.0 and injected <= work * 0.30001, "modal input cap")
		for step in 60:
			if not m.moving:
				break
			m.advance(f, DT)
			var actual := _elastic_kinetic(m) + m.plastic_work
			worst = maxf(worst, actual / injected)
			max_deformation = maxf(max_deformation, f.frame_offset(id, p).length())
		_check(worst <= 1.0002 and is_finite(worst), "internal energy budget")
	print("FRAME ENERGY ratio=%.6f max_displacement=%.4f" % [worst, max_deformation])


func _elastic_kinetic(m: Model) -> float:
	var op := m._op
	var total := 0.0
	for i in Model.COUNT:
		var v := m.velocity[i]
		total += v.dot(v * op.mass[i])
		var root := m.u[i] - m.plastic_root[i]
		total += root.dot(root * op.root[i])
		if i >= 2:
			var rail := m.u[i] - m.u[i - 2] - m.plastic_rail[i]
			total += rail.dot(rail * op.rail[i])
		if i % 2:
			var ring := m.u[i] - m.u[i - 1] - m.plastic_ring[i]
			total += ring.dot(ring * op.ring[i])
	return total * 0.5
