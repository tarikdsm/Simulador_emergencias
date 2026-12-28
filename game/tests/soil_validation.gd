# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Dirt must stay on the part that touched down, even if it separates
## before the renderer consumes the contact.
const Model := preload("res://sim/flight.gd")
const Soil := preload("res://sim/soil.gd")
const Floor := preload("res://tests/sim_env.gd")
const Sortie := preload("res://play/sortie.gd")
const Recorder := preload("res://play/recorder.gd")
const Pilot := preload("res://play/pilot.gd")
const DT := 1./120.
var checks := 0
var failures := 0


func check(ok: bool,label: String) -> void:
	checks += 1
	if ok: return
	if failures<12: printerr("FAIL ",label)
	failures += 1


func _init() -> void:
	_dose()
	_surface()
	_pieces()
	_rewind()
	print("SOIL checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))


func _dose() -> void:
	var f := Model.new(Floor.new())
	var centre := Vector3(-4.,.9,.24)
	var id := &"wing_l"
	for kind in [&"paved",&"water",&"building",&"tree",&"aircraft"]:
		Soil.deposit(f.soil,id,centre,kind,3.)
		check(f.soil[id]==Vector4.ZERO,"foreign material")
	Soil.deposit(f.soil,id,centre,&"grass",.2)
	var g: Vector4 = f.soil[id]
	check(g.w<-.17 and g.w>-.19 and is_equal_approx(g.x,centre.x),"grass")
	Soil.deposit(f.soil,id,centre,&"dirt",.001)
	check(f.soil[id]==g,"small speck")
	Soil.deposit(f.soil,id,centre,&"grass",.3)
	var g2: Vector4 = f.soil[id]
	check(is_equal_approx(g2.w,exp(-.5)-1.),"dose additive on pristine remainder")
	Soil.deposit(f.soil,id,centre,&"dirt",150.)
	check(f.soil[id].w==1. and f.soil.wing_r==Vector4.ZERO,"saturation")
	f.env.kind = &"water"
	f.position = Vector3.ZERO
	Soil.immersed(f,DT)
	check(f.soil[id].w==1.,"dry wing above water")
	f.position.y = -1.
	Soil.immersed(f,DT)
	check(f.soil[id].w>.96 and f.soil[id].w<.98,"gradual")
	for i in 40: Soil.immersed(f,DT)
	check(f.soil[id]==Vector4.ZERO,"washed")
	f.position.y = 1.
	Soil.deposit(f.soil,id,centre,&"dirt",20.)
	f.reset(Vector3.UP*5.)
	check(f.soil[id]==Vector4.ZERO,"reset")


func _surface() -> void:
	for kind in [&"paved",&"grass",&"dirt"]:
		var env := Floor.new()
		env.kind = kind
		var f := Model.new(env)
		f.reset(Vector3.UP*1.25,7.)
		for i in 120: f.step(DT,{"throttle":.05})
		for part in f.PARTS:
			check(f.soil[part]==Vector4.ZERO,"clean taxi %s %s" % [kind,part])
		f.reset(Vector3.UP*5.1,90.)
		f.basis *= Basis(Vector3.BACK,deg_to_rad(107.))
		f.velocity.y = -16.
		f._read_state()
		for i in 240: f.step(DT,{})
		var count := 0
		for part in f.PARTS:
			var mark: Vector4 = f.soil[part]
			check(mark.is_finite() and absf(mark.w)<=1.,"finite")
			if mark.w==0.: continue
			check((kind==&"dirt" and mark.w>0.) or (kind==&"grass" and mark.w<0.),"sign")
			count += 1
		print("GROUND ",kind," stained=",count," detached=",f.fragments.size())
		check(count==0 if kind==&"paved" else count>=2,"ground marks")


func _pieces() -> void:
	for part in Model.Fragment.PIVOTS:
		var env := Floor.new()
		env.kind = &"dirt"
		var f := Model.new(env)
		f.reset(Vector3.UP*4.2,20.)
		var d := Model.Fragment.release(f,part,DT)
		d.velocity.y = -9.
		var clean := d.duplicate(true)
		for i in 150:
			Model.Fragment.advance(d,DT,env,f.soil,part)
			Model.Fragment.advance(clean,DT,env)
		check(clean==d,"passive "+String(part))
		var mark: Vector4 = f.soil[part]
		check(mark.w>.03,"piece "+String(part))
		var at := Vector3(mark.x,mark.y,mark.z)
		check(at.distance_to(Model.Fragment.PIVOTS[part]+d.offset)<=d.reach+.001,"probe in piece")
		for other in f.PARTS:
			if other!=part: check(f.soil[other]==Vector4.ZERO,"isolated")
		env.kind = &"water"
		d.position = Vector3.UP*2.
		d.sleeping = false
		d.rest_time = 0.
		d.velocity = Vector3.DOWN*7.
		for i in 500: Model.Fragment.advance(d,DT,env,f.soil,part)
		check(f.soil[part].w==0.,"water piece "+String(part))


func _rewind() -> void:
	var env := Sortie.Region.new()
	var s := Sortie.new(env)
	s.cases.write_enabled = false
	s.begin(0)
	var f := s.f
	var p := Pilot.new()
	var rec := Recorder.new()
	var test := Vector3(2120.,0.,-212.)
	test.y = env.ground(test.x,test.z)+4.95
	f.reset(test,91.)
	f.basis *= Basis(Vector3.BACK,deg_to_rad(109.))
	f.velocity.y = -18.
	f._read_state()
	p.reset(f)
	rec.begin(s,p.command)
	var trace := [f.soil.duplicate()]
	for i in 580:
		s.step(DT,p.command)
		rec.record(p.command)
		trace.append(f.soil.duplicate())
	check(f.soil!=trace[0] and f.fragments.size()>0,"recorded grass rollover")
	rec.open()
	for i in range(579,0,-7):
		rec.seek(i)
		check(f.soil==trace[i],"replay %d" % i)
	rec.exit()
	check(f.soil==trace[-1],"restore")
