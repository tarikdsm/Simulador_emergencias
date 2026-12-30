# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Movimentos prescritos para isolar a resposta óptica da dinâmica.
const View := preload("res://play/view.gd")
const Region := preload("res://world/region.gd")
const Flight := preload("res://sim/flight.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const DT := 1./120.
var env := Region.new()
var f := Flight.new(env)
var plane := Trainer.new()
var camera := View.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<=12: printerr("FAIL ",label)


func run() -> void:
	root.add_child(plane)
	root.add_child(camera)
	f.reset(Vector3.UP*2000.,85.)
	plane.position = f.position
	for axis in [Vector3.RIGHT,Vector3.FORWARD,Vector3.UP]:
		for sign_ in [-1.,1.]:
			var samples: Array[Basis] = []
			for hz in [30,60,120]:
				var poses := _loop(axis,sign_,hz)
				if not samples.is_empty():
					var gap := 0.
					for i in poses.size(): gap = maxf(gap,_angle(samples[i],poses[i]))
					check(gap<4.5,"caminho da câmera entre 30 e 120 Hz · %.2f°" % gap)
				else: samples = poses
	_real()
	print("VIEW checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)


func _loop(axis: Vector3, sign_: float, hz: int) -> Array[Basis]:
	var poses: Array[Basis] = []
	camera.reset(false)
	var last := Basis.IDENTITY
	var frame := 0.
	var speed := 0.
	var roll := 0.
	var radius := 0.
	var neutral := Basis.IDENTITY
	var initial := f.velocity
	for i in hz*6+1:
		var angle := sign_*TAU*minf(1.,i/(4.*hz))
		plane.basis = Basis(axis,angle)
		camera.follow(f,plane,env,1./hz)
		if i==0: neutral = camera.basis
		if i>0:
			var delta := _angle(last,camera.basis)
			speed = maxf(speed,hz*delta)
			frame = maxf(frame,delta)
		radius = maxf(radius,camera.position.distance_to(plane.position))
		if i==hz*2 and axis==Vector3.FORWARD: roll = absf(rad_to_deg(camera._bank))
		last = camera.basis
		if i%(hz/10)==0: poses.append(last)
	check(speed<171.,"velocidade óptica limitada a 171°/s")
	check(roll<12.,"sem inversão da câmera com o avião de dorso")
	check(_angle(neutral,camera.basis)<.3 and radius<20.,"retorno ao enquadramento")
	check((camera.basis.get_scale()-Vector3.ONE).length()<1.e-6,"base da câmera unitária")
	check(f.velocity==initial,"câmera não muda velocidade do avião")
	if hz==60: print("OPTICS axis=",axis*sign_," frame=%.3f speed=%.2f roll=%.2f" % [frame,speed,roll])
	return poses


func _real() -> void:
	# Mesma trajetória nos dois processos, um com câmera e um sem ela.
	var ref := Flight.new(Region.new())
	var worst := 0.
	var sample := Basis.IDENTITY
	for assisted in [false,true]:
		camera.reset(false)
		f.reset(Vector3.UP*1400.,85.)
		ref.reset(Vector3.UP*1400.,85.)
		var cmd := {"assisted":assisted,"pitch":-1.,"roll":-.85,"throttle":1.}
		for i in 1200:
			if i==480: cmd = {"assisted":assisted,"throttle":1.}
			f.step(DT,cmd)
			ref.step(DT,cmd)
			if i%2: continue
			plane.transform = Transform3D(f.basis,f.position)
			camera.follow(f,plane,env,2.*DT)
			if i>0: worst = maxf(worst,_angle(sample,camera.basis))
			sample = camera.basis
		check(f.position==ref.position and f.basis==ref.basis and f.velocity==ref.velocity,"isolamento do passo de voo")
	check(worst<3.,"passagem real")
	print("OPTICS_REAL max_frame_deg=%.4f" % worst)


static func _angle(a: Basis,b: Basis) -> float:
	var r := a.orthonormalized().transposed()*b.orthonormalized()
	return rad_to_deg(acos(clampf(.5*(r.x.x+r.y.y+r.z.z-1.),-1.,1.)))
