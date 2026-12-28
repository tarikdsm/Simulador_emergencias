# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Energia, impulso e resposta do vão perfurado da asa esquerda.
const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const Model := preload("res://sim/perforation.gd")
const Aero := preload("res://sim/aero.gd")
const DT := 1.0 / 120.0
const CENTER := Flight.METEOR_CENTER
const EPS := 0.00001
var checks := 0
var failures := 0


func _init() -> void:
	_balance()
	_envelope()
	_aerodynamic()
	_response()
	_water()
	if OS.get_cmdline_user_args().has("perf"):
		_performance()
	print("METEOR checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or checks < 200 else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _case() -> Flight:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP * 390.0, 82.0, 0.0, 400.0)
	for i in 240:
		f.step(DT, {})
	return f


func _rock(mass: float, rho: float) -> Vector2:
	var radius := (3.0 * mass / (4.0 * PI * 3450.0)) ** (1.0 / 3.0)
	return Vector2(radius, sqrt(2.0 * mass * Aero.G / (0.68 * rho * PI * radius * radius)))


func _balance() -> void:
	var f := _case()
	var rock := _rock(5.0, f.rho)
	var arm := CENTER + Flight.Structure.offset(f.flex.wing_l, CENTER)
	var point_speed := f.basis.transposed() * f.velocity + f.omega.cross(arm)
	var fall := f.basis.transposed() * Vector3.DOWN * rock.y
	var relative := fall - point_speed
	var v := f.velocity
	var w := f.omega
	var result := f.meteor_hit(CENTER, relative, 5.0, rock.x)
	_check(not result.is_empty(), "nominal impact")
	if result.is_empty():
		return
	var impulse: Vector3 = 5.0 * (relative - result.residual_local)
	var remaining: Vector3 = result.residual_local + point_speed
	_check((f.basis.transposed() * (f.velocity - v) * f.mass).distance_to(impulse) < 0.01, "linear momentum")
	_check(((f.omega - w) * f.inertia).distance_to(arm.cross(impulse)) < 0.01, "angular momentum")
	var e_rock := 2.5 * (fall.length_squared() - remaining.length_squared())
	var e_rigid := 0.5 * f.mass * (f.velocity.length_squared() - v.length_squared())
	e_rigid += 0.5 * (f.omega.dot(f.omega * f.inertia) - w.dot(w * f.inertia))
	_check(absf(e_rock - e_rigid - result.spent_j) < 0.5, "energy conservation")
	_check(result.radius == 0.25 and f.perforation.w == 0.25, "half metre opening")
	_check(f.meteor_hit(CENTER, relative, 5.0, rock.x).is_empty(), "single event")
	_check(f.omega.z > w.z and f.velocity.y < v.y, "left wing down")
	var span := f._structure.left
	print("ROCK r=%.5f v=%.4f E=%.1f spent=%.1f J=%.3f radius=%.4f omega=%s" %
			[rock.x, rock.y, result.energy_j, result.spent_j, result.impulse_ns, result.radius, f.omega])
	print("RIGIDITY vertical=%s twist=%s" %
			[span.vertical.k / f._structure.right.vertical.k, span.twist.k / f._structure.right.twist.k])
	f.step(DT, {})
	print("AIR flow=%.3f lift=%.3f drag=%.3f damage=%.4f" % [f.hole_flow_m3s, f.hole_lift_n, f.hole_drag_n, f.damage.wing_l])
	_check(f.events.size() > 0 and f.events[0].kind == &"meteor", "impact event")
	_check(span.twist.k.z < 0.7 * f._structure.right.twist.k.z, "torsional stiffness loss")
	_check(span.vertical.k.z > 0.8 * f._structure.right.vertical.k.z, "intact spar contribution")
	_check(span.vertical.k.x == f._structure.right.vertical.k.x, "root spared")
	_check(span.vertical.limit.z < f._structure.right.vertical.limit.z, "reduced yield limit")
	f.step(DT, {})
	for evt in f.events:
		_check(evt.kind != &"meteor", "no duplicate event")
	f.reset(Vector3.ZERO)
	_check(f.perforation_s < 0.0 and f.perforation == Vector4.ZERO, "reset aperture")
	_check(f._structure.left.twist.k == f._structure.right.twist.k, "reset stiffness")
	_check(f.hole_water_l == 0.0 and f.hole_lift_n == 0.0 and f.hole_flow_m3s == 0.0, "reset flow")


func _envelope() -> void:
	var f := Flight.new(Env.new())
	var minimum := INF
	for nx in range(-3, 4):
		for nz in range(-2, 3):
			f.reset(Vector3.UP * 390.0, 82.0)
			var p := CENTER + Vector3(0.1 * nx, 0.0, 0.04 * nz)
			var result := f.meteor_hit(p, Vector3(0.0, -95.0, 43.0), 5.0, 0.0702)
			_check(not result.is_empty(), "valid centre")
			if result.is_empty():
				continue
			var bore: float = result.radius
			_check(bore >= 0.18 and bore <= 0.25, "spar clipping range")
			for i in 96:
				var phi := TAU * float(i) / 96.0
				var rim := p + Vector3(cos(phi), 0, sin(phi)) * bore
				var t := (absf(rim.x) - 2.37) / 2.94
				var leading := -0.633 + 0.158 * t
				var chord := 1.604 - 0.378 * t
				var front := rim.z - (leading + 0.25 * chord)
				var back := leading + 0.70 * chord - rim.z
				minimum = minf(minimum, minf(front, back))
			_check(minimum >= 0.02 - EPS, "rim remains clear")
	print("BAY positions=35 min_clearance_m=%.6f" % minimum)
	f.reset(Vector3.UP * 390.0, 82.0)
	for p in [CENTER + Vector3.RIGHT * 0.301, CENTER + Vector3.BACK * 0.081,
			CENTER + Vector3.UP * 0.111, Vector3(NAN, 0, 0)]:
		_check(f.meteor_hit(p, Vector3.DOWN * 95.0, 5.0, 0.0702).is_empty(), "invalid centre")
	for speed in [Vector3.ZERO, Vector3(0, INF, 0)]:
		_check(f.meteor_hit(CENTER, speed, 5.0, 0.0702).is_empty(), "invalid closing velocity")
	_check(f.meteor_hit(CENTER, Vector3.DOWN, -5.0, 0.0702).is_empty(), "negative mass")
	_check(f.meteor_hit(CENTER, Vector3.DOWN, 5.0, 0.0).is_empty(), "missing size")
	_check(f.perforation_s < 0.0 and f.damage.wing_l == 0.0, "invalid input has no side effects")
	var old := 0.0
	for mass in [0.02, 0.1, 0.5, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0]:
		f.reset(Vector3.UP * 390.0, 82.0)
		var rock := _rock(mass, f.rho)
		var result := f.meteor_hit(CENTER, Vector3(0.0, -rock.y, 43.0), mass, rock.x)
		_check(result.radius >= old and result.radius <= 0.25, "monotonic bore")
		_check(result.spent_j <= result.energy_j and result.spent_j >= 0.0, "impact energy bound")
		if mass <= 0.1:
			_check(result.radius == 0.0 and result.residual_local.y > 0.0, "nonpenetrating impact")
		print("CURVE kg=%.2f terminal=%.3f diameter_m=%.4f" % [mass, rock.y, 2.0 * result.radius])
		old = result.radius


func _aerodynamic() -> void:
	var f := _case()
	var old_v := f.velocity
	var old_w := f.omega
	f._aero.evaluate(f)
	var old_force := f._aero.force
	var old_moment := f._aero.moment
	var old_right := f._aero.right_reaction
	var old_left := f._aero.left_reaction
	f.meteor_hit(CENTER, Vector3(0, -92.0, 42.0), 5.0, 0.0702)
	# Manter o mesmo escoamento para separar o efeito da chapa do impulso.
	f.velocity = old_v
	f.omega = old_w
	f._aero.evaluate(f)
	var span := f._structure.left
	_check(f._aero.right_reaction == old_right, "opposite panel unchanged")
	_check((f._aero.left_reaction - old_left).distance_to(span.hole_force) < 0.002, "single local force")
	_check((f._aero.force - old_force).distance_to(span.hole_force) < 0.002, "no double-counted loss")
	_check((f._aero.moment - old_moment).distance_to(span.hole_arm.cross(span.hole_force)) < 0.003,
			"off-centre moment")
	_check(f.hole_flow_m3s > 1.0 and f.hole_lift_n > 75.0 and f.hole_drag_n > 25.0, "flow signs")
	var flow := f.hole_flow_m3s
	var loss := f.hole_lift_n
	var drag := f.hole_drag_n
	f.air_local *= 0.5
	f.omega *= 0.5
	f._aero.evaluate(f)
	_check(absf(f.hole_flow_m3s / flow - 0.50) < 0.001, "flow scales linearly with speed")
	_check(absf(f.hole_lift_n / loss - 0.25) < 0.001, "lift scales quadratically with speed")
	_check(absf(f.hole_drag_n / drag - 0.25) < 0.001, "drag scales quadratically with speed")
	f.air_local = Vector3(0.0, 6.0, -40.0)
	f.omega = Vector3.ZERO
	f._aero.evaluate(f)
	_check(f.hole_lift_n < 0.0 and f.hole_drag_n > 0.0, "pressure reversal")
	f.detached.wing_l = true
	f._aero.evaluate(f)
	_check(f.hole_flow_m3s == 0.0 and f.hole_lift_n == 0.0 and f.hole_drag_n == 0.0, "detached wing air")


func _response() -> void:
	for control in [0.0, 0.038, 0.042, 0.046, -1.0]:
		var assisted: bool = control >= 0.0
		var f := _case()
		var rock := _rock(5.0, f.rho)
		var arm := CENTER + Flight.Structure.offset(f.flex.wing_l, CENTER)
		var relative := f.basis.transposed() * (Vector3.DOWN * rock.y - f.velocity) - f.omega.cross(arm)
		f.meteor_hit(CENTER, relative, 5.0, rock.x)
		var worst := 0.0
		var tip := 0.0
		for i in 1200:
			f.step(DT, {"assisted": assisted, "roll": maxf(control, 0.0) if i > 90 else 0.0})
			worst = maxf(worst, absf(f.bank_deg))
			tip = minf(tip, f.flex.wing_l[4].y)
		print("RESPONSE assisted=%s stick=%.3f bank_peak=%.3f bank=%.3f aileron=%.4f lift=%.1f drag=%.1f heading=%.2f wear=%s dmg=%.4f tip=%.4f" %
				[assisted, maxf(0.0, control), worst, f.bank_deg, f.aileron, f.hole_lift_n, f.hole_drag_n,
					f.heading_deg, f._structure.left.wear, f.damage.wing_l, tip])
		_check(not f.crashed and not f.detached.wing_l and f.damage.wing_l < 0.35, "survivable hit")
		_check(tip < -0.005 and f._structure.left.wear.length() > 0.0, "modal response")
		if not assisted:
			_check(f.bank_deg < -28.0 and f.bank_deg > -55.0, "unassisted bank")
		elif control == 0.0:
			_check(f.bank_deg >= -10.0 and f.bank_deg <= -6.0 and worst <= 10.0, "assisted residual bank")
		else:
			_check(absf(f.bank_deg) < 2.0 and worst < 3.0, "recoverable by slight stick")
	for side in [-1.0, 1.0]:
		var f := _case()
		f.meteor_hit(CENTER, Vector3(0, -92.0, 42.0), 5.0, 0.0702)
		var largest := 0.0
		for tick in 840:
			f.step(DT, {"roll": side})
			largest = maxf(largest, absf(f.bank_deg))
		_check(largest < 45.0 and f.bank_deg * side > 30.0, "assisted bank under full input")


func _dipped(bank: float, h: float, speed: float) -> Flight:
	var env := Env.new()
	env.kind = &"water"
	var f := Flight.new(env)
	f.reset(Vector3.UP * h, 56.0, 0.0, 0, 0, 0.0)
	f.meteor_hit(CENTER, Vector3(0, -92.0, 42.0), 5.0, 0.0702)
	f.basis = Basis(Vector3.BACK, deg_to_rad(bank))
	f.velocity = Vector3.FORWARD * speed
	f.omega = Vector3.ZERO
	f._read_state()
	return f


func _water() -> void:
	var f := _dipped(26.0, 0.4, 0.0)
	var dry_mass := f.mass
	var inertia := f.inertia.z
	var hydro := f._contacts._hydro
	var loaded := 0
	while f.hole_water_l < Model.BAY_L and loaded < 240:
		var old := f.hole_water_l
		hydro.exchange(f, DT)
		_check(f.hole_water_l > old and f.hole_water_l <= Model.BAY_L, "progressive ingress")
		loaded += 1
	_check(loaded > 5 and loaded < 120, "finite filling time")
	f._mass_properties()
	_check(absf(f.mass - dry_mass - Model.BAY_L) < EPS and f.inertia.z > inertia + 740.0, "water ballast")
	f._aero.evaluate(f)
	_check(f.hole_flow_m3s == 0.0, "submersion stops air jet")
	f.basis = Basis.IDENTITY
	f._read_state()
	var drained := 0
	while f.hole_water_l > 0.0 and drained < 240:
		var old := f.hole_water_l
		hydro.exchange(f, DT)
		_check(f.hole_water_l < old and f.hole_water_l >= 0.0, "progressive drainage")
		drained += 1
	f._mass_properties()
	_check(f.mass == dry_mass and f.inertia.z == inertia, "drainage removes ballast")
	_check(drained > 5 and drained < 180, "finite drainage time")
	print("WATER filling_steps=%d drainage_steps=%d" % [loaded, drained])
	f = _dipped(-26.0, 0.4, 0.0)
	for i in 120:
		f._contacts._hydro.exchange(f, DT)
	_check(f.hole_water_l == 0.0, "opposite wing submersion")
	f = _dipped(26.0, 0.4, 0.0)
	f._contacts._hydro.exchange(f, DT)
	f.detached.wing_l = true
	f._contacts._hydro.exchange(f, DT)
	_check(f.hole_water_l == 0.0, "released ballast")
	for speed in [0.0, 7.0, 15.0, 27.0]:
		f = _dipped(23.0, 0.40, speed)
		var maximum := 0.0
		var rotation := 0.0
		for i in 480:
			f.step(DT, {"throttle": 0.0, "assisted": false})
			maximum = maxf(maximum, f.hole_water_l)
			rotation = maxf(rotation, f.omega.length())
		_check(maximum > 0.0 and maximum <= Model.BAY_L and f.position.is_finite(), "immersed stability")
		_check(rotation < 25.0 and f.position.y > -0.8, "immersed spin/depth")
		print("WET speed=%.1f peak_l=%.3f omega=%.3f level=%.3f" % [speed, maximum, rotation, f.position.y])


func _performance() -> void:
	var intact := PackedFloat64Array()
	var damaged := PackedFloat64Array()
	var f := Flight.new(Env.new())
	for trial in range(-1, 10):
		for j in 2:
			var cut := (trial + j) % 2 == 0
			f.reset(Vector3.UP * 390.0, 82.0, 0.0, 400.0)
			if cut:
				f.meteor_hit(CENTER, Vector3(0, -92.0, 42.0), 5.0, 0.0702)
			var command := {"roll": 0.038 if cut else 0.0}
			var times := damaged if cut else intact
			for i in 720:
				var t0 := Time.get_ticks_usec()
				f.step(DT, command)
				var elapsed := Time.get_ticks_usec() - t0
				if trial >= 0:
					times.append(elapsed)
			_check(absf(f.bank_deg) < 3.0 and not f.crashed, "performance trajectory")
	intact.sort()
	damaged.sort()
	print("METEOR_PERF steps=%d intact_p50=%.0f intact_p95=%.0f damaged_p50=%.0f damaged_p95=%.0f" %
			[damaged.size(), intact[3600], intact[6840], damaged[3600], damaged[6840]])
