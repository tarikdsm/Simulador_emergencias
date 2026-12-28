# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Exercise the real apron, a 5 cm wall, a post and random access into a crash.
const Main := preload("res://main.gd")
const Runner := preload("res://bench/benchmark.gd")
const Flight := preload("res://sim/flight.gd")
const Piece := preload("res://sim/fragment.gd")
const Obstacles := preload("res://world/obstacles.gd")
const Env := preload("res://tests/sim_env.gd")
const DT := 1./120.
var checks := 0
var failures := 0


func _initialize() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		printerr("Use -- --test to isolate player settings")
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	if failures<10: printerr("FAIL ",label)
	failures += 1


func _run() -> void:
	_sweep(false)
	_sweep(true)
	_contacts()
	_deformed_release()
	var game := Main.new()
	root.add_child(game)
	game._bench = Runner.new()
	game.benchmark_phase(&"impact")
	var r := game.recorder
	var f := game.sortie.f
	var trace := [{}]
	var first := -1
	# Record the complete fragment state at 120 Hz, independent of rendering.
	for i in 1440:
		game._physics_process(DT)
		if not f.fragments.is_empty() and first<0: first=i+1
		if r.end>trace.size()-1: trace.append(f.fragments.duplicate(true))
	check(first>0 and r.end>first+900,"recorded 8 seconds after the rupture")
	check(f.fragments.has(&"wing_l") and f.fragments.size()>=3,"multiple independent fragments")
	var before := f.fragments.duplicate(true)
	for id in f.fragments:
		var d: Dictionary = f.fragments[id]
		print("PART ",id," pos=",d.position," obstacles=",d.impacts," / ",d.last_kind," at_rest=",d.sleeping)
		check(Piece.pose(d).is_finite(),"finite pose")
		check(absf(d.basis.determinant()-1.)<.001,"orthonormal")
	r.open()
	r.seek(0)
	check(f.fragments.is_empty(),"airframe intact before impact")
	for i in r.end:
		r._step()
		check(trace[i+1]==f.fragments,"frame %d"%(i+1))
	for tick in [first+15, first-1, first+517, first, first+28, r.end, first+2, 0, first+14]:
		r.seek(tick)
		check(f.fragments==trace[tick],"seek %d"%tick)
		game.review._place(game)
		for id in f.fragments:
			var part: Node3D = game.plane.parts[id]
			var expected := Piece.pose(f.fragments[id])
			check(part.top_level and part.global_transform.is_equal_approx(expected),"visual pose "+id)
		var copy := f.fragments.duplicate(true)
		for dt in [0., 1./144., 1./30., 1./60., 0.]:
			game.plane.sync(f,dt,false)
		check(f.fragments==copy,"render cannot advance the physics")
	r.exit()
	check(f.fragments==before,"live state restored after replay")
	game.depart(0)
	check(f.fragments.is_empty() and game.plane._damage._fragments.is_empty(),"new flight")
	game._bench.free()
	game._bench=null
	print("FRAGMENT checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))


func _sweep(tree: bool) -> void:
	var env := Env.new()
	env.obstacles = Obstacles.new()
	if tree:
		env.obstacles.add_tree(Vector3(0.,0.,-3.98),9.,.07)
	else:
		env.obstacles.add_box(Vector3(0.,4.,-3.98),Vector3(14.,8.,.05),.0,&"hangar")
	var f := Flight.new(env)
	f.reset(Vector3(0.,3.,0.),95.)
	f.basis = Basis.IDENTITY
	f.velocity = Vector3(0.,0.,-86.)
	f.omega = Vector3.ZERO
	f.strike(&"engine",f.position,1.,&"overload")
	var p: Dictionary = f.fragments.engine
	var hit := false
	for i in 16:
		Piece.advance(p,DT,env)
		if p.impacts:
			hit = true
			check(p.last_kind==(&"tree" if tree else &"hangar"),"obstacle type")
			check(p.position.z>-3.98,"retained on incident side")
			check(p.velocity.z>0.,"normal impulse reverses translational motion")
			break
	check(hit,"swept obstacle")


func _contacts() -> void:
	var env := Env.new()
	var f := Flight.new(env)
	f.reset(Vector3(0.,31.,0.),80.)
	f.omega = Vector3(.6,.3,-1.1)
	for id in Piece.PIVOTS:
		var p := Piece.release(f,id,DT)
		var expected: Vector3 = f.velocity+(f.basis*f.omega).cross(p.position-f.position)
		check(p.velocity==expected,"velocity at release "+id)
		for n in [Vector3.UP,Vector3.RIGHT,Vector3(2,1,-1).normalized(),Vector3(.2,.3,1.).normalized()]:
			var speed: float = p.velocity.length_squared()+p.inertia*p.spin.length_squared()
			Piece._impulse(p,Vector3(.7,.1,-.23),n,.14,.55)
			var after: float = p.velocity.length_squared()+p.inertia*p.spin.length_squared()
			check(after<=speed*1.00001,"dissipative impact "+id)


func _deformed_release() -> void:
	var s := preload("res://play/sortie.gd").new(preload("res://world/region.gd").new())
	var f := s.f
	s.begin(3)
	var checkpoint := preload("res://play/checkpoint.gd").new()
	checkpoint.attach(s)
	var baseline := {}
	for id in [&"engine",&"tail",&"prop"]: baseline[id] = Piece.release(f,id,DT)
	for id in f.frame_flex:
		for i in f.frame_flex[id].size():
			var shift := Vector4(.013*(i+1),-.023*(i+1),.031,.041)
			f.frame_flex[id][i] = shift
			f._frame.previous[id][i] = shift*.73
	var recorded := checkpoint.capture()
	var bytes := var_to_bytes([f.frame_flex,f._frame.previous])
	for id in [&"engine",&"tail",&"prop"]:
		var p := Piece.release(f,id,DT)
		var pivot: Vector3 = Piece.PIVOTS[id]
		var shift := f.frame_offset(id,pivot)
		check(shift.length()>.01,"nonzero test deformation "+id)
		var body := Transform3D(f.basis,f.position)
		check(p.position.is_equal_approx(body*(pivot+shift)),"shifted centre "+id)
		var origin := pivot+shift if id==&"prop" else pivot
		check(Piece.pose(p).origin.is_equal_approx(body*origin),"mount continuity "+id)
		var relative: Vector3 = p.velocity-f.velocity-(f.basis*f.omega).cross(p.position-f.position)
		check(relative.length()>.001 and relative.length()<8.0001,"bounded shaft or rail velocity "+id)
		if id==&"prop": continue
		for i in p.probes.size():
			var q: Vector3 = pivot+baseline[id].probes[i]
			var expected := body*(q+f.frame_offset(id,q))
			var world: Vector3 = p.position+p.basis*p.probes[i]
			check(world.distance_to(expected)<.0011,"probe and deformed support "+id)
	for i in 2:
		for id in f.frame_flex:
			f.frame_flex[id].fill(Vector4.ZERO)
			f._frame.previous[id].fill(Vector4.ZERO)
		checkpoint.restore(recorded)
		check(var_to_bytes([f.frame_flex,f._frame.previous])==bytes,"no mutable array shared with checkpoint")
