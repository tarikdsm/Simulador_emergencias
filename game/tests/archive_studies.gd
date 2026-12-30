# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Voos de investigação. Valida o arquivo distribuído por padrão. Para
## atualizar os exemplos, gere em .cache e só copie após a reprodução.
const Files := preload("res://play/archive.gd")
const Recorder := preload("res://play/recorder.gd")
const Sortie := preload("res://play/sortie.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const O := preload("res://sim/occupant.gd")
const Change := preload("res://play/trajectory_delta.gd")
const HZ := Recorder.HZ
const DT := Recorder.DT
var failures := 0
var frames := 0
var environ := Sortie.Region.new()
var out := ""


func check(ok: bool,what: String) -> void:
	if ok: return
	failures += 1
	if failures<9: printerr("FAIL ",what)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--test" in args:
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	var trees := preload("res://world/forest.gd").new()
	var scenery := preload("res://world/scenery.gd").new()
	scenery.build(environ,null,trees)
	trees.build(environ)
	var files := Files.new()
	files.directory = ProjectSettings.globalize_path("res://../.cache/recordings/studies")
	for id in [Files.Demo.SMOKE,Files.Demo.CRASH,Files.Demo.DIVE]:
		files.demo = id
		if args.has("--generate"):
			_generate(files)
			if failures==0: _verify(files,0)
			if failures==0: check(DirAccess.copy_absolute(files.path_for(0),ProjectSettings.globalize_path(files.path_for(Files.EXAMPLE)))==OK,"copiar exemplo")
		if failures==0: _verify(files,Files.EXAMPLE)
		if failures: break
	trees.free()
	scenery.free()
	print("STUDIES frames=",frames," failures=",failures)
	quit(int(failures>0))


func _generate(files: Files) -> void:
	var s := Sortie.new(environ)
	var rec := Recorder.new()
	var pad := Pad.new()
	if files.demo==Files.Demo.DIVE:
		_dive(s,pad,rec)
	else:
		s.begin(6 if files.demo==Files.Demo.SMOKE else Sortie.METEOR)
		pad.reset(s.f)
		rec.begin(s,pad.command)
		for i in HZ*120:
			s.step(DT,pad.sample(DT))
			rec.record(pad.command)
			if files.demo==Files.Demo.SMOKE:
				if rec.end==HZ*58: break
			elif rec._crash>=0 and rec.end>=rec._crash+20*HZ: break
	if failures==0: check(files.save(0,rec,true,"Voo de referência"),files.error)


func _dive(s: Sortie,pad: Pad,rec: Recorder) -> void:
	s.origin = 1
	s.custom_height = 1400.
	s.custom_speed = 85.
	s.begin(0)
	pad.set_assistance(0)
	pad.reset(s.f)
	rec.begin(s,pad.command)
	for i in HZ*18:
		pad.analog = Vector2(.655,.756) if i<782 else Vector2(0.,.30) if i>=1380 and i<1740 else Vector2.ZERO
		pad.shoulder = -1 if i<782 else 0
		pad.trigger = 1 if i<782 else -1
		s.step(DT,pad.sample(DT))
		rec.record(pad.command)


func _verify(files: Files,slot: int) -> void:
	var s := Sortie.new(environ)
	var rec := Recorder.new()
	check(files.restore(slot,rec,s),files.error)
	if failures: return
	var f := s.f
	var o := f.occupant
	var last := var_to_bytes(rec._frame.capture())
	var loss := roundi(o.first_loss_s*HZ)
	check(rec.practice and rec.start==0,"treino desde o início")
	print("CASO ",files.demo," passos=",rec.end," estado=",o.STATUS[o.state]," causa=",o.CAUSES[o.cause]," eventos=",o.history)
	rec.open()
	match files.demo:
		Files.Demo.SMOKE:
			rec.seek(loss-1)
			check(o.state!=O.State.UNCONSCIOUS and o.burn_mask!=0,"exposição antes do desmaio")
			rec.seek(loss)
			check(o.state==O.State.UNCONSCIOUS and o.cause==O.Cause.SMOKE,"desmaio por fumaça")
		Files.Demo.CRASH:
			rec.seek(rec._crash)
			check(f.crashed and o.state==O.State.WELL,"sobrevivência ao contato inicial")
		Files.Demo.DIVE:
			var delta := Change.new()
			rec.seek(Files.DIVE_REFERENCE)
			delta.pin(rec.tick,f.cg_velocity())
			rec.seek(Files.DIVE_MINIMUM)
			delta.measure(rec.tick,f.cg_velocity())
			print("MERGULHO ",delta.horizontal," = ",delta.by_speed," + ",delta.by_slope,
				" v1=",delta.speed_a," v2=",delta.speed_b," vs=",f.cg_velocity()," gamma1=",rad_to_deg(delta.angle_a)," gamma2=",rad_to_deg(delta.angle_b))
			check(delta.horizontal< -10. and delta.by_slope<delta.by_speed and f.velocity.y< -30.,"queda da componente horizontal")
	rec.seek(0)
	var minimum := INF
	var at := -1
	var contacts := Recorder.ContactTrace.new()
	for i in rec.end:
		rec._step()
		if not f.events.is_empty(): contacts.add(rec.tick,f.events)
		if files.demo==Files.Demo.DIVE:
			var v := f.cg_velocity()
			var h := Vector2(v.x,v.z).length()
			if h<minimum:
				minimum = h
				at = rec.tick
		if rec.tick%Recorder.SNAPSHOT_STRIDE==0:
			frames += 1
			if var_to_bytes(rec._frame.capture())!=var_to_bytes(rec._checkpoints[rec.tick]):
				check(false,"estado divergente no passo %d" % rec.tick)
				return
		if absf(rec.trace.load_g(rec.tick,O.HEAD)-o.acceleration(O.HEAD).length())>.00001:
			check(false,"sensor divergente no passo %d" % rec.tick)
			return
	check(last==var_to_bytes(rec._frame.capture()),"estado final completo")
	check(contacts.ticks==rec.contact_ticks() and contacts.codes==rec.contacts.codes,"índice de contatos na repetição")
	if files.demo==Files.Demo.CRASH:
		var spots := {11058:"Trem esquerdo  ·  grama",11656:"Asa esquerda  ·  árvore",11765:"Motor  ·  árvore",
			11769:"Trem dianteiro  ·  árvore",11770:"Fuselagem  ·  árvore",11851:"Fuselagem  ·  grama",
			11861:"Cauda  ·  grama"}
		for step in spots:
			check(rec.context_tick(step)==step and rec.context_at(step)==spots[step],"contato %d"%step)
		check(rec.context_at(11768)==spots[11765] and rec.context_at(11057)=="","sem antecipar a colisão")
		check(rec.context_tick(823)==643 and rec.context_tick(824)==-1,"tempo da legenda")
		check(rec.context_at(rec.end+1)=="" and rec.context_at(rec.start-1)=="","legenda fora da gravação")
	match files.demo:
		Files.Demo.SMOKE: check(o.state==O.State.DEAD and o.cause==O.Cause.HEAT,"calor acumulado")
		Files.Demo.CRASH:
			check(o.state==O.State.INJURED and o.cause==O.Cause.IMPACT and loss==11770,"trauma persiste depois de recobrar a consciência")
			check(absf(o.blackout_s-1802.*DT)<.000001,"tempo inconsciente")
			rec.seek(13571)
			check(o.state==O.State.UNCONSCIOUS,"ainda inconsciente antes da recuperação")
			rec.seek(13572)
			check(o.state==O.State.INJURED and o.blackout_count==1,"retorno da consciência")
			rec.seek(11764)
			check(o.state==O.State.WELL,"sem lesão antes do motor")
			rec.seek(11765)
			check(o.state==O.State.INJURED and o.cause==O.Cause.IMPACT,"lesão no choque do motor")
			rec.seek(loss-1)
			check(o.state==O.State.INJURED and o.blackout_count==0,"ainda consciente")
			rec.seek(loss)
			check(o.state==O.State.UNCONSCIOUS and o.blackout_count==1 and o.blackout_s==0.,"primeiro desmaio")
		Files.Demo.DIVE:
			print("Mínimo ",minimum," m/s no passo ",at," v final=",f.cg_velocity())
			check(at==Files.DIVE_MINIMUM and minimum<.1,"instante da passagem quase vertical")
			check(not f.crashed and not f.stalled and f.velocity.y> -5.,"recuperação")
			for damage: float in f.damage.values(): check(damage==0.,"manobra sem danos")
	if not out.is_empty() and slot==Files.EXAMPLE:
		check(rec.trace.write_csv(rec.start,rec.end,out),"iniciar exportação")
		rec.trace.drain()
		print("CSV ",files.demo," ",rec.trace.path)
		check(FileAccess.file_exists(rec.trace.path),rec.trace.status)
