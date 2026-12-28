extends SceneTree
## Regressões de estabilidade de contato em condições severas.

const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const Obstacles := preload("res://world/obstacles.gd")
const DT := 1.0 / 120.0
const N := 64


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 348012
	var failures := 0
	var worst_depth := 0.0
	var max_spin := 0.0
	var max_energy_ratio := 0.0
	var peak_internal := 0.0
	var peak_offset := 0.0
	var scenarios := 0
	for trial in N:
		var env := Env.new()
		env.kind = [&"paved", &"grass", &"dirt", &"water"][trial % 4]
		if trial % 5 == 0:
			env.obstacles = Obstacles.new()
			env.obstacles.add_box(Vector3(0, 3, -12), Vector3(7, 6, 0.20), 0.12, &"wall")
		var f := Flight.new(env)
		var speed := rng.randf_range(1.0, 74.0)
		var sink := rng.randf_range(3.0, 33.0)
		var pitch := rng.randf_range(-1.5, 0.8)
		var bank := rng.randf_range(-PI, PI)
		f.reset(Vector3.UP * 9.0, 64.0, 0.0, 0.0, 0, 0.0)
		f.basis = Basis.from_euler(Vector3(pitch, 0.0, bank))
		f.velocity = Vector3(rng.randf_range(-9.0, 9.0), -sink, -speed)
		f.omega = Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-0.8, 0.8))
		f._read_state()
		var start_energy := _energy(f)
		var collided := false
		for frame in 720:
			f.step(DT, {"assisted": false})
			collided = collided or f.on_ground or f.crashed
			var internal := _deformation_energy(f)
			peak_internal = maxf(peak_internal, internal)
			var offset := _max_offset(f)
			peak_offset = maxf(peak_offset, offset)
			var ratio := (_energy(f) + internal) / start_energy
			max_energy_ratio = maxf(max_energy_ratio, ratio)
			max_spin = maxf(max_spin, f.omega.length())
			worst_depth = minf(worst_depth, f.agl_m)
			if (not f.velocity.is_finite() or not f.position.is_finite() or not f.omega.is_finite()
					or not f.basis.is_finite() or absf(f.basis.determinant() - 1.0) > 0.001
					or not is_finite(ratio) or not is_finite(offset) or offset > 3.0
					or ratio > 1.15 or f.agl_m < -0.8 or f.omega.length() > 85.0):
				failures += 1
				printerr("FAIL trial=%d frame=%d %s h=%.3f energy=%.3f spin=%.2f offset=%.3f" %
						[trial, frame, env.kind, f.agl_m, ratio, f.omega.length(), offset])
				break
		if collided:
			scenarios += 1
	if scenarios < N - 2:
		failures += 1
	print("MODES peak_internal_J=%.3f peak_offset_m=%.4f" % [peak_internal, peak_offset])
	print("STRESS cases=%d impacts=%d energy_ratio_max=%.4f max_spin=%.2f min_height=%.3f failures=%d" %
			[N, scenarios, max_energy_ratio, max_spin, worst_depth, failures])
	quit(1 if failures else 0)


func _energy(f) -> float:
	return f.mass * (9.80665 * f.agl_m + 0.5 * f.velocity.length_squared()) + 0.5 * f.omega.dot(f.omega * f.inertia)


func _max_offset(f) -> float:
	var max_sq := 0.0
	for nodes: PackedVector4Array in f.flex.values():
		for u in nodes:
			if not u.is_finite():
				return INF
			max_sq = maxf(max_sq, Vector3(u.x, u.y, u.z).length_squared())
	return sqrt(max_sq)


func _deformation_energy(f) -> float:
	# Soma das parcelas elásticas e cinéticas relativas das peças ligadas.
	var twice := 0.0
	for span in [f._structure.left, f._structure.right]:
		if f.detached[span.id]:
			continue
		for axis in [span.axial, span.vertical, span.chord, span.twist]:
			var e: Vector4 = axis.gradient * axis.u - axis.permanent
			twice += axis.mass.dot(axis.v * axis.v) + axis.k.dot(e * e) + axis.support * axis.u.y * axis.u.y
	for leg in f._structure.legs:
		if f.detached[leg.id]:
			continue
		var e: Vector3 = leg.u - leg.permanent
		twice += leg.mass * leg.v.length_squared() + (1.0 - 0.63 * leg.wear) * leg.stiffness.dot(e * e)
	return twice * 0.5
