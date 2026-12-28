extends SceneTree
## Run with --headless --path game --script res://tests/perf_obstacles.gd.

const Grid := preload("res://world/obstacles.gd")
const TEST_SEED := 142701
var _checks := 0
var _failed := 0


func _init() -> void:
	_exact_cases()
	_random_cases()
	_compare_cells()
	print("OBSTACLES checks=%d failures=%d" % [_checks, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		if _failed < 12:
			printerr("FAIL ", label)


func _hit(result: Dictionary, kind: StringName, t: float, point: Vector3, normal: Vector3) -> void:
	_check(not result.is_empty(), "missing %s t=%.6f" % [kind, t])
	if result.is_empty():
		return
	_check(result.kind == kind, "wrong kind " + str(result))
	_check(absf(result.t - t) < 0.00005, "wrong contact time " + str(result))
	_check(result.position.distance_to(point) < 0.0002, "wrong surface " + str(result))
	_check(result.normal.distance_to(normal) < 0.0002, "wrong normal " + str(result))


func _exact_cases() -> void:
	var grid := Grid.new()
	var a := Vector3(-10, 0, 0)
	var b := -a
	_check(grid.sweep(a, b, 0.0).is_empty(), "empty map")
	grid.add_box(Vector3.ZERO, Vector3(4, 6, 8), 0.0, &"hangar")
	_hit(grid.sweep(a, b, 0.5), &"hangar", 0.375, Vector3.LEFT * 2, Vector3.LEFT)
	_hit(grid.sweep(b, a, 0.0), &"hangar", 0.4, Vector3.RIGHT * 2, Vector3.RIGHT)
	_hit(grid.sweep(a, Vector3(-3, 0, 0), 1.0), &"hangar", 1.0, Vector3.LEFT * 2, Vector3.LEFT)
	_hit(grid.sweep(Vector3.UP * 7, Vector3.DOWN * 3, 0.25), &"hangar", 0.375,
		Vector3.UP * 3, Vector3.UP)
	_hit(grid.sweep(Vector3.LEFT, Vector3.LEFT, 0.5), &"hangar", 0.0,
		Vector3.LEFT * 2, Vector3.LEFT)
	_hit(grid.sweep(Vector3(2.5, 0, 0), Vector3(2.5, 0, 0), 1.0), &"hangar", 0.0,
		Vector3.RIGHT * 2, Vector3.RIGHT)
	_check(grid.sweep(Vector3(4, 0, 0), Vector3(4, 0, 0), 1.0).is_empty(), "stationary miss")
	_check(grid.sweep(Vector3(-5, 3.9, 4.9), Vector3(5, 3.9, 4.9), 1.0).is_empty(),
		"expanded slabs caused a false corner hit")
	_hit(grid.sweep(Vector3(-5, 3.6, 0), Vector3(5, 3.6, 0), 1.0), &"hangar", 0.22,
		Vector3(-2, 3, 0), Vector3(-0.8, 0.6, 0))
	_hit(grid.sweep(Vector3(-5, 4, 0), Vector3(5, 4, 0), 1.0), &"hangar", 0.3,
		Vector3(-2, 3, 0), Vector3.UP)
	var n := Vector3.ONE.normalized()
	var corner := Vector3(2, 3, 4)
	_hit(grid.sweep(corner + n * 10, corner, 1.0), &"hangar", 0.9, corner, n)
	var yaw := deg_to_rad(32.0)
	var center := Vector3(-49, 3, -24)
	var side := Vector3.LEFT.rotated(Vector3.UP, yaw)
	grid.add_box(center, Vector3(6, 4, 24), yaw, &"house")
	_hit(grid.sweep(center + side * 10, center, 0.5), &"house", 0.65, center + side * 3, side)

	grid.add_tree(Vector3(-5, -1, 0), 8.0, 0.15)
	_hit(grid.sweep(a, b, 0.1), &"tree", 4.75 / 20.0, Vector3(-5.15, 0, 0), Vector3.LEFT)
	_hit(grid.sweep(Vector3(-5, 10, 0), Vector3(-5, 0, 0), 0.1), &"tree", 0.29,
		Vector3(-5, 7, 0), Vector3.UP)
	_hit(grid.sweep(Vector3(-5, -4, 0), Vector3(-5, 0, 0), 0.0), &"tree", 0.75,
		Vector3(-5, -1, 0), Vector3.DOWN)
	_hit(grid.sweep(Vector3(-5.4, 1, 0.25), Vector3(-4.6, 1, 0.25), 0.1), &"tree", 0.5,
		Vector3(-5, 1, 0.15), Vector3.BACK)
	_check(grid.sweep(Vector3(-6, 7.11, 0), Vector3(-4, 7.11, 0), 0.1).is_empty(), "above tip")
	_check(grid.sweep(Vector3(-6, 7.08, 0.24), Vector3(-4, 7.08, 0.24), 0.1).is_empty(),
		"rounded tree tip")
	grid.add_tree(Vector3(24.05, 0, -24), 15.0, 0.2)
	_hit(grid.sweep(Vector3(23, 2, -24), Vector3(23.95, 2, -24), 0.05), &"tree",
		0.8 / 0.95, Vector3(23.85, 2, -24), Vector3.LEFT)
	grid.add_box(Vector3(-100, 1, 25), Vector3(90, 4, 3), 0.0, &"bridge")
	_hit(grid.sweep(Vector3(-139, 0, -88), Vector3(-139, 0, 100), 0.1), &"bridge",
		111.4 / 188.0, Vector3(-139, 0, 23.5), Vector3.FORWARD)


## Independent reference: the squared distance from a segment to a convex body
## is convex. Find a minimum by ternary search, then bisect for the first hit.
func _reference(p: Vector3, v: Vector3, h: Vector3, r: float) -> float:
	var lo := 0.0
	var hi := 1.0
	if p.distance_squared_to(p.clamp(-h, h)) <= r * r:
		return 0.0
	for i in 40:
		var l := lerpf(lo, hi, 1.0 / 3)
		var u := lerpf(lo, hi, 2.0 / 3)
		var x := p + l * v
		var y := p + u * v
		if x.distance_squared_to(x.clamp(-h, h)) < y.distance_squared_to(y.clamp(-h, h)):
			hi = u
		else:
			lo = l
	var mid := p + hi * v
	if mid.distance_squared_to(mid.clamp(-h, h)) > r * r:
		return INF
	lo = 0.0
	for i in 26:
		var t := 0.5 * (lo + hi)
		mid = p + t * v
		if mid.distance_squared_to(mid.clamp(-h, h)) <= r * r:
			hi = t
		else:
			lo = t
	return hi


func _random_cases() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = TEST_SEED
	var hits := 0
	for i in 2400:
		var grid := Grid.new()
		var center := Vector3(rng.randf_range(-1200, 1200), rng.randf_range(-20, 100),
				rng.randf_range(-1200, 1200))
		var h := Vector3(rng.randf_range(0.2, 7), rng.randf_range(1, 5), rng.randf_range(0.5, 9))
		var yaw := rng.randf_range(-PI, PI)
		var radius := rng.randf_range(0.02, 1.2)
		var rounding := 0.0
		if i % 2 == 0:
			grid.add_box(center, h * 2.0, yaw, &"house")
		else:
			rounding = rng.randf_range(0.1, 0.8)
			grid.add_tree(center - Vector3.UP * h.y, h.y * 2, rounding)
			h = Vector3.UP * (h.y - rounding)
			yaw = 0.0
		var a := center + Vector3(rng.randf_range(-14, 14), rng.randf_range(-7, 7), rng.randf_range(-14, 14))
		var b := center + Vector3(rng.randf_range(-9, 9), rng.randf_range(-5, 5), rng.randf_range(-9, 9))
		if i % 3 == 0:
			b = center - (a - center)
		var ref := _reference((a - center).rotated(Vector3.UP, -yaw),
				(b - a).rotated(Vector3.UP, -yaw), h, radius + rounding)
		var result := grid.sweep(a, b, radius)
		if is_inf(ref):
			_check(result.is_empty(), "unexpected random hit %d" % i)
			continue
		hits += 1
		_check(grid.may_hit(a, b, radius), "broad phase dropped hit %d" % i)
		_check(not result.is_empty(), "missing random hit %d" % i)
		if not result.is_empty():
			_check(absf(result.t - ref) < 0.0002, "random TOI %d %.7f != %.7f" % [i, result.t, ref])
			_check(is_equal_approx(result.normal.length(), 1.0), "normal length %d" % i)
			if ref > 0.0:
				var probe: Vector3 = result.position + radius * result.normal
				_check(probe.distance_to(a.lerp(b, result.t)) < 0.0005, "contact mismatch %d" % i)
	print("REFERENCE cases=2400 contacts=%d seed=%d" % [hits, TEST_SEED])


func _compare_cells() -> void:
	var baseline := -1
	for size in [8, 12, 16, 24, 32, 64, 128]:
		var rng := RandomNumberGenerator.new()
		rng.seed = TEST_SEED
		var grid := Grid.new(size)
		var begin := Time.get_ticks_usec()
		for i in 20000:
			var p := Vector3(rng.randf_range(-1000, 1000), 0.0, rng.randf_range(-1000, 1000))
			if i % 16 == 0:
				grid.add_box(p + Vector3.UP * 3, Vector3(12, 6, 8), rng.randf_range(-PI, PI), &"house")
			else:
				grid.add_tree(p, rng.randf_range(5, 18), 0.3)
		var built := Time.get_ticks_usec()
		var hits := 0
		for i in 30000:
			var a := Vector3(rng.randf_range(-1000, 1000), 4.0, rng.randf_range(-1000, 1000))
			if not grid.sweep(a, a + Vector3(0.5, -0.02, 0.375), 0.15).is_empty():
				hits += 1
		var elapsed := Time.get_ticks_usec() - built
		if baseline == -1:
			baseline = hits
		_check(hits == baseline and hits > 0, "inconsistent cell sizing at %s" % size)
		print("GRID cell_m=%d build_ms=%.3f us_per_query=%.3f hits=%d" %
			[size, (built - begin) / 1000.0, elapsed / 30000.0, hits])
