extends SceneTree
## Byte-for-byte comparison across mechanical failures, emergency actions,
## structural flex and ground contact. Also exercise the cyclic buffer and a fork.

const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Recorder = preload("res://play/recorder.gd")
var fail := 0
var checks := 0
var region := Sortie.Region.new()
var s := Sortie.new(region)
var pilot := Pilot.new()
var box := Recorder.new()
var worst := 0


func _init() -> void:
	run.call_deferred()


func check(value: bool,label: String) -> void:
	if not value:
		fail += 1
		if fail<10: printerr("FAIL ", label)
	checks += 1


func sample() -> PackedByteArray:
	var f := s.f
	return var_to_bytes([s.elapsed,s.maximum_agl,s.distance_m,s.final_state,s.events,s.first_event,
		s.env.weather,s.rng.state,s.scheduled,s.cases.next_event,f.position,f.velocity,f.basis,f.omega,
		f.fuel_l,f.rpm,f.ias_kt,f.battery,f.volts,f.power,f.pump,f.ignition,f.pitot_heat,
		f.flex,f._structure.previous,f.frame_flex,f._frame.previous,
		f.damage,f.detached,f.fire,f.compression,
		f.aileron,f.elevator,f.flap_target,f.failures,f.crashed,f.touchdown_fpm,
		f.in_water,f.ditch_entry,f.ditch_time,f.ditch_speed,
		f._structure.left.wear,f._contacts._wheel_loaded,f._contacts.scrape_j])


func run() -> void:
	for id in [5,8,-1,0,9]:
		s.origin = 1
		s.custom_height = 2100.
		s.custom_failure = 6
		s.custom_delay = 7.
		s.random_failures = true
		if id == -1: s.cases.select(1)
		s.begin(id)
		if id == 9:
			s.f.reset(Vector3(28.,9.,384.),112.,0.,2480.,0)
		pilot.reset(s.f)
		box.begin(s,pilot.command)
		check(box.contact_ticks().is_empty(),"limpar contatos do voo anterior")
		check(box._frame._fields[4].size()>56,"model fields")
		for field in [&"ditch_entry", &"ditch_time", &"ditch_speed"]:
			check(field in box._frame._fields[4],"record water contact %s" % field)
		var refs := {}
		var ticks := 15892 if id==0 else (7716 if id==-1 else 2751)
		for k in ticks:
			if id==0 and k in [2580,5050,6502]:
				var name: StringName = {2580:&"pitot",5050:&"flaps",6502:&"storm"}[k]
				box.manual(name)
				s.trigger(name)
			if id==8 and k==630: pilot.command.roll = .92
			pilot.command.pitch = .0521*sin(float(k)*.01064)
			pilot.command.pitot_heat = k>2983
			s.step(Recorder.DT,pilot.command)
			var before := Time.get_ticks_usec()
			box.record(pilot.command)
			worst = maxi(worst, Time.get_ticks_usec()-before)
			if k%137==11 or k%120==119 or k+1==ticks or k in [599,600,601,628,629,630,658,659,660]:
				refs[k+1] = sample()
			if box.end < k+1: break
		var live := sample()
		if id==0: check(box.start > 0,"rotating buffer")
		check(box._checkpoints.size()==1+(box.end-box.start)/30,"four checkpoints per second")
		check(box.marks.size()==1+(box.end-box.start)/120,"one graph mark per second")
		for t in range(box.start, box.end+1, 30):
			check(box._checkpoints.has(t),"no stale gap at %d" % t)
		box.open()
		if id==0:
			# A análise recebe memória própria, inclusive nas duas pontas da volta.
			var cut := box.command_slice(Recorder.RING-1,Recorder.RING+1)
			check(cut.size()==2*Recorder.CHANNELS,"duas amostras na volta")
			if cut.size()==2*Recorder.CHANNELS:
				var left := box._read(Recorder.RING-1)
				var right := box._read(Recorder.RING)
				check(cut[0]==left.pitch and cut[Recorder.CHANNELS]==right.pitch,"ordem dos comandos")
				cut.fill(9.)
				check(box._read(Recorder.RING-1)==left and box._read(Recorder.RING)==right,"cópia independente")
			check(box.command_slice(box.start-2,box.start).is_empty() and
				box.command_slice(box.end-1,box.end+1).is_empty(),"não ler comandos descartados ou futuros")
			# Falhas manuais, estado entre marcos e passagem pela borda física do anel.
			_interval(box.start+9,6590)
			_interval(box.end-1,Recorder.RING-11)
		var times := refs.keys()
		times.reverse()
		for t in times:
			if t<box.start or t>box.end: continue
			box.seek(t)
			check(sample()==refs[t],"seek %d tick %d" % [id,t])
		box.seek(box.start)
		check(box.tick==box.start,"earliest seek")
		box.playing = true
		box.rate = 1
		box.advance(1.)
		check(box.tick==box.start+60,"half speed")
		box.rate = 3
		box.advance(130.)
		check(not box.playing and box.tick==box.end,"stop")
		if refs.has(box.end): check(sample()==refs[box.end],"end %d" % id)
		box.exit()
		check(sample()==live,"exit restores flight")
		if id == 0:
			# Branch from an offset inside the oldest surviving quarter second.
			box.open()
			box.seek(box.start + 17)
			var branch := box.take_over()
			check(box._checkpoints.size()==1 and box.marks.size()==1,"clear discarded future")
			var boundary := box.end
			for i in 163:
				branch.pitch = -.027
				s.step(Recorder.DT,branch)
				box.record(branch)
			var new_live := sample()
			box.open()
			box.seek(boundary)
			_interval(boundary+3,box.end)
			box.seek(box.end)
			check(sample()==new_live,"rotated branch at fractional second")
			box.exit()
		if id==8:
			var hits := box.contact_ticks()
			check(hits==PackedInt32Array([601]) and box.context_at(601)=="Asa esquerda  ·  ave",
				"uma marca no passo da colisão mesmo após rever o voo")
			hits.fill(-1)
			check(box.context_tick(600)==-1 and box.context_tick(781)==601 and box.context_tick(782)==-1,
				"cópia independente e contexto até 1,5 segundo após o contato")
			box.open()
			box.seek(521)
			var cmd := box.take_over()
			check(box.practice and box.end==521 and s.events.is_empty(),"branch")
			check(box.contact_ticks().is_empty() and box.context_at(601).is_empty(),"apagar colisão futura")
			for k in 130:
				s.step(Recorder.DT,cmd)
				box.record(cmd)
			check(s.f.damage.wing_l>=.31 and s.events.size()==1,"repeat strike")
			check(box.contact_ticks()==PackedInt32Array([601]),"recriar a colisão na prática")
			var fork := sample()
			box.open()
			box.seek(651)
			check(sample()==fork,"replay new branch")
			box.exit()
			box.open(601)
			box.take_over()
			check(box.context_tick(601)==601 and box.context_tick(602)==-1,"preservar contato no corte")
	_contact_priority()
	_water_replay()
	_speed_change()
	print("RECORDER checks=",checks," failures=",fail," worst_us=",worst)
	quit(1 if fail else 0)


func _contact_priority() -> void:
	var index := Recorder.ContactTrace.new()
	var events: Array[Dictionary] = [
		s.f._event(&"damage",&"wing_l",Vector3.ZERO,.119,&"tree"),
		s.f._event(&"detach",&"wing_r",Vector3.ZERO,1.,&"unknown"),
		s.f._event(&"crash",&"unknown",Vector3.ZERO,1.,&"water")]
	index.add(1,events)
	check(index.ticks.is_empty(),"ignorar dano leve, peça ou origem desconhecida")
	events.append(s.f._event(&"touchdown",&"gear_l",Vector3.ZERO,1.,&"paved"))
	index.add(2,events)
	events.append(s.f._event(&"damage",&"wing_r",Vector3.ZERO,.12,&"tree"))
	index.add(3,events)
	events.append(s.f._event(&"crash",&"fuselage",Vector3.ZERO,1.,&"water"))
	index.add(4,events)
	events.append(s.f._event(&"detach",&"tail",Vector3.ZERO,.01,&"overload"))
	index.add(5,events)
	check(index.ticks==PackedInt32Array([2,3,4,5]) and index.label(0)=="Trem esquerdo  ·  pavimento"
		and index.label(1)=="Asa direita  ·  árvore" and index.label(2)=="Fuselagem  ·  água"
		and index.label(3)=="Cauda  ·  sobrecarga","prioridade de contato em cada passo")
	check(index.label(-1).is_empty() and index.label(4).is_empty(),"sem contato fora do índice")


func _interval(a: int,b: int) -> void:
	const Study := preload("res://play/force_interval.gd")
	var study := Study.new()
	box.seek(a)
	var reference := s.f.cg_velocity()
	box.seek(b)
	var goal := s.f.cg_velocity()
	check(study.launch(box,a,reference),"preparar trecho no anel")
	box.seek(box.start+2)
	var live := sample()
	study.poll(true)
	check(study.view.phase=="ready","reproduzir o intervalo %d–%d  %s"%[a,b,study.error])
	check(live==sample() and box.tick==box.start+2,"o cursor independe da análise")
	check(study.rows.size()==(absi(a-b)+1)*Study.WIDTH,"extremos do anel")
	var horizontal := signf(b-a)*(Study._horizontal(goal)-Study._horizontal(reference))
	check(study.total==horizontal,"mesma variação no anel")


func _water_replay() -> void:
	s.custom_failure = -1
	s.random_failures = false
	s.begin(0)
	s.f.reset(Vector3(-1280., region.WATER + 4., 1024.), 64., 0., 450.)
	pilot.reset(s.f)
	pilot.command.throttle = 0.
	box.begin(s, pilot.command)
	var entry_step := -1
	var entry := PackedByteArray()
	for i in 360:
		s.step(Recorder.DT, pilot.command)
		box.record(pilot.command)
		if s.f.in_water and entry_step < 0:
			entry_step = box.end
			entry = sample()
	check(entry_step > 0 and s.f.ditch_time > 0. and s.f.ditch_speed.length() > 1., "river entry")
	if entry_step < 1: return
	check(box.context_tick(entry_step)==entry_step and box.context_at(entry_step)=="Fuselagem  ·  água",
		"marcar a primeira entrada na água")
	var floating := sample()
	box.open()
	box.seek(entry_step - 1)
	check(not s.f.in_water and s.f.ditch_time < 0. and s.f.ditch_entry == Vector3.ZERO \
			and s.f.ditch_speed == Vector3.ZERO, "seek before river entry")
	box.seek(entry_step)
	check(sample() == entry, "seek to first river contact")
	box.seek(box.end)
	check(sample() == floating, "seek after river contact")
	_interval(entry_step-1,box.end)
	box.exit()
	check(sample() == floating, "restore floating state")


func _speed_change() -> void:
	var delta := preload("res://play/trajectory_delta.gd").new()
	# Mesma rapidez, trajetória vertical. Mesmo módulo após inverter a proa.
	delta.pin(0,Vector3(30.,0.,-40.))
	delta.measure(330,Vector3(0.,-50.,0.))
	check(delta.horizontal==-50. and delta.by_speed==0. and delta.by_slope==-50.,"mergulho sem frear")
	delta.measure(800,Vector3(-30.,0.,40.))
	check(delta.horizontal==0. and delta.by_slope==0. and delta.by_speed==0.,"mesma horizontal em rumo oposto")
	delta.measure(10,Vector3.ZERO)
	check(delta.by_slope==0. and delta.by_speed==-50.,"parada")
	delta.pin(500,Vector3(0.,-60.,-80.))
	delta.measure(10,Vector3(0.,0.,-50.))
	check(absf(delta.by_speed-45.)<1.e-10 and absf(delta.by_slope+15.)<1.e-10,"mistura e ordem")
	var worst_error := 0.
	for i in 121:
		var a := Vector3(17.*sin(i*.2),.04*i-50.,-i*.01)
		var b := Vector3(-17.*cos(i*.2),182.-.03*i,-i*.02)
		delta.pin(i,a)
		delta.measure(404,b)
		var total := delta.horizontal
		var speed := delta.by_speed
		var slope := delta.by_slope
		delta.pin(404,b)
		delta.measure(i,a)
		check(total==delta.horizontal and speed==delta.by_speed and slope==delta.by_slope,"medição simétrica")
		worst_error = maxf(worst_error,absf(total-speed-slope))
	check(worst_error<1.e-10,"soma das parcelas")
	# Registrar um CG fora de O. A caixa-preta e o HUD usam o mesmo ponto.
	s.begin(3)
	check(s.f.set_payload(135.,Vector3(.30,.06,.72)),"carga adicional")
	s.f.reset(Vector3(0.,1600.,0.),85.)
	s.f.omega = Vector3(.4,.25,1.2)
	pilot.reset(s.f)
	box.begin(s,pilot.command)
	var expected := PackedVector3Array()
	for i in 241:
		if i>0:
			s.step(Recorder.DT,pilot.command)
			box.record(pilot.command)
		if i%Recorder.SNAPSHOT_STRIDE==0:
			var v := s.f.cg_velocity()
			expected.append(Vector3(i*Recorder.DT,Vector2(v.x,v.z).length(),v.y))
	var state := sample()
	var curve := box.velocity_history()
	check(curve==expected and state==sample(),"mesma velocidade do CG sem reposicionar")
	check(curve[0].z!=0. and s.f.cg_local!=Vector3.ZERO,"CG deslocado em rotação")
	print("TRAJETÓRIA    erro máximo das parcelas em m/s    ",String.num(worst_error,16))
