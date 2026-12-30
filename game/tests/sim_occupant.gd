# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Casos de referência do boneco. A instrumentação não deve escolher
## automaticamente o desfecho a partir da condição da aeronave.
const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const O := Flight.Occupant
const G := Flight.Air.G
const DT := 1./120.
var checks := 0
var failures := 0


func _init() -> void:
	_inertial()
	_rotation()
	_duration()
	_atmosphere()
	_events()
	_impact()
	_repeated_impact()
	_heat()
	print("OCCUPANT checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))


func check(ok: bool, msg: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<=12: printerr("FAIL ",msg)


func _sample(f: Flight,accel: Vector3) -> void:
	f.time_s += DT
	f.velocity += DT*(Vector3.DOWN*f.gravity+f.basis*(G*accel))
	f.occupant.advance(f,DT,0.)


func _inertial() -> void:
	var f := Flight.new(Env.new())
	var o := f.occupant
	for gravity in [.5,1.62,G,25.]:
		f.configure_air({"g":gravity,"p":101325.,"t":293.15,"h":750.})
		f.reset(Vector3.ZERO)
		for i in 120: _sample(f,Vector3.UP*gravity/G)
		for j in O.COUNT:
			check(o.acceleration(j).distance_to(Vector3.UP*gravity/G)<1.e-5,"aceleração de apoio")
		check(absf(o.neck_force_n.y-4.5*gravity)<.001,"carga da cabeça no apoio")
		for i in 120: _sample(f,Vector3.ZERO)
		for j in O.COUNT: check(o.acceleration(j).length()<.0002,"queda livre sem carga")
		f.crashed = true
		_sample(f,Vector3.ZERO)
		check(o.state==O.State.WELL,"avaria da célula não determina o estado do piloto")


func _rotation() -> void:
	var f := Flight.new(Env.new())
	f.reset(Vector3.ZERO)
	var o := f.occupant
	f.velocity = Vector3.ZERO
	f.omega = Vector3(0.,4.,0.)
	o.reset(f)
	for i in 120:
		# Ângulo prescrito absoluto. Acumular rotações de precisão simples
		# aqui introduziria escala e aceleraria indevidamente o ensaio.
		f.basis = Basis(Vector3.UP,f.omega.y*DT*(i+1))
		_sample(f,Vector3.UP)
	for i in O.COUNT:
		var r: Vector3 = O.AT[i]
		var a := f.omega.cross(r)
		var expect := Vector3.UP+(a-Basis(Vector3.UP,-4.*DT)*a)/(G*DT)
		check(o.acceleration(i).distance_to(expect)<.00002,"posição radial do acelerômetro %d" % i)
	check(absf(o.acceleration(O.LEFT).length()-o.acceleration(O.RIGHT).length())>.02,"diferença entre os pés")
	check(o.neck_moment_nm>.1 and o.neck_peak_n>=o.neck_force_n.length()-.0001,"momento estimado no pescoço")


func _duration() -> void:
	var f := Flight.new(Env.new())
	var o := f.occupant
	for axis in [6.,-5.]:
		f.reset(Vector3.ZERO)
		for tick in 120: _sample(f,Vector3.UP*axis)
		check(o.blackout_count==0,"pico transitório sem perda de consciência")
		for tick in 1200: _sample(f,Vector3.UP*axis)
		check(o.state==O.State.UNCONSCIOUS and o.cause==O.Cause.LOAD and o.blackout_count==1,"carga sustentada")
		var at := o.first_loss_s
		for tick in 1500: _sample(f,Vector3.UP)
		check(o.state==O.State.WELL and o.first_loss_s==at and o.blackout_s>7.,"recuperação com histórico")
		check(o.history.size()==3 and int(o.history[-1].y)==O.Event.AWAKE,"cronologia da carga")
		check(absf(o.blackout_s-(o.history[-1].x-at))<.00001,"intervalo exato entre desmaio e recuperação")
		print("SEAT axial=%.1f onset=%.3f blackout=%.3f" % [axis,o.first_loss_s,o.blackout_s])
	f.reset(Vector3.ZERO)
	check(o.blackout_count==0 and o.history.is_empty() and o.first_loss_s<0.,"novo voo")


func _atmosphere() -> void:
	var f := Flight.new(Env.new())
	var o := f.occupant
	var p := {"g":G,"p":12000.,"t":288.15,"h":750.}
	f.configure_air(p)
	f.reset(Vector3.ZERO)
	for tick in 120*15: f.step(DT,{})
	check(o.state==O.State.UNCONSCIOUS and o.cause==O.Cause.OXYGEN,"hipóxia sem fumaça")
	check(o.first_loss_s>10. and o.first_loss_s<11. and o.smoke_mg_m3==0.,"tempo de exposição")
	check(absf(o.oxygen_pa-o.cabin_pa*O.AIR_O2)<.001,"pressão parcial")
	f.configure_air({})
	for tick in 120*18: f.step(DT,{})
	check(o.state==O.State.WELL and o.min_oxygen_pa<2600. and o.oxygen_pa>18000.,"retorno do O₂")
	f.configure_air(p)
	f.reset(Vector3.ZERO)
	for tick in 120*160: _sample(f,Vector3.UP)
	check(o.state==O.State.DEAD and o.death_s>150. and o.cause==O.Cause.OXYGEN,"privação prolongada")
	f.configure_air({})
	var history := o.history.duplicate()
	for tick in 1200: _sample(f,Vector3.UP)
	check(o.state==O.State.DEAD and o.history==history,"morte irreversível durante o mesmo voo")
	f.reset(Vector3.ZERO)
	f.in_water = true
	f.position.y = -.1
	f.env.kind = &"water"
	for tick in 120: _sample(f,Vector3.UP)
	check(o.immersion==0. and o.oxygen_pa>0.,"amerissagem com rosto exposto")
	f.position.y = -.8
	for tick in 1400: _sample(f,Vector3.UP)
	check(o.state==O.State.UNCONSCIOUS and o.cause==O.Cause.SUBMERGED and o.oxygen_pa==0.,"rosto abaixo da superfície")


func _events() -> void:
	var o := O.new()
	for i in 80: o._event(i,O.Event.LOST,O.Cause.LOAD)
	check(o.history.size()==O.MAX_EVENTS and o.history[0].x==0. and o.history[-1].x==79.,"histórico limitado")
	check(O.valid_field(&"history",o.history),"validar eventos")
	for key in [&"state",&"cause",&"burn_mask"]:
		check(not O.valid_field(key,-1) and not O.valid_field(key,99999),"rejeitar índice inválido")
	check(not O.valid_field(&"deprivation",NAN) and not O.valid_field(&"sensors",PackedVector4Array()),"rejeitar canais inválidos")


func _impact() -> void:
	for sink in [1.,12.,17.,21.,28.,45.,70.]:
		var f := Flight.new(Env.new())
		f.reset(Vector3.UP*1.35,80.)
		f.velocity = Vector3(0.,-sink,-29.)
		f.basis = Basis.IDENTITY
		f._read_state()
		var o := f.occupant
		o.reset(f)
		for i in 360: f.step(DT,{"assisted":false,"throttle":0.})
		if sink<=12.: check(o.state==O.State.WELL,"toque sem lesão no modelo")
		elif sink>=45.: check(o.state==O.State.DEAD and o.cause==O.Cause.IMPACT,"impacto severo")
		else: check(f.crashed and o.state in [O.State.INJURED,O.State.UNCONSCIOUS],"sobrevivência ao acidente")
		check(o.peaks[O.HEAD].y<1. and o.peaks[O.HEAD].x>1. and o.head_index>0.,"hora e intensidade do pico")
		check(o.peak_smoke==0. and o.burn_mask==0.,"impacto sem queimadura espontânea")
		print("SEAT sink=%.1f peak=%.2f g head=%.3f chest=%.3f g %s" % [sink,o.peaks[0].x,o.head_index,o.chest_25,O.STATUS[o.state]])


func _repeated_impact() -> void:
	# Dois impulsos separados, o segundo menor que o primeiro, mas ainda
	# suficiente por si só para provocar uma nova perda de consciência.
	var f := Flight.new(Env.new())
	f.reset(Vector3.ZERO)
	var o := f.occupant
	_sample(f,Vector3.UP+Vector3.RIGHT*300.)
	for tick in 16*120: _sample(f,Vector3.UP)
	var first := o.first_loss_s
	var elapsed := o.blackout_s
	check(absf(elapsed-(o.history[-1].x-first))<.00001,"primeiro intervalo completo")
	var peak := o.trauma
	check(o.state==O.State.INJURED and first>0. and o.blackout_count==1,"recuperação após o primeiro impacto")
	_sample(f,Vector3.UP+Vector3.LEFT*240.)
	check(o.state==O.State.UNCONSCIOUS and o.cause==O.Cause.IMPACT and o.blackout_count==2,"segundo impacto após recuperação")
	check(o.blackout_s==elapsed,"segundo desmaio começa com duração zero")
	check(o.first_loss_s==first and o.last_loss_s>first+15. and o.trauma==peak,"máximo histórico separado do pulso atual")
	for tick in 16*120: _sample(f,Vector3.UP)
	check(o.state==O.State.INJURED and o.blackout_count==2 and o.history.size()==5,"o pico histórico não dispara novos eventos")
	check(absf(o.blackout_s-elapsed-(o.history[-1].x-o.last_loss_s))<.00001,"somar os dois intervalos")


func _heat() -> void:
	for cut in [3.,15.,90.]:
		var f := Flight.new(Env.new())
		f.reset(Vector3.UP*2100.,85.)
		f.fail(&"fire")
		var o := f.occupant
		for tick in 120*50:
			f.step(DT,{"fuel":f.time_s<cut})
			if tick==220: check(o.burn_mask==0 and o.state==O.State.WELL and o.heat_w_m2>0.,"fogo sem queimadura imediata")
		if cut==3.:
			check(o.burn_mask==0 and o.state==O.State.WELL and o.history.is_empty(),"isolamento precoce")
		elif cut==15.:
			check(o.burn_mask==0 and o.peak_smoke>25. and o.history.size()>0,"fumaça sem queimadura")
		else:
			check(o.burn_mask>0 and o.blackout_count==1 and o.peak_smoke>120.,"exposição prolongada ao incêndio")
			check(o.peaks[O.LEFT].z>o.peaks[O.HEAD].z and o.peaks[O.HEAD].z>o.peaks[O.HIP].z,"gradiente na cabine")
			check(o.state==O.State.DEAD and o.cause==O.Cause.HEAT,"causa térmica")
		print("SEAT cut=%.1f smoke=%.3f mg/m³ feet=%.3f C %s" % [cut,o.peak_smoke,o.peaks[O.LEFT].z-273.15,O.STATUS[o.state]])
