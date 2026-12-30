# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Os ensaios usam pasta temporária própria. Não abrir os três espaços pessoais.
const Save := preload("res://play/lab_conditions.gd")
const Lab := preload("res://sim/tunnel.gd")
const MeshBalance := preload("res://sim/mesh_aero.gd")
const DT := 1./120.
var folder := ""
var checks := 0
var failures := 0
var pairs := 0


func _check(ok: bool, key: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures<=20: printerr("FAIL ",key)
	return ok


func _init() -> void:
	folder = "res://../.cache/condicoes/%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	for i in Save.SLOTS: _check(Save.info(folder,i).is_empty(),"posição livre")
	for preset in 6:
		var b := Lab.new()
		b.preset(preset)
		_compare(b,"condição "+str(preset))
	_test_gas()
	_test_jets()
	_test_engine()
	_test_mesh()
	_test_slots()
	_test_flight()
	print("LAB_CONDITIONS checks=%d pairs=%d failures=%d" % [checks,pairs,failures])
	quit(1 if failures else 0)


func _compare(b: Lab, label: String, duration := 12, target: Lab = null, model_id := 0) -> void:
	var reference := b.snapshot()
	var kind := 2 if target else 0
	if not target:
		target = Lab.new()
		target.preset(5)
		target.rupture_line()
		for i in 65: target.step(DT)
	var d := Save.capture(b,kind,model_id,"modelo local")
	var index := pairs%Save.SLOTS
	pairs += 1
	if not _check(Save.valid(d),label+" validar"): return
	var result := Save.save(folder,index,d)
	if not _check(result.is_empty(),label+" gravar "+result): return
	_check(reference==b.snapshot(),label+" gravar sem mover")
	var info := Save.info(folder,index)
	_check(info.error.is_empty() and not info.label.is_empty() and info.external==(kind==2),label+" identificar")
	var restored := Save.load_slot(folder,index)
	if not _check(restored==d,label+" reler sem perdas"): return
	result = Save.restore(target,restored,kind,model_id)
	if not _check(result.is_empty(),label+" restaurar "+result): return
	for i in duration+1:
		var a := b.snapshot()
		var z := target.snapshot()
		if not _check(a==z,label+" passo "+str(i)):
			for key in a:
				if a[key]!=z[key]: print("DIF ",label," ",i," ",key," ",a[key]," ",z[key])
			break
		_check(b.f.ignition_s==target.f.ignition_s and b.interlock==target.interlock and b.f.battery==target.f.battery and
			b.f.prop_angle==target.f.prop_angle and b.f.line_source==target.f.line_source,label+" estado interno")
		if i<duration:
			b.step(DT)
			target.step(DT)


func _test_gas() -> void:
	for mode in [Lab.ISA,Lab.PT,Lab.RT,Lab.PR]:
		var b := Lab.new()
		b.preset(5)
		b.gas_mode = mode
		b.speed = 95.
		b.period = .68
		b.gust = 17.
		b.incidence = deg_to_rad(-24.5)
		b.azimuth = deg_to_rad(65.)
		b.pressure = 89567.2
		b.rho = 1.182
		b.temperature = 259.1
		b.altitude = 6354.
		b.gravity = 4.6
		b.aileron = -.26
		b.elevator = .375
		b.rudder = -.723
		b.flap_angle = deg_to_rad(22.)
		b.bore_center += Vector3(.07,0.,-.03)
		b.set_hole(.038)
		b.set_load(81.,150.,Vector3(-.6,.32,1.7))
		b.f.rotor.configure(150000.,1.87,.89)
		b.equilibrate()
		for i in 59: b.step(DT)
		_compare(b,"atmosfera "+str(mode),90)


func _test_jets() -> void:
	for drive in [Lab.BARE,Lab.SINGLE_JET,Lab.TWIN_JET]:
		var b := Lab.new()
		b.preset(4)
		b.set_drive(drive)
		b.throttle = .61
		b.throttle_r = .92
		b.jet_span = 2.65
		for i in b.jets.size():
			var jet := b.jets[i]
			jet.response_s = [.35,5.][i]
			jet.turbine_limit_k = [960.,1520.][i]
			jet.area_m2 = [.003,.018][i]
			jet.offset = Vector3(.1,-.05,.31)*(2*i-1)
			jet.pressure_ratio = [1.8,10.][i]
			jet.aim(deg_to_rad(20.),deg_to_rad(-30.+i*60.))
		for i in 100: b.step(DT)
		b.ignition = false
		for i in 8: b.step(DT)
		if not b.jets.is_empty(): _check(b.jets[0].fuel_valve>0. and b.jets[0].fuel_valve<1.,"válvula em trânsito")
		_compare(b,"instalação "+str(drive),120)


func _test_engine() -> void:
	var b := Lab.new()
	b.rupture_line()
	for i in 31: b.step(DT)
	_check(b.f.ignition_s>0. and b.f.fire==0.,"incubação")
	_compare(b,"antes da chama",20)
	_check(b.f.fire>0.,"acendeu")
	b.valve = false
	_compare(b,"comando de corte",90)
	_compare(b,"fogo residual",400)
	_check(b.f.fire==0.,"apagou")
	b.service()
	b.rupture_line()
	for i in 480: b.step(DT)
	b.valve = false
	for i in 96: b.step(DT)
	_check(b.f.fire>0. and b.f.EngineBay.active_fraction(b.f)==0.,"dissipação após o corte")
	b.valve = true
	b.equilibrate()
	_check(absf(b.f.power-b.throttle*(1.-b.f.damage.engine))<.000001,"fumaça sem penalidade de potência")
	b.service(true)
	b.ignition = false
	b.speed = 0.
	b.equilibrate()
	b.ignition = true
	for i in 25: b.step(DT)
	_compare(b,"partida",200)
	b.preset(1)
	b.rupture_line()
	for i in 6000:
		if b.interlock: break
		b.step(DT)
	_check(b.interlock,"proteção do suporte")
	_compare(b,"motor avariado",120)


func _plate(scale: float) -> MeshBalance:
	var m := MeshBalance.new()
	var points := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT*scale,Vector3.UP])
	_check(m.configure(points),"placa")
	return m


func _test_mesh() -> void:
	var b := Lab.new()
	var target := Lab.new()
	var original := _plate(2.)
	var copy := _plate(2.)
	var other := _plate(1.95)
	_check(original.geometry_id==copy.geometry_id and copy.geometry_id!=other.geometry_id,"identidade da malha")
	b.mount(original,83.,Vector3(.1,-.07,0.),2.)
	target.mount(copy,5.,Vector3.ZERO,2.)
	b.set_drive(Lab.TWIN_JET)
	b.mass = 89.
	b.cg = Vector3(-.31,.16,.21)
	b.ref_area = 1.4
	b.ref_length = .8
	b.altitude = 285.
	b.throttle = .17
	for i in 68: b.step(DT)
	var record := Save.capture(b,2,original.geometry_id,"painel")
	var initial := target.snapshot()
	_check(Save.restore(target,record,2,other.geometry_id)==Save.WRONG_MODEL and initial==target.snapshot(),"malha diferente")
	_compare(b,"placa com turbinas",100,target,original.geometry_id)


func _test_slots() -> void:
	var b := Lab.new()
	b.preset(5)
	var d := Save.capture(b)
	var init := b.snapshot()
	for index in [-1,3]:
		_check(not Save.save(folder,index,d).is_empty() and Save.load_slot(folder,index).is_empty(),"limites")
	for key in ["speed","incidence","gravity","ref_area","drive","gas_mode","payload_arm","cg"]:
		var invalid := d.duplicate(true)
		invalid.values[key] = NAN
		_check(not Save.valid(invalid),"valor inválido "+key)
		_check(Save.restore(b,invalid)==Save.INVALID and init==b.snapshot(),"recusa sem mover")
	for index in 3:
		var original := Save.load_slot(folder,index)
		_check(not Save.save(folder,index,{}).is_empty() and original==Save.load_slot(folder,index),"proteger ao falhar")
		_check(Save.save(folder,index,d).is_empty(),"substituir")
		_check(Save.load_slot(folder,index)==d,"troca confirmada")
		var path := Save.path_for(folder,index)
		var file := FileAccess.open(path,FileAccess.WRITE)
		if not _check(file!=null,"arquivo de teste"): return
		file.store_32(Save.MAGIC)
		if index>0:
			file.store_32(1)
			file.store_buffer(var_to_bytes(d))
		if index==2:
			var large := PackedByteArray()
			large.resize(Save.MAX_BYTES)
			file.store_buffer(large)
		file.close()
		_check(Save.load_slot(folder,index).is_empty() and Save.info(folder,index).error==Save.INVALID,"truncado, soma ou tamanho")


func _test_flight() -> void:
	var b := Lab.new()
	var source := Lab.new()
	source.preset(5)
	for i in 601: source.step(DT)
	source.rupture_line()
	for i in 31: source.step(DT)
	var original := source.snapshot()
	_check(source.f.ignition_s>0. and source.f.fire==0.,"cópia um instante antes da ignição")
	_check(b.sample_flight(source.f),"condição de origem")
	_check(b.f.ignition_s==source.f.ignition_s and b.f.film_kg==source.f.film_kg,"película e aquecimento")
	_check(b.carried_line and b.rupture_s==0. and b.motor_origin_s==source.f.time_s,"sem inventar data da ruptura")
	_compare(b,"ruptura antes do ensaio",30)
	_check(b.f.fire>0. and b.flame_s>0. and b.flame_s<.12,"retomar ignição, sem repetir a espera")
	_check(source.snapshot()==original and source.f.fire==0.,"não alterar voo de origem")
	b.sample_flight(source.f)
	b.valve = false
	for i in 120: b.step(DT)
	_check(b.f.fire==0. and b.flame_s<0. and b.f.line_flow_lps==0.,"corte antes da chama")
	for i in 250: source.step(DT)
	original = source.snapshot()
	_check(b.sample_flight(source.f) and b.f.fire==source.f.fire and b.f.fire>0.,"amostra com incêndio")
	_check(b.carried_line and b.flame_s==0. and b.f.damage.engine==source.f.damage.engine,"chama anterior e dano")
	b.valve = false
	_compare(b,"chama trazida do voo",540)
	_check(b.f.fire==0. and b.extinguished_s>0. and b.f.line_flow_lps==0.,"corte posterior e extinção")
	_check(source.snapshot()==original and source.f.fire>0.,"fogo original conservado")
	b.service(true)
	_check(b.f.fire==0. and not b.carried_line and b.motor_origin_s<0. and b.f.line_source==&"","troca apaga histórico")
	for key in Lab.MOTOR_FAULTS:
		source.preset(1)
		source.f.damage.engine = .15
		source.f.damage.prop = .08
		source.f.fail(key)
		for i in 190: source.step(DT)
		_check(b.sample_flight(source.f) and b.f.failures.has(key) and b.has_motor_fault(),"defeito "+str(key))
		_check(b.f.battery==source.f.battery and b.f.volts==source.f.volts,"estado elétrico")
		_check(b.prop_damage==.08 and b.f.damage.engine==.15,"avaria mecânica copiada")
		var polar := preload("res://sim/tunnel_scan.gd").new()
		polar.begin(b)
		polar.advance(2)
		_check(polar.probe.motor_faults==b.motor_faults and polar.probe.prop_damage==.08,"polar com defeito")
		_check(not polar.trim(b),"bloqueio de compensação ótima em motor com avaria")
		for i in 55:
			b.step(DT)
			source.step(DT)
			_check(absf(b.f.power-source.f.power)<1.e-8 and absf(b.f.rpm-source.f.rpm)<.001,"continuidade do eixo "+str(key))
		_compare(b,"motor do voo "+str(key),120)
		b.equilibrate()
		if key in [&"engine",&"pump"]:
			_check(not b.f.engine_running and b.f.power==0.,"equilíbrio não reinicia com falha")
		if key==&"pump":
			b.pump = true
			b.equilibrate()
			_check(b.f.engine_running and b.f.power>0.,"bomba de reserva")
		b.service()
		_check(not b.has_motor_fault() and b.f.engine_running,"reparo "+str(key))
	for key in [&"prop",&"engine"]:
		source.preset(1)
		source.f.detached[key] = true
		_check(b.sample_flight(source.f) and b.drive==Lab.BARE and b.thrust==0.,"sem propulsor solto "+str(key))
		_compare(b,"sem propulsor "+str(key),30)
