# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Gera medições da bancada para o painel offline com os gravadores do jogo.
## Godot --headless --path game --script ../tools/ensaios_bancada.gd -- --out=...
const Lab := preload("res://sim/tunnel.gd")
const Scan := preload("res://sim/tunnel_scan.gd")
const LogBook := preload("res://play/tunnel_log.gd")
const Probe := preload("res://sim/flow_probe.gd")
const Export := preload("res://play/cut_export.gd")
const LabSkin := preload("res://aircraft/lab_skin.gd")
const DT := 1./LogBook.HZ
var folder := ""
var checks := 0
var failures := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): folder = ProjectSettings.globalize_path(arg.trim_prefix("--out="))
	if folder.is_empty() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, title: String) -> bool:
	checks += 1
	if not ok:
		printerr("FAIL ",title)
		failures += 1
	return ok


func _run() -> void:
	for i in [5,0,2]: _polar(i)
	_series(false)
	_series(true)
	_flight()
	_profile()
	print("BENCH_DATA checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)


func _new_file(name_: String) -> FileAccess:
	var path := folder.path_join(name_+".csv")
	if not _check(not FileAccess.file_exists(path),"Arquivo já existe em "+path): return null
	var file := FileAccess.open(path,FileAccess.WRITE)
	_check(file!=null,"Abertura de "+name_)
	return file


func _finish(file: FileAccess) -> void:
	file.flush()
	_check(file.get_error()==OK,"Escrita de "+file.get_path())
	file.close()


func _polar(index: int) -> void:
	var b := Lab.new()
	b.preset(index)
	var name_ := "polar-asa" if index==5 else ("polar-decolagem" if index==0 else "polar-pouso")
	var actual := Scan.new()
	actual.begin(b)
	if index==5: b.set_hole(0.)
	else: b.flap_angle = 0.
	b.equilibrate()
	var prior := Scan.new()
	prior.begin(b)
	_check(actual.advance(81) and prior.advance(81),"Curvas completas")
	var a := actual.current
	var p := prior.current
	_check(a.speed==p.speed and a.elevation_rad==p.elevation_rad and a.rho==p.rho,"Mesmo vento")
	_check((a.lift_n<p.lift_n if index==5 else a.lift_n>p.lift_n) and a.drag_n>p.drag_n,"Forças na montagem")
	print(name_," delta_sustentacao=",a.lift_n-p.lift_n," delta_arrasto=",a.drag_n-p.drag_n," delta_rolagem=",p.mz_nm-a.mz_nm)
	var csv := _new_file(name_)
	if csv:
		LogBook.write_scan(csv,actual,p,prior)
		_finish(csv)


func _series(twins: bool) -> void:
	var b := Lab.new()
	b.preset(1)
	if twins:
		b.throttle = .88
		b.throttle_r = .88
		b.set_drive(Lab.TWIN_JET)
	var target := folder.path_join("jatos" if twins else "linha")
	var series := LogBook.new()
	if not _check(series.start(b,target),"Início de série"): return
	var max_flame := 0.
	var affected := false
	var peak := 0.
	for i in range(1, (1200 if twins else 840)+1):
		if twins:
			if i==121: b.ignition_r = false
			if i==601: b.ignition_r = true
		else:
			if i==121: b.rupture_line()
			if i==361: b.valve = false
		b.step(DT)
		if not series.record(b):
			_check(false,"Gravação contínua")
			break
		if twins:
			peak = maxf(peak,absf(b.moment.y))
			if i==540: affected = b.jets[1].thrust_n < .1*b.jets[0].thrust_n
		else: max_flame = maxf(max_flame,b.f.fire)
	_check(series.stop(),"Gravação completa")
	if twins:
		_check(affected and peak>100. and b.jets[1].thrust_n>.9*b.jets[0].thrust_n,"Corte e recuperação de empuxo")
		print("JATOS pico_guinada=",peak," tracao_final=",b.thrust)
	else:
		_check(max_flame>0. and b.f.fire==0. and b.flame_s>b.rupture_s and b.extinguished_s>3.,"Queima com atraso")
		print("LINHA ruptura=",b.rupture_s," ignicao=",b.flame_s," extincao=",b.extinguished_s)


func _profile() -> void:
	var b := Lab.new()
	b.preset(5)
	var plane := LabSkin.Trainer.new()
	root.add_child(plane)
	var skin := LabSkin.new()
	skin.extract(plane)
	plane.sync(b.f,0.,false)
	var surface := skin.assemble(skin.poses(plane))
	var probe := Probe.new()
	probe.place(b)
	probe.axis = 0
	probe.sample(b,surface)
	var open := probe.visible.count(1)
	print("SONDA ar=",open," rapido=",probe.maximum)
	_check(open>0 and open<probe.COUNT and probe.visible[probe.HALF]==1,"Perfil com abertura e chapa")
	var csv := _new_file("perfil-asa")
	if csv:
		Export.write_profile(csv,probe,b.snapshot())
		_finish(csv)
	plane.free()


func _flight() -> void:
	const Sortie := preload("res://play/sortie.gd")
	const Recorder := preload("res://play/recorder.gd")
	const Files := preload("res://play/archive.gd")
	var files := Files.new()
	var s := Sortie.new(Sortie.Region.new())
	var rec := Recorder.new()
	files.demo = Files.Demo.SMOKE
	if not _check(files.restore(Files.EXAMPLE,rec,s),files.error): return
	rec.open()
	rec.seek(10*Recorder.HZ)
	var original := rec._frame.capture()
	var b := Lab.new()
	if not _check(b.sample_flight(s.f) and b.carried_line and b.f.fire>0.,"Fogo do voo"): return
	var series := LogBook.new()
	if not _check(series.start(b,folder.path_join("corte-voo")),"Início da réplica"): return
	b.valve = false
	var dry_at := -1
	for i in 4*Recorder.HZ:
		b.step(DT)
		if dry_at<0 and b.f.EngineBay.active_fraction(b.f)<=0.: dry_at = i+1
		if not series.record(b):
			_check(false,"Gravação do corte")
			break
	_check(series.stop(),"Gravar corte")
	_check(dry_at==34,"Queima residual após o corte")
	_check(is_equal_approx(b.extinguished_s,229.*DT) and b.f.fire==0. and s.f.fire>0.,"Corte aos 10 s")
	_check(rec._frame.capture()==original,"Conservar trajetória e piloto")
	print("COFRE EM VOO origem=",b.motor_origin_s," sem_queima_s=",dry_at*DT," dissipacao_s=",b.extinguished_s)
