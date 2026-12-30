# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Repetir a dinâmica a partir de um estado isolado. Validar cada incremento
## contra o registro de voo e o fechamento independente dos vetores no mundo.
const Study := preload("res://play/force_interval.gd")
const Rec := Study.Rec
const Files := Study.Files
const Session := Study.Session
var checks := 0
var failures := 0
var folder := ""


func check(ok: bool,label: String) -> void:
	checks += 1
	if ok: return
	if failures<10: printerr("FAIL ",label)
	failures += 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args:
		quit(2)
		return
	folder = "res://../.cache/forcas-%d" % OS.get_process_id()
	for arg in args:
		if arg.begins_with("--out="): folder = arg.trim_prefix("--out=")
	var env := Session.Region.new()
	_vectors(env)
	_external(env,false)
	_external(env,true)
	var trees := preload("res://world/forest.gd").new()
	var scenery := preload("res://world/scenery.gd").new()
	scenery.build(env,null,trees)
	trees.build(env)
	var files := Files.new()
	var s := Session.new(env)
	var rec := Rec.new()
	var paired := "--paired" in args
	for id in [Files.Demo.DIVE,Files.Demo.LANDING,Files.Demo.SMOKE,Files.Demo.CRASH]:
		if id!=Files.Demo.DIVE and "--all" not in args and not paired: continue
		files.demo = id
		check(files.restore(Files.EXAMPLE,rec,s),"abrir a demonstração")
		if failures: break
		rec.open()
		if paired:
			# Pacote de ensaios. Ambos os arquivos começam e terminam
			# na mesma amostra, inclusive o instante inicial sem impulso.
			check(rec.trace.write_csv(rec.start,rec.end,folder),"iniciar gravação dos sensores")
			var record := _case(rec,rec.start,rec.end,true)
			rec.trace.drain()
			check(record and not rec.trace.path.is_empty(),"par completo de amostras")
			if record:
				print("PAR ",id," ",record.path.get_file()," ",rec.trace.path.get_file())
				for step in rec.contact_ticks():
					print("CONTATO ",id," ",step," ",rec.context_at(step))
			rec.exit()
			if failures: break
			continue
		match id:
			Files.Demo.DIVE:
				var dive := _case(rec,Files.DIVE_REFERENCE,Files.DIVE_MINIMUM,true)
				check(dive and dive.total< -22. and dive.total> -23.,"variação da manobra")
				if dive: check(absf(dive.other)<.001 and dive.support==0.,"sem contato no ar")
				_case(rec,2091,1097,false)
				var cancel := Study.new()
				check(not cancel.launch(rec,rec.tick,s.f.cg_velocity()),"instantes iguais")
				check(cancel.launch(rec,rec.end,Vector3.ZERO),"preparar cancelamento")
				cancel.cancel()
				check(cancel.poll(true),"cancelar com segurança")
				var invalid := Study.new()
				check(invalid.launch(rec,rec.tick-1,Vector3.ONE),"iniciar teste de divergência")
				invalid.poll(true)
				check(invalid.view.phase=="error" and not invalid.save(folder),"rejeitar instante incorreto")
			Files.Demo.LANDING:
				_case(rec,rec.start,rec.end,true)
			Files.Demo.SMOKE:
				_case(rec,rec.start,rec.end,true)
			Files.Demo.CRASH:
				_case(rec,rec.start,rec.end,true)
		rec.exit()
		if failures: break
	trees.free()
	scenery.free()
	print("INTERVAL checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))


func _vectors(env: Session.Region) -> void:
	# Casos de referência em eixos permutados. Cabeceio do motor diferente
	# do eixo da célula, força transversal com componente lateral.
	var f := Session.Flight.new(env)
	f.basis = Basis(Vector3.FORWARD,Vector3.UP,Vector3.RIGHT)
	f.air_local = Vector3(3.,0.,-4.)
	f._frame.active = true
	f._frame.thrust_axis = Vector3(0.,.6,-.8)
	f._aero.thrust = 100.
	f._aero.force = Vector3(10.,260.,-10.)
	f._contacts.force = Vector3(-23.,12.,0.)
	var m := Study.Meter.new()
	m.read(f)
	check(m.air.is_equal_approx(Vector3(-4.,0.,-3.)),"ar oblíquo no mundo")
	check(m.axial.is_equal_approx(Vector3(40.,0.,30.)),"força paralela ao ar relativo")
	check(m.normal.is_equal_approx(Vector3(30.,200.,-40.)),"força transversal")
	check(m.propulsion.is_equal_approx(Vector3(-80.,60.,0.)),"eixo inclinado da hélice")
	check(m.support==Vector3(0.,12.,23.),"apoios em eixos do mundo")
	f.air_local = Vector3.ZERO
	m.read(f)
	check(m.axial==Vector3.ZERO and m.normal.is_finite(),"vento relativo nulo")
	# Uma peça desprendida muda o centro observado. Girar ao redor de Y
	# gera velocidades opostas nos braços laterais sem acelerar a origem.
	f.omega = Vector3.UP*4.
	m.begin_release(f)
	f.cg_local = Vector3.RIGHT*.25
	m.end_release(f,0)
	check(m.centre_shift==Vector3.LEFT and m.released==1,"mudança de referência no primeiro desprendimento")
	m.begin_release(f)
	f.cg_local = Vector3.ZERO
	m.end_release(f,1)
	check(m.centre_shift==Vector3.ZERO and m.released==3,"duas separações no mesmo passo")
	# 480 N durante 1/120 s em 2 kg, fechando dois metros por segundo.
	# Os resultados abaixo não dependem do integrador ou da malha.
	for pair in [[-3.,-1.,-2.],[-1.,1.,0.],[0.,2.,2.]]:
		var sample := Study.new()
		sample.rows.resize(Study.WIDTH)
		sample._at = Study.FIRST_LOAD
		m = Study.Meter.new()
		m.mass = 2.
		m.propulsion = Vector3(480.,0.,0.)
		m.entry = Vector3(pair[0],0.,0.)
		m.before_kick = m.entry
		sample._sample(Vector3(pair[0],0.,0.),Vector3(pair[1],0.,0.),m)
		check(sample.prop==pair[2] and sample.other==0.,"mudança de sentido "+str(pair))
	var vertical := Study.new()
	vertical.rows.resize(Study.WIDTH)
	vertical._at = Study.FIRST_LOAD
	m = Study.Meter.new()
	m.mass = 2.
	m.gravity = 12.
	m.entry = Vector3.DOWN*3.
	m.before_kick = m.entry
	vertical._sample(Vector3.DOWN*3.,Vector3.DOWN*3.1,m)
	check(vertical.other==0. and vertical.rows[43]==0. and absf(vertical.rows[41])<.000001,
		"queda livre vertical sem arrasto")


func _external(env: Session.Region,meteor: bool) -> void:
	# Desprendimento antes de Flight.step. A ave provoca dano sem impulso
	# direto. Para a pedra, o momento que ela perde mede o impulso externo.
	var s := Session.new(env)
	s.cases.write_enabled = false
	s.origin = 1
	s.custom_height = 1400.
	s.custom_speed = 85.
	if meteor:
		s.free_air = {"p":30000.,"t":290.,"g":9.80665,"h":1550.}
		s.free_stone = {"mass":8.,"span_cm":0,"chord_cm":0}
	s.begin(0)
	var f := s.f
	var pilot := preload("res://play/pilot.gd").new()
	pilot.reset(f)
	pilot.command.assisted = false
	pilot.command.roll = 0. if meteor else .18
	var rec := Rec.new()
	rec.begin(s,pilot.command)
	var tick := 0
	var expected := Vector3.ZERO
	var shift := Vector3.ZERO
	for i in 210:
		var mass := f.mass
		var basis := f.basis
		var spin := f.omega
		var centre := f.cg_local
		if i==120 or (not meteor and i in [21,53,86]):
			var fault := &"meteor" if meteor else &"bird"
			rec.manual(fault)
			s.trigger(fault)
		s.step(Rec.DT,pilot.command)
		rec.record(pilot.command)
		if f.detached.wing_l:
			tick = i+1
			check(mass-f.mass>120.,"perda da asa com combustível")
			if meteor:
				expected = (s.meteor.strike_velocity-s.meteor.velocity)*(s.meteor.mass/mass)
				check(expected.length()>.20,"impulso da pedra")
			else:
				shift = basis*spin.cross(f.cg_local-centre)
			break
	check(tick>0,"ruptura entre passos")
	if tick==0: return
	s.step(Rec.DT,pilot.command)
	rec.record(pilot.command)
	rec.open()
	var job := _case(rec,tick-1,tick+1,false)
	rec.exit()
	if not job: return
	var row := job.rows.slice(Study.WIDTH,2*Study.WIDTH)
	var external := Vector3(row[49],row[50],row[51])
	var mapping := Vector3(row[61],row[62],row[63])
	var recoil := Vector3(row[65],row[66],row[67])
	check(int(row[73])==1<<Session.Flight.PARTS.find(&"wing_l"),"máscara no passo da ruptura")
	check(external.distance_to(expected)<.00002,"transferência de momento externo")
	check(mapping.length()>.10 and (meteor or mapping.distance_to(shift)<.00002),"troca do centro observado")
	check(recoil.length()<.00002,"reação desprezível na soltura entre passos")
	var next := job.rows.slice(2*Study.WIDTH)
	check(next[73]==0. and Vector3(next[49],next[50],next[51])==Vector3.ZERO
		and Vector3(next[61],next[62],next[63])==Vector3.ZERO,"zerar o medidor antes do passo seguinte")
	print("EXTERNAL meteor=",meteor," tick=",tick," dv=",external.length(),
		" cg=",mapping.length()," recoil=",recoil.length())


func _case(rec: Rec,a: int,b: int,save: bool) -> Study:
	var f := rec._s.f
	rec.seek(a)
	var mark := f.cg_velocity()
	rec.seek(b)
	var now := f.cg_velocity()
	var before := var_to_bytes(rec._frame.capture())
	var job := Study.new()
	var time := Time.get_ticks_usec()
	check(job.launch(rec,a,mark),"iniciar análise")
	var startup := Time.get_ticks_usec()-time
	job.poll(true)
	print("INTERVAL ticks=",a,"/",b," start_us=",startup," ms=",(Time.get_ticks_usec()-time)/1000.,
		" total=",job.total," normal=",job.normal," axial=",job.axial," prop=",job.prop," support=",job.support," other=",job.other)
	check(job.view.phase=="ready","terminar análise "+job.error)
	if job.view.phase!="ready": return null
	check(rec.tick==b and var_to_bytes(rec._frame.capture())==before,"não mover nem alterar o voo")
	var reported := job.normal+job.axial+job.prop+job.support+job.other
	var expected := signf(b-a)*(Study._horizontal(now)-Study._horizontal(mark))
	check(absf(expected-reported)<1.e-8,"soma horizontal")
	var width := Study.WIDTH
	check(job.rows.size()==width*(absi(b-a)+1),"uma linha por instante")
	var invalid := 0
	var velocity_errors := 0
	var heat_errors := 0
	var dv_max := 0.
	var dt_max := 0.
	var drift := 0.
	var step_error := 0.
	var residual := 0.
	var impulse_max := 0.
	var parts := PackedFloat64Array([0.,0.,0.,0.,0.,0.])
	var released := 0
	var prev := Vector3.ZERO
	rec.seek(job.first)
	for tick in range(job.first,job.last+1):
		if tick!=job.first: rec._step()
		var start := (tick-job.first)*width
		var row := job.rows.slice(start,start+width)
		dt_max = maxf(dt_max,absf(row[18]-f.exhaust_k))
		var v := Vector3(row[5],row[6],row[7])
		if v!=f.cg_velocity() or row[0]!=tick or absf(row[18]-f.exhaust_k)>1.e-9:
			if invalid==0: print("  DIFFERENCE at ",tick," v=",v," target=",f.cg_velocity()," dV=",v.distance_to(f.cg_velocity())," T=",row[18]," expected=",f.exhaust_k)
			invalid += 1
			if v!=f.cg_velocity(): velocity_errors += 1
			if absf(row[18]-f.exhaust_k)>1.e-9: heat_errors += 1
			dv_max = maxf(dv_max,v.distance_to(f.cg_velocity()))
		if tick>job.first:
			var force := Vector3.ZERO
			for j in [28,31,34,37]: force += Vector3(row[j],row[j+1],row[j+2])
			var extra := Vector3(row[40],row[41],row[42])
			var dv := force*(Rec.DT/row[21])+Vector3.DOWN*(row[22]*Rec.DT)+extra
			step_error = maxf(step_error,dv.distance_to(v-prev))
			drift = maxf(drift,extra.length())
			var check_dv := extra
			var check_dh := row[48]
			for event in f.events:
				if event.type==&"detach": released |= 1<<f.PARTS.find(event.part)
			if int(row[73])!=released: invalid += 1
			released = 0
			for k in 6:
				var j := 49+4*k
				var impulse := Vector3(row[j],row[j+1],row[j+2])
				parts[k] += row[j+3]
				check_dv -= impulse
				check_dh -= row[j+3]
				if k==2: impulse_max = maxf(impulse_max,impulse.length())
				if k==5: residual = maxf(residual,maxf(absf(row[j+3]),impulse.length()))
			if check_dv.length()>1.e-7 or absf(check_dh)>1.e-10: invalid += 1
		prev = v
	check(invalid==0,"coincidir a cada passo")
	check(step_error<.00002,"fechamento de velocidade")
	check(residual<.00002,"parcelas de impulsos e massa")
	if rec._s.mission==Session.METEOR and rec._crash>=0 and job.last==rec.end:
		check(impulse_max>10. and parts[2]< -20. and parts[3]>.5 and parts[4]>1.,
			"choque, mudança de referência e reação na gravação de acidente")
	print("  dh_terms_ms=",parts," max_collision_ms=",impulse_max," residual_ms=",residual)
	if rec.end==2160: check(drift<.00001,"impulso da manobra")
	print("  extra_ms=",drift," step_error_ms=",step_error," divergent=",invalid," v_diff=",velocity_errors," t_diff=",heat_errors," max=",dv_max,"/",dt_max)
	if save:
		# Reter a referência no ensaio para reler todas as colunas do arquivo.
		var expected_rows := job.rows
		check(job.save(folder) and not job.save(folder),"uma gravação por vez")
		job.poll(true)
		check(job.view.phase=="saved" and FileAccess.file_exists(job.path),"gravar "+job.error)
		check(job.rows.is_empty() and expected_rows.size()==width*(job.last-job.first+1),"liberar dados exportados")
		if not job.path.is_empty(): _csv(job,expected_rows)
	return job


func _csv(job: Study,expected_rows: PackedFloat64Array) -> void:
	var file := FileAccess.open(job.path,FileAccess.READ)
	if not file:
		check(false,"ler CSV")
		return
	var keys := file.get_csv_line()
	check(keys==PackedStringArray(Study.COLUMNS),"cabeçalho")
	var bad := 0
	for tick in range(job.first,job.last+1):
		var row := file.get_csv_line()
		if row.size()!=keys.size() or row[0].to_int()!=tick:
			bad += 1
			break
		if tick==job.first and not row[Study.FIRST_LOAD].is_empty(): bad += 1
		var pos := (tick-job.first)*Study.WIDTH
		for i in row.size():
			if tick==job.first and i>=Study.FIRST_LOAD: continue
			if i==10 and expected_rows[pos+9]==0. and row[i].is_empty(): continue
			if not row[i].is_valid_float() or absf(row[i].to_float()-expected_rows[pos+i])>.0000001: bad += 1
	check(bad==0 and file.get_position()==file.get_length(),"ler todas as colunas")
	print("  CSV ",job.path)
	file.close()
