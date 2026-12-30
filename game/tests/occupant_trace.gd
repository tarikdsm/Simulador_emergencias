# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Série de 120 Hz, independente do cursor de revisão. As gravações
## temporárias ficam em uma pasta exclusiva da execução em .cache.
const Archive := preload("res://play/archive.gd")
const Recorder := preload("res://play/recorder.gd")
const Pilot := preload("res://play/pilot.gd")
const Sortie := preload("res://play/sortie.gd")
const Seat := preload("res://sim/occupant.gd")
const Trace := preload("res://play/occupant_trace.gd")
var checks := 0
var failures := 0
var folder := ""


func _initialize() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<10: printerr("FAIL ",label)


func _run() -> void:
	folder = ProjectSettings.globalize_path("res://../.cache/ciclo03/perf").simplify_path()
	folder = folder.path_join("piloto-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	_check(not DirAccess.dir_exists_absolute(folder),"pasta de ensaio exclusiva")
	var session := Sortie.new(Sortie.Region.new())
	session.cases.write_enabled = false
	session.begin(Sortie.METEOR)
	var pilot := Pilot.new()
	pilot.reset(session.f)
	var r := Recorder.new()
	r.begin(session,pilot.command)
	_check(r.trace.values(0).size()==Trace.CHANNELS,"amostra zero")
	_check(r.trace.values(-1).is_empty() and r.trace.values(1).is_empty(),"limites iniciais")
	_check(r.trace.load_g(0,Seat.HEAD)==session.f.occupant.acceleration(Seat.HEAD).length(),"carga inicial")
	for i in 961:
		session.step(r.DT,pilot.command)
		r.record(pilot.command)
		var row := r.trace.values(i+1)
		var measured := session.f.occupant.acceleration(Seat.CHEST)
		_check(Vector3(row[8],row[9],row[10])==measured and r.trace.load_g(i+1,Seat.CHEST)==measured.length(),
			"leitura a cada passo")
	_check(r.trace.values(r.end+1).is_empty() and r.trace.load_g(r.end+1,Seat.HEAD)==0.,"sem dados futuros")
	var trace := r.trace.block(r.start,r.end)
	_check(trace.size()==962*Trace.CHANNELS and Trace.valid(trace,962),"série completa")
	_invalid(r,session)
	var storage := Archive.new()
	storage.directory = folder
	_check(storage.save(0,r),"gravação no arquivo")
	var copy := Recorder.new()
	var restored := Sortie.new(Sortie.Region.new(session.env.heights))
	restored.cases.write_enabled = false
	var loaded := storage.restore(0,copy,restored)
	_check(loaded,"leitura do arquivo")
	if loaded:
		_check(copy.trace.block(copy.start,copy.end)==trace,"sensor por sensor após restaurar")
		await _export_and_fork(copy,restored,trace)
	_check(DirAccess.remove_absolute(storage.path_for(0))==OK,"limpeza do voo")
	_wrap(session.f.occupant)
	_new_flight(session,pilot.command)
	_limit(r,session,pilot.command)
	_risk()
	_pulse_windows(session,pilot.command)
	_late(storage,session)
	_late_roll(session)
	_check(DirAccess.remove_absolute(folder)==OK,"sem temporários residuais")
	print("OCCUPANT_TRACE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))


func _invalid(r: Recorder, s: Sortie) -> void:
	var data: Dictionary = bytes_to_var(Archive._pack(r))
	var original: PackedFloat32Array = data.occupant
	_check(Archive._valid(data,s),"formato íntegro")
	_invalid_contacts(data,s)
	var commands: PackedFloat64Array = data.samples
	var old := commands[-1]
	commands[-1] = INF
	_check(not Archive._valid(data,s),"comando não finito no fim da série")
	commands[-1] = old
	var seat := r._frame._objects.find(s.f.occupant)
	var column: int = data.layout[seat].find(&"peak_k")
	var pose: Array = data.frames[r.start][seat]
	var peak: float = pose[column]
	pose[column] = NAN
	_check(not Archive._valid(data,s),"pico de temperatura fora da série compacta")
	pose[column] = peak
	data.occupant = original.slice(1)
	_check(not Archive._valid(data,s),"tamanho incompleto")
	data.occupant = PackedFloat64Array()
	_check(not Archive._valid(data,s),"tipo incorreto")
	for pair in [[0,NAN],[Trace.CHANNELS+5,INF],[3,-1.],[25,0.],[26,1.e7],[Trace.STATE,.25],
			[Trace.CAUSE,99.],[Trace.BURNS,64.],[Trace.EVENTS,1<<Seat.EVENTS.size()],[-1,-1.]]:
		var altered := original.duplicate()
		altered[pair[0]] = pair[1]
		data.occupant = altered
		_check(not Archive._valid(data,s),"canal inválido "+str(pair[0]))
	data.occupant = original
	for rate in [60,120.,"120",null]:
		data.occupant_hz = rate
		_check(not Archive._valid(data,s),"frequência inválida")
	data.occupant_hz = Recorder.HZ
	_check(not Trace.valid(PackedFloat32Array(),0),"série vazia")
	# Os valores abaixo continuam válidos isoladamente. A divergência
	# aparece quando confrontados com o quadro completo do mesmo passo.
	for channel in Trace.CHANNELS:
		var changed := original.duplicate()
		changed[600*Trace.CHANNELS+channel] += 1.
		data.occupant = changed
		_check(Trace.valid(changed,r.end+1) and not Archive._valid(data,s),
			"divergência entre sensor e quadro no canal "+str(channel))
	data.occupant = original
	_check(Archive._valid(data,s),"série e quadro restaurados")


func _invalid_contacts(data: Dictionary, s: Sortie) -> void:
	var original: Array = data.contacts
	data.erase("contacts")
	_check(Archive._valid(data,s),"gravação anterior sem índice de contatos")
	var low := int(data.first)
	var high := int(data.last)
	var ticks := PackedInt32Array([low,high])
	var limit := Recorder.ContactTrace.PART_NAMES.size()*Recorder.ContactTrace.SOURCES.size()
	var codes := PackedInt32Array([0,limit-1])
	data.contacts = [ticks,codes]
	_check(Archive._valid(data,s),"passos e códigos nos dois extremos do índice")
	var invalid := [null,{},[],[ticks],[ticks,codes,codes],[PackedFloat32Array(),codes],[ticks,[0,1]],
		[ticks,PackedInt32Array([0])],[PackedInt32Array([low-1,high]),codes],
		[PackedInt32Array([low,high+1]),codes],[PackedInt32Array([high,low]),codes],
		[PackedInt32Array([low,low]),codes],[ticks,PackedInt32Array([-1,0])],[ticks,PackedInt32Array([0,limit])]]
	for i in invalid.size():
		data.contacts = invalid[i]
		_check(not Archive._valid(data,s),"índice de contatos inválido no caso "+str(i))
	data.contacts = original


## A tela pode ter sido fechada. A cópia privada não deve depender
## de busy() ou drain() para ser liberada após a escrita.
func _finished_without_report(trace: Trace) -> void:
	if trace._task<0:
		_check(false,"tarefa ausente")
		return
	while not WorkerThreadPool.is_task_completed(trace._task): await process_frame
	_check(trace._job.rows.is_empty(),"liberar a série antes de reabrir o relatório")


func _export_and_fork(r: Recorder, s: Sortie, original: PackedFloat32Array) -> void:
	r.open()
	r.seek(603)
	var state := var_to_bytes(r._frame.capture())
	var last := r.end
	_check(not r.trace.write_csv(-1,last,folder),"intervalo inválido")
	var started := r.trace.write_csv(r.start,last,folder)
	_check(started,"início da tarefa")
	_check(r.tick==603 and var_to_bytes(r._frame.capture())==state,"cursor e estado na exportação")
	var fork := r.take_over()
	_check(r.trace.values(604).is_empty() and r.trace.values(603).size()==Trace.CHANNELS,"corte da ramificação")
	fork.roll = .75
	for i in 80:
		s.step(r.DT,fork)
		r.record(fork)
	_check(r.trace.block(0,603)==original.slice(0,604*Trace.CHANNELS),"histórico anterior ao corte")
	_check(r.trace.block(604,683)!=original.slice(604*Trace.CHANNELS,684*Trace.CHANNELS),"novo trecho")
	await _finished_without_report(r.trace)
	_check(not r.trace.busy() and not r.trace.path.is_empty(),"arquivo exportado")
	if not r.trace.path.is_empty():
		_read_csv(r.trace.path,original,last)
		_check(DirAccess.remove_absolute(r.trace.path)==OK,"limpeza da exportação")
	_check(r.trace.write_csv(620,683,folder),"nova exportação parcial")
	r.trace.drain()
	_check(not r.trace.busy() and FileAccess.file_exists(r.trace.path),"aguardar ao encerrar")
	if not r.trace.path.is_empty():
		var file := FileAccess.open(r.trace.path,FileAccess.READ)
		file.get_csv_line()
		var line := file.get_csv_line()
		file.close()
		_check(line[0]=="620" and absf(line[1].to_float()-620./120.)<1.e-8,"tempo absoluto")
		# Um arquivo regular no caminho impede a criação do diretório.
		var path := r.trace.path
		_check(r.trace.write_csv(620,683,path),"iniciar tentativa em pasta ocupada")
		await _finished_without_report(r.trace)
		r.trace.drain()
		_check(r.trace.path.is_empty() and not r.trace.status.is_empty() and FileAccess.file_exists(path),
			"avisar falha e preservar o arquivo anterior")
		_check(DirAccess.remove_absolute(path)==OK,"limpeza do intervalo")


func _read_csv(path: String, original: PackedFloat32Array, last: int) -> void:
	var file := FileAccess.open(path,FileAccess.READ)
	var keys := file.get_csv_line()
	_check(keys.size()==61 and keys[2]=="cabeca_x_g" and keys[56]=="estado" and keys[57]=="causa",
			"58 colunas originais e três leituras do pulso")
	_check(keys.slice(58)==PackedStringArray(["pulso_impacto","pulso_regiao","pulso_janela_ms"]),
			"cabeçalho do pulso")
	var count := 0
	while file.get_position()<file.get_length():
		var line := file.get_csv_line()
		if line.size()!=keys.size() or count>last:
			_check(false,"largura e limites")
			break
		var pos := count*Trace.CHANNELS
		var state := int(original[pos+Trace.STATE])
		_check(line[0].to_int()==count and absf(line[1].to_float()-count/120.)<1.e-8 and line[56]==Seat.STATUS[state],
			"instante e estado")
		if count==0:
			_check(line[58]=="0" and line[59].is_empty() and line[60]=="0","antes do primeiro passo")
		if count%29==0 or count in [643,644,last]:
			for k in Trace.CHANNELS:
				_check(absf(line[k+2].to_float()-original[pos+k])<1.e-8,"amostra congelada "+keys[k+2])
		count += 1
	file.close()
	_check(count==last+1,"todas as linhas do voo original")


func _wrap(seat: Seat) -> void:
	var ring := Recorder.CAPACITY+Recorder.HZ
	var trace := Trace.new(ring,Recorder.HZ)
	trace.begin(seat)
	var last := ring+137
	var first := 240
	for at in range(1,last+1):
		seat.sensors[0] = Vector4(at,.25,-.1,315.)
		trace.record(0 if at<ring else (120 if at<ring+120 else first),at,seat)
	var packed := trace.block(first,last)
	_check(packed.size()==(last-first+1)*Trace.CHANNELS and packed[0]==first and packed[-Trace.CHANNELS]==last,
		"extremos após a volta")
	_check(trace.values(first-1).is_empty() and trace.values(ring)[0]==ring,"descarte e costura")
	var loaded := Trace.new(ring,Recorder.HZ)
	loaded.install(first,last,packed)
	_check(loaded.block(first,last)==packed,"ordem temporal após abrir")
	loaded.truncate(ring-2)
	loaded.record(first,ring-1,seat)
	_check(loaded.values(ring).is_empty() and loaded.values(ring-1)[0]==last,"ramificação após a volta")


func _new_flight(s: Sortie, cmd: Dictionary) -> void:
	var r := Recorder.new()
	r.begin(s,cmd)
	_check(r.trace.write_csv(0,0,folder),"exportação antes de reiniciar")
	var job := r.trace._job
	if not job: return
	r.begin(s,cmd)
	_check(r.trace._job==job and r.trace.path.is_empty(),"reiniciar sem aguardar a escrita")
	r.trace.drain()
	_check(r.trace.status.is_empty() and r.trace.path.is_empty(),"aviso do voo anterior encerrado")
	_check(not job.path.is_empty() and DirAccess.remove_absolute(job.path)==OK,"preservar o CSV anterior")
	_check(r.trace.write_csv(0,0,folder),"exportar o novo voo")
	r.trace.drain()
	var path := r.trace.path
	_check(not path.is_empty() and not r.trace.status.is_empty(),"aviso do novo voo")
	r.begin(s,cmd)
	_check(r.trace.path.is_empty() and r.trace.status.is_empty(),"limpar a confirmação após reiniciar")
	_check(not path.is_empty() and DirAccess.remove_absolute(path)==OK,"limpeza do novo CSV")


func _limit(r: Recorder, s: Sortie, cmd: Dictionary) -> void:
	s.f.crashed = true
	r.record(cmd)
	var crash := r.end
	for i in Recorder.AFTER_CRASH+3: r.record(cmd)
	_check(r.end==crash+Recorder.AFTER_CRASH and not r.trace.values(r.end).is_empty() and
		r.trace.values(r.end+1).is_empty(),"limite após acidente")


func _risk() -> void:
	var data := PackedFloat32Array()
	data.resize(2*Trace.CHANNELS)
	data.fill(0.)
	var p := Trace.CHANNELS
	for channel in [28,36,37,38,39,40,48,53]:
		data[p+channel] = 1.
		_check(Trace.evolving(data,1),"exposição crescente "+str(channel))
		data[p+channel] = 0.
	data[37] = 1.
	data[p+37] = .5
	data[p+35] = 1.
	_check(not Trace.evolving(data,1),"dose em queda e lesão antiga")
	data[p+Trace.STATE] = Seat.State.UNCONSCIOUS
	_check(Trace.evolving(data,1),"inconsciência")
	data[p+Trace.STATE] = Seat.State.DEAD
	data[p+28] = 10.
	_check(not Trace.evolving(data,1),"desfecho já registrado")


func _pulse_windows(s: Sortie, cmd: Dictionary) -> void:
	var p := Seat.Pulse.new()
	p.measure(Vector4.ZERO,85.,Vector3.ONE*60.,120.,Recorder.DT)
	_check(p.region==Seat.NECK and p.score==1. and p.samples==1,"desempate na ordem dos sensores")
	p.measure(Vector4.ONE*50.,0.,Vector3.ZERO,0.,Recorder.DT)
	_check(p.region==Seat.HEAD and p.samples==4 and absf(p.score-pow(50.,2.5)/30000.)<1.e-10,
			"janela de quatro passos da cabeça")
	p.measure(Vector4.ZERO,0.,Vector3(60.,120.,0.),0.,Recorder.DT)
	_check(p.region==Seat.CHEST and p.samples==3 and p.score==1.,"média do tórax em 25 ms")
	p.measure(Vector4.ZERO,0.,Vector3.ZERO,120.,Recorder.DT)
	_check(p.region==Seat.HIP and p.samples==1 and p.score==1.,"pulso da pelve")
	p.measure(Vector4.ZERO,0.,Vector3.ZERO,0.,Recorder.DT)
	_check(p.region==-1 and p.samples==0 and p.score==0.,"sem pulso")

	# O choque começa logo antes do marco que vai se tornar a origem.
	# Os máximos permanecem altos depois que as janelas já voltaram ao apoio.
	s.begin(0)
	var r := Recorder.new()
	r.begin(s,cmd)
	var f := s.f
	var o := f.occupant
	var expected := {}
	var peak := 0.0
	for at in range(1,241):
		var pulse := 300.0 if at==119 else (-80.0 if at==136 else 0.0)
		f.time_s += r.DT
		f.velocity += r.DT*(Vector3.DOWN*f.gravity+Vector3.RIGHT*(pulse*Seat.Air.G))
		o.advance(f,r.DT,0.0)
		r.record(cmd)
		o.inspect_pulse(p,r.DT)
		peak = maxf(peak,p.score)
		_check(peak==o.trauma,"reconstrução do máximo a cada passo")
		expected[at] = [p.score,Seat.NAMES[p.region] if p.region>=0 else "",p.samples*r.DT*1000.0]
	_check(expected[120][0]>0.1 and expected[240][0]<0.001 and o.trauma>1.0,"pulso atual e máximo")
	r._drop_second()
	_check(r.start==120,"origem após descarte")
	_compare_pulse_csv(r,120,141,expected)
	r.install_samples(r.command_block(),r.trace.block(r.start,r.end),false)
	_compare_pulse_csv(r,120,123,expected)
	_compare_pulse_csv(r,121,122,expected)
	_compare_pulse_csv(r,137,140,expected)


func _compare_pulse_csv(r: Recorder, first: int, last: int, expected: Dictionary) -> void:
	var snapshot := var_to_bytes(r._frame.capture())
	var before := r.tick
	var ok := r.trace.write_csv(first,last,folder)
	_check(ok,"exportar janela %d" % first)
	if not ok: return
	r.trace.drain()
	_check(r.tick==before and snapshot==var_to_bytes(r._frame.capture()),"somente leitura")
	var file := FileAccess.open(r.trace.path,FileAccess.READ)
	_check(file!=null,"arquivo da janela")
	if not file: return
	file.get_csv_line()
	for at in range(first,last+1):
		var line := file.get_csv_line()
		var window: Array = expected[at]
		_check(line.size()==61 and line[0].to_int()==at and absf(line[58].to_float()-window[0])<1.e-10
				and line[59]==window[1] and absf(line[60].to_float()-window[2])<1.e-8,
				"pulso reconstruído no passo %d" % at)
	_check(file.get_position()==file.get_length(),"sem linhas extras de pré-histórico")
	file.close()
	_check(DirAccess.remove_absolute(r.trace.path)==OK,"limpeza da janela do pulso")


func _late(storage: Archive, s: Sortie) -> void:
	# O avião toca a pista no início. A privação por baixa pressão
	# continua depois do impacto e o desfecho acontece após 150 s.
	s.free_air = {"g":9.80665,"p":12000.,"t":288.15,"h":750.}
	s.begin(0)
	var f := s.f
	f.reset(Vector3(0.,1.35,412.),80.)
	f.velocity = Vector3(0.,-14.,-29.)
	f.basis = Basis.IDENTITY
	f._read_state()
	f.occupant.reset(f)
	var pilot := Pilot.new()
	pilot.reset(f)
	pilot.command.throttle = 0.
	pilot.command.assisted = false
	pilot.command.brake = 1.
	var r := Recorder.new()
	r.begin(s,pilot.command)
	var death := -1
	var at_death := PackedByteArray()
	for i in r.FOLLOW_UP+r.HZ:
		s.step(r.DT,pilot.command)
		r.record(pilot.command)
		if r._crash<0: continue
		if r.end-r._crash==r.AFTER_CRASH-1:
			_check(r._ring==r.RING and r.trace._capacity==r.RING,"memória antes do primeiro minuto")
		if death<0 and f.occupant.state==Seat.State.DEAD:
			death = r.end
			at_death = var_to_bytes(r._frame.capture())
		if r.end-r._crash==r.FOLLOW_UP: break
	_check(r._crash>0 and death>150*r.HZ and f.occupant.cause==Seat.Cause.OXYGEN,"desfecho tardio")
	_check(r.end==r._crash+r.FOLLOW_UP and r._ring==r.LONG_RING,"janela de acompanhamento")
	if death<=0 or r._crash<1: return
	r.record(pilot.command)
	_check(r.end==r._crash+r.FOLLOW_UP and r.trace.values(r.end+1).is_empty(),"limite da extensão")
	var data: Dictionary = bytes_to_var(Archive._pack(r))
	data.crash = -1
	_check(not Archive._valid(data,s),"sem extensão quando falta o acidente")
	data.crash = r._crash
	data.occupant[(r._crash+r.AFTER_CRASH)*Trace.CHANNELS+Trace.STATE] = Seat.State.DEAD
	_check(not Archive._valid(data,s),"sem extensão quando o risco já terminou")
	data.clear()
	var saved := storage.save(0,r)
	_check(saved,"gravar o acompanhamento")
	if not saved: return
	var copy := Recorder.new()
	var d := Sortie.new(Sortie.Region.new(s.env.heights))
	d.cases.write_enabled = false
	var ok := storage.restore(0,copy,d)
	_check(ok and copy.end==r.end and copy._crash==r._crash,"reabrir o acompanhamento")
	_check(DirAccess.remove_absolute(storage.path_for(0))==OK,"limpeza do acompanhamento")
	if not ok: return
	_check(copy.command_block()==r.command_block() and copy.trace.block(0,copy.end)==r.trace.block(0,r.end),
		"comandos e sensores após a extensão")
	_check(copy.contact_ticks()==r.contact_ticks() and copy.contacts.codes==r.contacts.codes and
		copy.context_tick(r._crash)==r._crash and copy.context_at(r._crash)=="Trem esquerdo  ·  pavimento",
		"preservar os contatos do acidente ao reabrir a série longa")
	var csv := copy.trace.write_csv(death-1,death+1,folder)
	_check(csv,"exportar o desfecho tardio")
	if csv:
		copy.trace.drain()
		var file := FileAccess.open(copy.trace.path,FileAccess.READ)
		_check(file!=null,"arquivo do desfecho")
		if file:
			file.get_csv_line()
			for at in range(death-1,death+2):
				var line := file.get_csv_line()
				var state := Seat.State.UNCONSCIOUS if at<death else Seat.State.DEAD
				_check(line[0].to_int()==at and line[56]==Seat.STATUS[state],"estado no CSV")
			file.close()
			_check(DirAccess.remove_absolute(copy.trace.path)==OK,"limpeza do CSV tardio")
	copy.open()
	copy.seek(death-1)
	_check(d.f.occupant.state==Seat.State.UNCONSCIOUS,"passo antes do desfecho")
	copy._step()
	_check(at_death==var_to_bytes(copy._frame.capture()),"reprodução do desfecho")
	var forces := preload("res://play/force_interval.gd").new()
	var final_v := d.f.cg_velocity()
	copy.seek(145*r.HZ)
	_check(forces.launch(copy,death,final_v),"forças do desfecho tardio")
	copy.exit()
	forces.poll(true)
	_check(forces.view.phase=="ready" and forces.first==145*r.HZ and forces.last==death,
		"repetir só o trecho tardio após fechar a caixa-preta")
	_check(d.f.occupant.state==Seat.State.DEAD,"voltar ao estado salvo")
	copy.open()
	copy.seek(r._crash-1)
	var command := copy.take_over()
	_check(copy._ring==r.RING and copy.trace._capacity==r.RING and copy.trace.values(death).is_empty(),
		"prática libera a extensão e descarta o futuro")
	_check(copy.contact_ticks().is_empty(),"remover o impacto e os contatos posteriores")
	d.step(copy.DT,command)
	copy.record(command)
	_check(copy._crash==r._crash,"colisão reproduzida na ramificação")
	_check(copy.contact_ticks()==PackedInt32Array([r._crash]) and copy.context_at(r._crash)==r.context_at(r._crash),
		"recriar só o primeiro contato ao repetir um passo")


func _late_roll(s: Sortie) -> void:
	# Sinais sintéticos distinguem o último passo de cada volta do anel.
	s.begin(0)
	var pilot := Pilot.new()
	pilot.reset(s.f)
	var r := Recorder.new()
	r.begin(s,pilot.command)
	var crash := r.CAPACITY+28*r.HZ-1
	var first := crash-61*r.HZ+1
	var fork := crash-r.HZ+1
	var hits := PackedInt32Array([first-1,first,fork,fork+1,crash,r.LONG_RING,crash+r.FOLLOW_UP])
	var touch := s.f._event(&"touchdown",&"gear_l",Vector3.ZERO,.4,&"paved")
	for i in range(1,crash+r.FOLLOW_UP+1):
		pilot.command.trim = sin(i*.007)
		s.f.occupant.sensors[0] = Vector4(i,0.,0.,305.)
		s.f.events.clear()
		if i in hits: s.f.events.append(touch)
		if i==crash:
			s.f.crashed = true
			s.f.occupant.state = Seat.State.UNCONSCIOUS
		r.record(pilot.command)
	_check(r.end-r.start==r.LONG_RING-1 and crash-r.start==61*r.HZ-1,"máximo antes da rolagem")
	_check(r._checkpoints.has(r.start) and r.marks[0].tick==r.start,"marco inicial preservado")
	_check(r.start==first and r.contact_ticks()==hits.slice(1) and r.context_tick(first-1)==-1,
		"contatos nos extremos após a volta do anel longo")
	for at in [r.start,crash,crash+r.AFTER_CRASH,r.LONG_RING,r.end]:
		_check(r._read(at-1).trim==sin(at*.007) and r.trace.values(at)[0]==at,"costura no passo "+str(at))
	r.seek(fork)
	var cmd := r.take_over()
	_check(r._ring==r.RING and r.trace.values(r.start)[0]==r.start and cmd.trim==sin(r.end*.007),
		"prática após a volta do anel")
	_check(r.contact_ticks()==PackedInt32Array([first,fork]) and r.context_tick(fork)==fork,
		"descartar só contatos posteriores à prática")
	s.f.events.clear()
	for i in r.CAPACITY: r.record(cmd)
	_check(r.end-r.start==r.CAPACITY and r.marks.size()==121,"retorno à rolagem de 120 segundos")
	_check(r.contact_ticks()==PackedInt32Array([fork]),"contato no primeiro passo do anel normal")
	for i in r.HZ: r.record(cmd)
	_check(r.contact_ticks().is_empty() and r.contacts.codes.is_empty(),"último contato saiu do anel")
