# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Bancada das longarinas, trem, acoplamento e contato com sondas móveis.

const Flight := preload("res://sim/flight.gd")
const Structure := preload("res://sim/structure.gd")
const Env := preload("res://tests/sim_env.gd")
const Obstacles := preload("res://world/obstacles.gd")
const DT := 1.0 / 120.0
const AIR := Vector3.UP * 450.0
const TIP := Vector3(-5.1, 0.91, 0.08)

var checks := 0
var failures := 0


func _init() -> void:
	_static_and_dynamic()
	_load_limits()
	_progressive_impacts()
	_twist_response()
	_gear()
	_swept_motion()
	_tree()
	_contact_work()
	_external_events()
	if checks < 90:
		failures += 1
		printerr("FAIL incomplete structural suite")
	print("STRUCTURE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _stored(axis) -> float:
	var strain: Vector4 = axis.gradient * axis.u - axis.permanent
	return 0.5 * (axis.mass.dot(axis.v * axis.v) + axis.k.dot(strain * strain)
				+ axis.support * axis.u.y * axis.u.y)


func _static_and_dynamic() -> void:
	var arm := Structure.ROOT_X + Structure.SPACING * Structure.DISTRIBUTION.dot(Vector4(1, 2, 3, 4))
	_check(absf(arm - Flight.Aero.SEMI_ARM) < 0.0001, "consistent aerodynamic arm")
	# Para uma força na ponta sem montante, a solução discreta em cada
	# junta é conhecida pelo equilíbrio. O gradiente transposto devolve F.
	var axis := Structure.Axis.new(Structure.D2, 1250000.0, Vector4.ONE)
	var load := Vector4(0, 0, 0, 500)
	for i in 600:
		axis.advance(DT, load)
	var expected := Vector4(4, 3, 2, 1) * 500.0
	var reaction := axis.k * (axis.gradient * axis.u)
	_check((reaction - expected).length() < 1.0, "static bending moment diagram")
	_check((axis.transpose * reaction - load).length() < 1.0, "force balance")
	var last := _stored(axis)
	var monotone := true
	for i in 600:
		axis.advance(DT, Vector4.ZERO)
		var energy := _stored(axis)
		monotone = monotone and energy <= last + 0.00001
		last = energy
	_check(monotone, "passive unloaded vibration")
	_check(axis.u.length() < 0.00001, "elastic recovery")
	var f := Flight.new(Env.new())
	f.reset(AIR, 85.0)
	for i in 360:
		f.step(DT, {})
	var tip: Vector4 = f.flex.wing_l[4]
	_check(tip.y > 0.025 and tip.y < 0.065, "nominal tip displacement")
	_check(tip.w < 0.0 and absf(tip.w) < 0.005, "nominal washout")
	_check(f.flex.wing_l[0] == Vector4.ZERO and f.flex.wing_r[0] == Vector4.ZERO, "clamped roots")
	_check(f.damage.values().max() == 0.0, "no wear in level flight")
	_check(absf(tip.y - f.flex.wing_r[4].y) < 0.001, "balanced wings")
	print("ELASTIC tip_y=%.5f twist=%.6f equilibrium_error_N=%.5f" %
			[tip.y, tip.w, (axis.transpose * reaction - load).length()])


func _load_limits() -> void:
	var f := Flight.new(Env.new())
	# Rampa de 3 s e patamar de 4 s. O dano de sobrevelocidade fica
	# isolado, a carga conhecida é aplicada diretamente à semiasa.
	for test in [[1.0, 0, 0], [3.8, 0, 0], [-1.52, 0, 0], [3.0, 20, 0],
			[4.5, 0, 1], [5.7, 0, 1], [-2.28, 0, 1], [4.5, 20, 1],
			[6.2, 0, 2], [-2.5, 0, 2], [5.0, 20, 2]]:
		f.reset(AIR, 85.0, 0.0, 0.0, test[1])
		var span := f._structure.right
		for i in 840:
			f.load_g = test[0] * smoothstep(0.0, 360.0, float(i))
			span.advance(f, DT, Vector3.UP * f.mass * 9.80665 * 0.5 * f.load_g)
			if f.detached.wing_r:
				break
		var peak: float = f.flex.wing_r[4].y
		f.load_g = 0.0
		# Descarregar gradualmente, evitando impor um impulso artificial.
		for i in 600:
			var scale := 1.0 - smoothstep(0.0, 360.0, float(i))
			f.load_g = test[0] * scale
			span.advance(f, DT, Vector3.UP * f.mass * 9.80665 * 0.5 * f.load_g)
		var rest: float = f.flex.wing_r[4].y
		var state := 2 if f.detached.wing_r else (1 if f.damage.wing_r > 0.0 else 0)
		var label := "n=%.2f flaps=%d" % [test[0], test[1]]
		_check(state == test[2], "regime " + label)
		_check(peak * test[0] > 0.0, "force direction " + label)
		if state == 0:
			_check(absf(rest) < 0.0001, "reversible " + label)
		elif state == 1:
			_check(rest * test[0] > 0.001, "permanent set " + label)
		else:
			_check(rest == peak and f.crashed, "frozen fracture " + label)
		print("BENDING %s loaded=%.5f residual=%.5f damage=%.4f" %
				[label, peak, rest, f.damage.wing_r])


func _progressive_impacts() -> void:
	var f := Flight.new(Env.new())
	f.reset(AIR, 85.0)
	f.load_g = 0.0
	var span := f._structure.left
	var last := 0.0
	var initial := span.chord.k.x
	var previous_stiffness := initial
	# Apenas a longarina recebe o impulso. Isso exclui da medição o
	# amassamento do revestimento tratado em contact.gd.
	for trial in 8:
		span.impact(TIP, Vector3.BACK, 5000.0, 10000.0)
		var injected := 0.5 * span.chord.impulse.dot(span.chord.impulse / Structure.MASS)
		injected += 0.5 * span.twist.impulse.dot(span.twist.impulse / (Structure.MASS * Structure.GYRATION_SQ))
		_check(injected <= 1750.01, "impact energy bound")
		for i in 240:
			span.advance(f, DT, Vector3.ZERO)
		var residual: float = f.flex.wing_l[4].z
		_check(residual > last + 0.05, "increasing residual offset")
		_check(span.chord.k.x < previous_stiffness, "decreasing root stiffness")
		print("HIT count=%d z=%.5f stiffness_ratio=%.4f damage=%.4f" %
				[trial + 1, residual, span.chord.k.x / initial, f.damage.wing_l])
		last = residual
		previous_stiffness = span.chord.k.x
		if f.detached.wing_l:
			_check(trial >= 2, "several impacts before failure")
			break
	_check(f.detached.wing_l and not f.detached.wing_r, "local rupture from deformation alone")
	_check(f.flex.wing_r[4] == Vector4.ZERO, "opposite wing unaffected on bench")
	f.reset(AIR, 85.0)
	_check(f.flex.wing_l[4] == Vector4.ZERO and f._structure.left.wear == Vector4.ZERO, "reset memory")
	_check(f._structure.left.chord.k.x == initial, "restore stiffness")


func _twist_response() -> void:
	var f := Flight.new(Env.new())
	f.reset(AIR, 85.0)
	f.load_g = 0.0
	var span := f._structure.left
	span.impact(Vector3(-5.10, 0.91, -0.50), Vector3.UP, 5000.0, 10000.0)
	for i in 240:
		span.advance(f, DT, Vector3.ZERO)
	var tip: Vector4 = f.flex.wing_l[4]
	var le := Structure.offset(f.flex.wing_l, Vector3(-5.5, 0.92, -0.5))
	var te := Structure.offset(f.flex.wing_l, Vector3(-5.5, 0.92, 0.6))
	_check(tip.w > 0.02 and le.y > te.y, "positive +X twist lifts leading edge")
	f._aero.evaluate(f)
	var lift := f._aero.left_lift
	var roll_moment := f._aero.moment.z
	var intact := f._aero.right_lift
	# Mesmos danos e mesma geometria, exceto a torção no centro de pressão.
	span.pressure_center.w = 0.0
	f._aero.evaluate(f)
	_check(lift > f._aero.left_lift + 100.0, "twist changes lift independently of damage")
	_check(roll_moment < f._aero.moment.z - 200.0, "twist changes roll moment")
	_check(is_equal_approx(intact, f._aero.right_lift), "unchanged opposite panel")
	print("TWIST tip_rad=%.5f lift_delta_N=%.2f roll_delta_Nm=%.2f" %
			[tip.w, lift - f._aero.left_lift, roll_moment - f._aero.moment.z])


func _gear() -> void:
	var f := Flight.new(Env.new())
	# O zero geométrico é sem tração. O momento da marcha lenta sobre o
	# eixo dianteiro é verificado à parte em sim_shaft.gd.
	f.fail(&"engine")
	f.rpm = 0.0
	for i in 240:
		f.step(DT, {})
	_check(f.flex.gear_l[0].x < -0.001 and f.flex.gear_r[0].x > 0.001, "symmetric gear splay")
	_check(absf(f.flex.gear_n[0].y) < 0.001, "ground equilibrium at axle")
	f.reset(AIR, 85.0)
	for i in 120:
		f.step(DT, {})
	_check(f.flex.gear_n[0].y < -0.05, "nose extension in flight")
	_check(absf(f.flex.gear_l[0].y - f.compression.gear_l) < 0.00001, "single compression offset")
	var leg := f._structure.legs[0]
	for load in [8000.0, 21000.0]:
		for i in 8:
			leg.force = Vector3.BACK * load
			leg.advance(f, DT)
		var loaded := leg.u.z
		for i in 180:
			leg.advance(f, DT)
		_check(leg.u.z < loaded and loaded > 0.02, "spring-back after loading")
		if load < 10000.0:
			_check(leg.u.length() < 0.0001 and leg.wear == 0.0, "elastic leg")
		else:
			_check(leg.u.z > 0.10 and f.damage.gear_l > 0.2, "bent leg")
			_check(absf(f.flex.gear_l[0].z - leg.u.z) < 0.0001, "axle follows deformed leg")
		print("GEAR load_N=%.0f loaded_z=%.5f residual_z=%.5f damage=%.4f" %
				[load, loaded, leg.u.z, f.damage.gear_l])
	_check(f.damage.gear_r == 0.0 and f.damage.gear_n == 0.0, "independent legs")
	f.strike(&"gear_l", f.position, 1.0, &"test")
	var frozen: Vector4 = f.flex.gear_l[0]
	for i in 24:
		f.step(DT, {})
	_check(f.flex.gear_l[0] == frozen, "frozen detached leg")


func _swept_motion() -> void:
	# Caso sintético extremo. Os dois extremos da trajetória estão livres.
	var e := Env.new()
	e.obstacles = Obstacles.new()
	e.obstacles.add_tree(Vector3(-5.06, 0.0, 0.08), 16.0, 0.06)
	var f := Flight.new(e)
	f.reset(Vector3.UP * 7.0, 85.0)
	f.velocity = Vector3.ZERO
	f.basis = Basis.IDENTITY
	f._read_state()
	var s := f._structure
	var before: PackedVector4Array = s.previous.wing_l
	var after: PackedVector4Array = f.flex.wing_l
	for i in range(1, 5):
		before[i].z = -0.62
		after[i].z = 0.62
	s.left.chord.v = Vector4.ONE * 1.24 / DT
	s.reach = 0.62
	f._contacts.collide(f, f.position, f.basis, DT)
	_check(s.left.hit and s.left.chord.impulse.w < 0.0, "sweep from bending alone")
	_check(f.velocity == Vector3.ZERO and f.omega == Vector3.ZERO, "no rigid energy injection")
	var post := s.left.chord.v + s.left.chord.impulse / Structure.MASS
	_check(post.length() < s.left.chord.v.length(), "dissipative modal contact")


func _tree() -> void:
	var env := Env.new()
	env.obstacles = Obstacles.new()
	env.obstacles.add_tree(Vector3(-5.0, 0.0, -10.0), 16.0, 0.14)
	var f := Flight.new(env)
	f.reset(Vector3.UP * 7.0, 105.0)
	for i in 32:
		f.step(DT, {})
		if f.detached.wing_l:
			break
	var frozen: PackedVector4Array = f.flex.wing_l.duplicate()
	_check(f.detached.wing_l and not f.detached.wing_r, "severe tree impact")
	_check(frozen[4].z > 0.15 and frozen[4].z > frozen[3].z, "visible bend before fracture")
	for i in 32:
		f.step(DT, {})
	_check(frozen == f.flex.wing_l, "freeze at fracture")
	print("TREE tip_z=%.5f detached=%s" % [frozen[4].z, f.detached.wing_l])


func _contact_work() -> void:
	var f := Flight.new(Env.new())
	f.reset(AIR, 85.0)
	f.basis = Basis.IDENTITY
	f.velocity = Vector3.FORWARD * 10.0
	f.load_g = 0.0
	var before := 0.5 * f.mass * f.velocity.length_squared()
	var hit := Flight.Contacts.Contact.new(f, &"wing_l", f.position + TIP, Vector3.BACK, &"tree", Vector3.ZERO)
	f._contacts._impact(f, hit)
	var skin: float = f.damage.wing_l
	var span := f._structure.left
	var removed := before - 0.5 * (f.mass * f.velocity.length_squared() + f.omega.dot(f.omega * f.inertia))
	var modal := 0.0
	for axis in [span.axial, span.vertical, span.chord, span.twist]:
		modal += 0.5 * axis.impulse.dot(axis.impulse / axis.mass)
	_check(removed > 0.0 and modal > 0.0 and modal <= removed * 0.35 + 0.1, "contact work bound")
	for i in 240:
		span.advance(f, DT, Vector3.ZERO)
	_check(f.damage.wing_l > skin + 0.05 and not f.detached.wing_l, "delayed progressive damage")
	_check(f.flex.wing_l[4].z > 0.08, "contact leaves permanent set")
	print("CONTACT removed_J=%.2f modal_J=%.2f skin=%.4f final=%.4f" %
			[removed, modal, skin, f.damage.wing_l])


func _external_events() -> void:
	var f := Flight.new(Env.new())
	f.reset(AIR, 85.0)
	f.fail(&"pitot")
	f.step(DT, {})
	var original := f.events.duplicate(true)
	var point := f.position + f.basis * TIP
	f.impact_external(&"wing_l", point, 0.35, &"bird")
	_check(f.events == original, "external strike preserves previous events")
	_check(is_equal_approx(f.damage.wing_l, 0.35), "immediate external damage")
	f.step(DT, {})
	_check(f.events.size() == 1 and f.events[0].kind == &"bird" and f.events[0].position == point,
			"deliver damage with hit location")
	f.step(DT, {})
	_check(f.events.is_empty(), "deliver once")
	f.impact_external(&"engine", point, 1.0, &"test")
	f.step(DT, {})
	var types := []
	for event in f.events:
		types.append(event.type)
	_check(types == [&"damage", &"detach", &"damage", &"detach", &"crash"], "ordered cascade")
	_check(f.detached.engine and f.detached.prop and f.crashed, "propagation to propeller")
	f.reset(AIR, 85.0)
	f.impact_external(&"wing_l", point, 0.30, &"bird")
	f.reset(AIR, 85.0)
	f.step(DT, {})
	_check(f.events.is_empty(), "reset clears pending hits")
