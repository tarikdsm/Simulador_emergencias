# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Verifica a balança na leitura contínua e em instantes escolhidos ao
## acaso contra uma montagem independente. A caixa-preta fica intocada.
const Sequence := preload("res://play/lab_sequence.gd")
const Rec := Sequence.Rec
const Files := Sequence.Files
const Lab := Sequence.Lab
const Pilot := preload("res://play/pilot.gd")
const INTEREST := [599,600,601,636,637,638,642,643,644,1200,1349,4077,4946,5987,11656,11765,11770,13572]
var env := Rec.Sortie.Region.new()
var failures := 0
var checks := 0
var samples := 0
var fixed := 0
var frames := 0
var costs := PackedInt32Array()


func _check(ok: bool,label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures<15: printerr("FAIL ",label)
	return ok


func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	var all := "completo" in OS.get_cmdline_user_args()
	var trees := preload("res://world/forest.gd").new()
	var scenery := preload("res://world/scenery.gd").new()
	scenery.build(env,null,trees)
	trees.build(env)
	for id in [Files.Demo.DIVE,Files.Demo.SMOKE,Files.Demo.CRASH,Files.Demo.LANDING]:
		var files := Files.new()
		files.demo = id
		var source := Rec.new()
		var s := Rec.Sortie.new(env)
		if not _check(files.restore(Files.EXAMPLE,source,s),"abrir exemplo"): break
		source.open(mini(source.end,1243))
		_test(source,all or id==Files.Demo.DIVE)
		if failures: break
	if all and not failures: _looped()
	trees.free()
	scenery.free()
	costs.sort()
	var p95 := costs[floori(costs.size()*.95)] if costs.size() else -1
	print("LAB_SEQUENCE checks=%d steps=%d fixed=%d frames=%d p95_us=%d failures=%d" % [checks,samples,fixed,frames,p95,failures])
	quit(int(failures!=0))


func _looped() -> void:
	var s := Rec.Sortie.new(env)
	var box := Rec.new()
	var pilot := Pilot.new()
	s.origin = 1
	s.custom_height = 1300.
	s.begin(0)
	pilot.reset(s.f)
	box.begin(s,pilot.command)
	for i in Rec.CAPACITY+556:
		if i in [3844,6501,8501]:
			var fault: StringName = {3844:&"partial",6501:&"pump",8501:&"storm"}[i]
			box.manual(fault)
			s.trigger(fault)
		pilot.command.pump = i>6800
		pilot.command.pitch = .06*sin(i*.013)
		s.step(Rec.DT,pilot.command)
		box.record(pilot.command)
	_check(box.start>0,"retorno do anel")
	box.open(box.start+7)
	_test(box,true)


func _fixed(seq: Sequence) -> void:
	var b := Lab.new()
	var exact := b.sample_flight(seq._copy._s.f)
	var current := seq.bench.snapshot()
	var expected := b.snapshot()
	if not _check(exact==seq.exact and current==expected,"montagem avulsa "+str(seq.tick)):
		for k in expected:
			if current[k]!=expected[k]: printerr("DIF ",k," ",current[k]," / ",expected[k])
	_check(seq.bench.f.position==Vector3.ZERO and seq.bench.f.omega==Vector3.ZERO,"suporte")
	_check(seq.bench.wind.distance_to(-seq._copy._s.f.air_local)<.0001,"escoamento no corpo")
	_check(seq.velocity==seq._copy._s.f.cg_velocity(),"velocidade do CG original no mundo")
	fixed += 1


func _crossings(seq: Sequence,source: Rec) -> void:
	# Destinos no marco e no passo seguinte, inclusive no retorno do anel.
	seq.seek(seq.first)
	for at in range(seq.first+Rec.SNAPSHOT_STRIDE,seq.last+1,Rec.SNAPSHOT_STRIDE):
		seq.seek(at)
		_check(seq._copy._frame.capture()==source._checkpoints[at],"estado na busca "+str(at))
		_check(seq._copy.current==source._read(at-1),"comando na busca "+str(at))
		if at<seq.last and at%(2*Rec.SNAPSHOT_STRIDE)!=0:
			seq.seek(at+1)
			_check(seq._copy.current==source._read(at),"comando após marco "+str(at))
		if failures: return


func _test(source: Rec,complete: bool) -> void:
	var seq := Sequence.new()
	var before := var_to_bytes([source.tick,source.current,source._frame.capture(),source._live])
	var summaries := hash(source._checkpoints)
	var saved := source._samples.duplicate()
	var where := source.tick
	if not _check(seq.open(source,where-5),"abrir leitor"): return
	_check(seq.tick==where and seq.origin==where and seq.mark==where-5 and not seq.playing,"origem e marca")
	_check(seq._copy._s.f!=source._s.f and seq._copy._s.env!=source._s.env,"instância separada")
	_check(seq._copy._frame.capture()==source._frame.capture(),"mesmo estado inicial do voo")
	_check(not seq.advance(),"pausa inicial")
	if complete: _crossings(seq,source)
	for at in [seq.last+1,seq.first-1,seq.last-1,where,where+2,where+3,where+2,where-1]+INTEREST:
		seq.seek(at)
		_check(seq.tick==clampi(at,seq.first,seq.last) and not seq.playing,"limites")
		_fixed(seq)
		if failures: return
	for i in seq.RATES.size():
		seq.seek(seq.first)
		seq.toggle()
		for j in 120: seq.advance()
		_check(seq.tick==seq.first+roundi(120.*seq.RATES[i]),"ritmo "+str(i))
		seq.change_rate()
	seq.seek(seq.last-1)
	seq.toggle()
	_check(seq.advance() and seq.tick==seq.last and not seq.playing and not seq.advance(),"final exato")
	seq.toggle()
	_check(seq.playing and seq.tick==seq.first,"reinício sem ultrapassar o anel")
	if complete:
		while seq.playing:
			var t := Time.get_ticks_usec()
			seq.advance()
			costs.append(Time.get_ticks_usec()-t)
			samples += 1
			if seq.tick%Rec.SNAPSHOT_STRIDE==0:
				frames += 1
				_check(seq._copy._frame.capture()==source._checkpoints[seq.tick],"reprodução "+str(seq.tick))
			if seq.tick%53==0 or seq.tick in INTEREST: _fixed(seq)
			if failures: return
	_check(seq.tick==seq._copy.tick,"tempo da balança")
	var held := seq.bench
	var reader: WeakRef = weakref(seq._copy)
	var world: WeakRef = weakref(seq._copy._s.env)
	seq.close()
	_check(not seq.active and not seq.playing and not seq.advance() and seq.bench==null,"liberar leitor")
	_check(not reader.get_ref() and not world.get_ref(),"liberar gravador e ambiente privados")
	held.preset(2)
	held.set_drive(Lab.TWIN_JET)
	held.step(Rec.DT)
	_check(before==var_to_bytes([source.tick,source.current,source._frame.capture(),source._live]),"origem intacta")
	_check(hash(source._checkpoints)==summaries and saved==source._samples,"comandos e estados intactos")
