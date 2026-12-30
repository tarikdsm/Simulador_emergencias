# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
const Bench := preload("res://sim/tunnel.gd")
const Field := preload("res://sim/flow_field.gd")
const Hub := Vector3(0.,0.,-2.30)
const COUNT := 1400
var checks := 0
var failures := 0
var max_errors := Vector3.ZERO


func check(ok: bool,what: String) -> void:
	checks += 1
	if not ok:
		if failures<8: printerr("FAIL ",what)
		failures += 1


func _initialize() -> void:
	for diameter in [1.68,1.9304,2.12]:
		for speed in [0.,21.,54.,92.]:
			_trial(diameter,speed,true)
			if speed>0.: _trial(diameter,speed,false)
	_transition()
	_reverse()
	print("PROP_WAKE checks=%d max_fraction=%s failures=%d" % [checks,max_errors,failures])
	quit(int(failures!=0))


func _trial(diameter: float,speed: float,power: bool) -> void:
	var b := Bench.new()
	b.f.rotor.configure(134226.,diameter,1.45)
	b.speed = speed
	b.altitude = 0.
	b.incidence = 0.
	b.throttle = 1. if speed!=54. else .68
	b.ignition = power
	b.equilibrate()
	var field := Field.new()
	field.configure(b)
	var idle := Field.new()
	idle.configure(b)
	idle.jets.clear()
	idle.propeller=null
	var t := b.thrust
	var q := -b.f._aero.blade_torque
	var r := .5*b.f.rotor.diameter
	var prefix := "V=%.0f D=%.3f n=%.1f" % [speed,diameter,b.f.rpm]
	check(signf(b.induced)==signf(t),prefix+" sinal da velocidade")
	if not power: check(t<0. and q>0.,prefix+" molinete freia o ar")
	for plane in [0.,.15,2.,5.,10.]:
		var actual := _integrate(field,idle,r,plane*r,speed,b.rho)
		var force := t*smoothstep(-2.,2.,plane)
		var torque := q*(.5 if plane==0. else 1.)
		var err_t := absf(actual.x-force)/maxf(1.,absf(force))
		var err_q := absf(actual.y-torque)/maxf(1.,absf(torque))
		var power_axis := -q*TAU*b.f.rpm/60.
		var excess := maxf(0.,actual.z-power_axis)/maxf(1.,absf(power_axis))
		if plane==0. or plane==2.:
			if diameter==1.9304:
				print("%s x=%.2f T=%.4f/%.4f Q=%.4f/%.4f P=%.2f/%.2f" % [prefix,plane,actual.x,force,actual.y,torque,actual.z,power_axis])
		var far: bool = plane>=2.
		max_errors = max_errors.max(Vector3(err_t,err_q,excess if far else 0.))
		check(err_t<.0002,prefix+" força a %.2f R" % plane)
		check(err_q<.0002,prefix+" torque a %.2f R" % plane)
		if far: check(excess<.001,prefix+" energia da esteira a %.2f R" % plane)


# Subtrair o campo de fundo no mesmo ponto, incluindo a circulação
# da empenagem. O balanço de quantidade de movimento usa o disco isolado.
func _integrate(field: Field,idle: Field,radius: float,z: float,u: float,rho: float) -> Vector3:
	var dr := (1.2*radius+.28*absf(z))/COUNT
	var force := 0.
	var torque := 0.
	var watts := 0.
	var at := Hub+Vector3.BACK*z
	for i in COUNT:
		var x := dr*(i+.5)
		var point := at+Vector3.RIGHT*x
		var dv := field.velocity(point)-idle.velocity(point)
		var dm := TAU*x*dr*rho*absf(u+dv.z)
		force += dm*dv.z
		torque += dm*x*dv.y
		watts += dm*(u*dv.z+.5*dv.length_squared())
	return Vector3(force,torque,watts)


func _transition() -> void:
	var b := Bench.new()
	b.altitude = 0.
	b.throttle = .68
	b.incidence = 0.
	b.speed = 54.
	b.equilibrate()
	var field := Field.new()
	var point := Hub+Vector3(.69,0.,.12)
	var initial := b.f.rpm
	var largest_jump := 0.
	var crossing_count := 0
	var previous := Vector3.ZERO
	for ignition in [false,true]:
		b.ignition = ignition
		var thrust_tick := -1
		var torque_tick := -1
		var last_t := b.thrust
		var last_q := b.f._aero.blade_torque
		var valid := true
		for i in 480:
			b.step(1./120.)
			field.configure(b)
			var t := b.thrust
			var q := b.f._aero.blade_torque
			if signf(last_t)!=signf(t): thrust_tick = i
			if signf(last_q)!=signf(q): torque_tick = i
			if signf(t)!=signf(q): crossing_count += 1
			last_t = t
			last_q = q
			if not field.propeller:
				valid = false
				continue
			var dv := field.propeller.velocity(point)
			if not (dv.is_finite() and signf(dv.z)==signf(t) and signf(dv.y)==-signf(q)):
				valid = false
			if previous!=Vector3.ZERO: largest_jump = maxf(largest_jump,dv.distance_to(previous))
			previous = dv
		check(valid,"sentido da esteira e do giro ao cortar e religar")
		check(thrust_tick>=0 and torque_tick>=0 and ignition==(thrust_tick>torque_tick),"ordem da inversão das pás")
		check(ignition==b.f.engine_running and ignition==(b.thrust>0.),"recuperação do eixo")
		print("CICLO on=%s n=%.2f troca_T=%d troca_Q=%d" % [ignition,b.f.rpm,thrust_tick+1,torque_tick+1])
	check(crossing_count>5,"durante o transiente o torque pode alimentar uma hélice que ainda freia o avião")
	check(largest_jump<.55 and absf(initial-b.f.rpm)<10.,"continuidade entre passos e retomada da rotação")
	print("TRANSIENTE sinais_diferentes=%d maior_passo=%.5f m/s" % [crossing_count,largest_jump])


func _reverse() -> void:
	var b := Bench.new()
	b.incidence = 0.
	b.altitude = 0.
	b.azimuth = PI
	var field := Field.new()
	var idle := Field.new()
	for diameter in [1.68,1.9304,2.12]:
		b.f.rotor.configure(134226.,diameter,1.45)
		var r := .5*b.f.rotor.diameter
		for speed in [0.,.01,21.,54.,92.]:
			b.speed = speed
			b.ignition = false
			b.equilibrate()
			field.configure(b)
			idle.configure(b)
			idle.jets.clear()
			idle.propeller = null
			if speed==0.:
				check(not field.propeller and b.induced==0.,"motor e ar parados")
			else:
				check(b.f.rpm==0. and b.thrust>0. and b.induced>0. and b.induced<speed,"freio de cauda")
				var actual := _integrate(field,idle,r,-2.*r,-speed,b.rho)
				var q := b.f._aero.blade_torque
				check(absf(actual.x-b.thrust)<.0002*maxf(1.,b.thrust),"força do freio com fluxo contrário")
				check(absf(actual.y+q)<.0002*maxf(1.,q) and actual.z<0.,"torque e perdas do disco parado")
			for tilt in [0.,.5*PI,PI*.5+.000001,PI*.5-.000001,2.,PI]:
				b.azimuth = tilt
				b.ignition = true
				b.equilibrate()
				field.configure(b)
				# A 92 m/s de frente e 66% de manete o avanço é
				# excessivo para as pás, mesmo com o motor entregando trabalho.
				var expected := -1. if tilt==0. and speed==92. else 1.
				var valid := b.f.engine_running and signf(b.induced)==expected and signf(b.thrust)==expected
				for z in range(-30,31):
					var at := Hub+Vector3(.56*r,.08*r,r*.1*z)
					var v := field.velocity(at)
					if not v.is_finite() or v.length()>210.: valid = false
				check(valid,"esteira D=%.2f v=%.3f ang=%.5f n=%.1f T=%.1f Δv=%.1f" % [diameter,speed,tilt,b.f.rpm,b.thrust,b.induced])
