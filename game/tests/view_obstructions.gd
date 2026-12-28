# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Follow a real 120 Hz apron crash, then orbit around a thin wall, a hangar
## corner, a utility pole and a tree. The cockpit must remain in pilot space.

const Main := preload("res://main.gd")
const Runner := preload("res://bench/benchmark.gd")
const Obstacles := preload("res://world/obstacles.gd")
const DT := 1./120.
var checks := 0
var failures := 0
var inside := 0
var blind := 0
var near := 0
var jumped := 0
var min_radius := INF
var worst := 0.
var _last := Vector3.INF


func _initialize() -> void:
	if not "--test" in OS.get_cmdline_user_args(): quit(2)
	else: _run.call_deferred()


func check(ok: bool,label: String) -> void:
	checks += 1
	if ok: return
	if failures<6: printerr("FAIL ",label)
	failures += 1


func _measure(g: Main) -> void:
	var eye := g.camera.global_position
	var f := g.sortie.f
	var pivot := lerpf(1.84,.72,smoothstep(0.,1.,g.camera._crash_blend))
	var anchor := g.plane.global_position + Vector3.UP*pivot
	var r := eye.distance_to(anchor)
	check(g.camera.global_transform.is_finite(),"finite pose")
	check(eye.y>g.region.ground(eye.x,eye.z)+.85,"height")
	if not g.region.sweep(eye,eye,.2).is_empty(): inside+=1
	if g.region.sweep(anchor,anchor,.07).is_empty() and not g.region.sweep(anchor,eye,.065).is_empty(): blind+=1
	if r<5.95: near+=1
	min_radius = minf(min_radius,r)
	if _last.is_finite():
		var displacement := _last.distance_to(eye)
		worst = maxf(worst,displacement)
		if displacement>1.6:
			if "--trace" in OS.get_cmdline_user_args():
				print("MOVE ",displacement," time=",f.time_s," orbit=",g.camera.look," from=",_last," to=",eye)
			jumped+=1
	_last = eye


func _report(label: String) -> void:
	print("VIEW %s inside=%d blind=%d close=%d jumps=%d radius=%.2f max_step=%.2f" % [label,inside,blind,near,jumped,min_radius,worst])
	check(inside==0,label+" clear eye")
	check(blind==0,label+" clear sight")
	check(near==0,label+" distance")
	check(jumped==0,label+" continuity")
	inside = 0
	blind = 0
	near = 0
	jumped = 0
	min_radius = INF
	worst = 0.
	_last = Vector3.INF


func _run() -> void:
	var g := Main.new()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._bench = Runner.new()
	g.sound.volume = 0.
	g.benchmark_phase(&"impact")
	g.camera.reset(false)
	g.camera.look = Vector2(.29,-.12)
	var f := g.sortie.f
	for k in 480:
		g._physics_process(DT)
		g._physics_process(DT)
		g.plane.global_transform = Transform3D(f.basis,f.position)
		g.camera.follow(f,g.plane,g.region,2.*DT)
		_measure(g)
	check(f.crashed,"crash")
	_report("apron")
	f.reset(Vector3.ZERO)
	g.plane.global_transform = Transform3D(f.basis,f.position)
	for label in ["wall","corner","pole","tree","clear"]:
		var o := Obstacles.new()
		g.region.obstacles = o
		match label:
			"wall": o.add_box(Vector3(0.,5.,2.45),Vector3(20.,10.,.05),0.,&"hangar")
			"corner": o.add_box(Vector3(-3.,4.,6.),Vector3(9.,8.,5.),.37,&"hangar")
			"pole": o.add_box(Vector3(0.,6.,7.),Vector3(.22,12.,.22),0.,&"pole")
			"tree": o.add_tree(Vector3(.3,0.,8.),12.,.42)
		g.camera.reset(false)
		for k in 480:
			g.camera.look = Vector2(-PI+2.*TAU*k/479.,.14*sin(k*.073))
			g.camera.follow(f,g.plane,g.region,1./60.)
			_measure(g)
		_report(label)
	g.camera.reset(true)
	g.camera.follow(f,g.plane,g.region,0.)
	check(g.camera.global_position.distance_to(g.plane.global_transform*g.plane.eye().origin)<.001,"pilot seat")
	g._bench.free()
	g._bench = null
	g.queue_free()
	await process_frame
	await create_timer(.1).timeout
	print("OBSTRUCTION checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))
