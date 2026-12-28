# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## A fragment supported by a structure should eventually sleep like a piece
## supported by terrain. Check a real hangar and a rotated thin platform.
## --slopes adds deterministic releases on actual wooded slopes.

const Main = preload("res://main.gd")
const Fragment = preload("res://sim/fragment.gd")
const Samples = preload("res://bench/samples.gd")
const Env = preload("res://tests/sim_env.gd")
const Grid = preload("res://world/obstacles.gd")
const HZ := 120
const DT := 1. / HZ
var app: Main
var failures := 0
var checks := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--test" not in OS.get_cmdline_user_args():
		printerr("Use --headless --script res://tests/perf_fragment_rest.gd -- --test")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	app = Main.new()
	root.add_child(app)
	app.process_mode = Node.PROCESS_MODE_DISABLED
	app.benchmark_phase(&"external")
	var result := {
		"paved": _drop(Vector3(0., 2., 102.), 0.),
		"roof": _drop(Vector3(168., 12.36, 102.), 10.36)
	}
	if "--slopes" in OS.get_cmdline_user_args(): result.slopes = _slopes()
	_check(result.paved.active == 0, "still moving on pavement")
	_check(result.roof.active == 0, "still moving on roof")
	_edges()
	result.checks = checks
	result.failures = failures
	print("AUDIT_SUPPORT ", JSON.stringify(result))
	print("SUPPORT checks=%d failures=%d" % [checks,failures])
	quit(mini(failures, 1))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures <= 15: printerr("FAIL ", label)


func _drop(center: Vector3, floor_y: float) -> Dictionary:
	var env := app.region
	var f := app.sortie.f
	f.reset(center, 58.)
	f.basis = Basis.IDENTITY
	f.velocity = Vector3.DOWN
	f.omega = Vector3.ZERO
	f.rpm = 0.
	var pieces := {}
	var after_10 := {}
	var late := PackedFloat64Array()
	var lowest := INF
	for id in Fragment.PIVOTS: pieces[id] = Fragment.release(f, id, DT)
	for tick in 20 * HZ:
		env.clock = DT * tick
		var start := Time.get_ticks_usec()
		for id in pieces: Fragment.advance(pieces[id], DT, env)
		if tick >= 10 * HZ: late.append(Time.get_ticks_usec() - start)
		if tick + 1 == 10 * HZ: after_10 = pieces.duplicate(true)
		for id in pieces:
			var p: Dictionary = pieces[id]
			for probe in p.probes:
				lowest = minf(lowest, (p.position + p.basis * probe).y - p.radius)
	_check(lowest >= floor_y - .005, "support crossed during approach")
	var active := 0
	var details := {}
	for id in pieces:
		var p: Dictionary = pieces[id]
		if not p.sleeping: active += 1
		_check(Fragment.pose(p).is_finite(), "non-finite %s" % id)
		var low := INF
		for probe in p.probes:
			low = minf(low, (p.position + p.basis * probe).y - p.radius)
		_check(absf(low - floor_y) < .005, "lost support %s at %.3f m" % [id, low])
		_check(after_10[id] == p, "drift after rest %s" % id)
		if floor_y > 0.:
			_check(p.impacts > 0 and p.last_kind == &"hangar", "wrong supporting obstacle")
		details[id] = {
			"impacts": p.impacts, "late_impacts": p.impacts - after_10[id].impacts,
			"last": p.last_kind, "sleep": p.sleeping, "y": p.position.y,
			"late_drift": p.position.distance_to(after_10[id].position),
			"speed": p.velocity.length(), "spin": p.spin.length()
		}
	return {"active": active, "lowest_m": lowest, "late_us": Samples.stats(late), "parts": details}


func _sphere(at: Vector3, velocity: Vector3) -> Dictionary:
	var piece := Fragment.release(app.sortie.f, &"engine", DT)
	piece.probes = PackedVector3Array([Vector3.ZERO])
	piece.radius = .2
	piece.reach = .2
	piece.position = at
	piece.velocity = velocity
	piece.spin = Vector3.ZERO
	return piece


func _edges() -> void:
	# Single spherical support probe isolates overlap and footprint behaviour.
	var env := Env.new()
	env.obstacles = Grid.new()
	var yaw := .62
	var deck := Vector3(0., 8., 0.)
	var turn := Basis(Vector3.UP, yaw)
	env.obstacles.add_box(deck, Vector3(14., .10, 4.), yaw, &"bridge")
	var p := _sphere(deck + turn * Vector3(5.6, .31, -.8), Vector3.DOWN * 86.)
	Fragment.advance(p, DT, env)
	_check(p.position.y >= 8.2499 and p.velocity.y > 0., "thin deck crossed from above")
	for i in 3 * HZ: Fragment.advance(p, DT, env)
	_check(p.sleeping and absf(p.position.y - 8.25) < .001, "rotated deck rest")
	p = _sphere(deck + Vector3.UP * .18, Vector3.UP * .04)
	Fragment.advance(p, DT, env)
	_check(p.position.y >= 8.2499, "starting overlap")
	p = _sphere(deck + Vector3.UP * .03, Vector3.UP * .2)
	Fragment.advance(p, DT, env)
	_check(p.position.y >= 8.2499, "probe centre barely inside upper face")
	p = _sphere(deck + Vector3.DOWN * .32, Vector3.UP * 46.)
	Fragment.advance(p, DT, env)
	_check(p.velocity.y < 0. and p.position.y <= 7.751, "underside impact")
	p = _sphere(deck + Vector3.DOWN * .18, Vector3.DOWN)
	Fragment.advance(p, DT, env)
	_check(p.position.y < 7.82, "under-deck overlap lifted a departing piece")
	p = _sphere(deck + turn * Vector3(0., 0., 2.14), turn * Vector3(0., 0., -3.))
	Fragment.advance(p, DT, env)
	_check((p.velocity * turn).z > 0. and p.position.y < 8.05, "side overlap lifted a piece")
	p = _sphere(deck + turn * Vector3(0., .25, 1.985), turn * Vector3(0., 0., 8.))
	for i in HZ: Fragment.advance(p, DT, env)
	_check(p.position.y < 7.5 and not p.sleeping, "invisible ledge outside rotated footprint")
	# A second probe starts in contact with a side wall while the first
	# probe is supported by the deck. Both contacts have t = 0.
	env.obstacles.add_box(Vector3(.85, 8.95, 0.), Vector3(.50, 1., 3.), 0., &"wall")
	p = _sphere(Vector3(0., 8.249, 0.), Vector3.RIGHT * 3.)
	p.probes.append(Vector3(.45, .70, 0.))
	p.reach = 1.1
	Fragment.advance(p, DT, env)
	_check(p.velocity.x < 2.6, "simultaneous support suppressed the wall impact")
	_check(p.position.y >= 8.2499, "side contact lost horizontal support")


func _slopes() -> Dictionary:
	var env := app.region
	var f := app.sortie.f
	var trees := FileAccess.get_file_as_bytes("res://art/terrain/trees.bin").to_vector4_array()
	var counts := {"trees": 0, "pieces": 0, "moving_20s": 0, "moving_40s": 0,
		"hits": 0, "repeated": 0}
	var worst := []
	var rest := PackedFloat64Array()
	# Thirty-two evenly spaced trees, including dense and remote sectors.
	for index in 32:
		var tree := trees[index * trees.size() / 32]
		counts.trees += 1
		var y := maxf(env.ground(tree.x, tree.y) + tree.z * .55,
				env.ground(tree.x, tree.y + 7.) + 2.2)
		f.reset(Vector3(tree.x, y, tree.y + 7.), 74., 0., 1200.)
		for id in Fragment.PIVOTS:
			counts.pieces += 1
			var p := Fragment.release(f, id, DT)
			var age := 0
			while not p.sleeping and age < 40 * HZ:
				env.clock = age * DT
				Fragment.advance(p, DT, env)
				age += 1
			if p.impacts > 0: counts.hits += 1
			if p.impacts > 100: counts.repeated += 1
			if age >= 20 * HZ: counts.moving_20s += 1
			if not p.sleeping:
				counts.moving_40s += 1
				if worst.size() < 5:
					worst.append([index, id, p.impacts, p.last_kind, p.velocity.length(), p.spin.length()])
			else:
				rest.append(age * DT)
			if not Fragment.pose(p).is_finite(): failures += 1
	counts.examples = worst
	counts.rest_s = Samples.stats(rest)
	return counts
