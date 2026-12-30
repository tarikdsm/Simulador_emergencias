# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Perfis e seções na saída de um turbojato e depois da troca para
## hélice. Usar os mesmos sensores para detectar dados remanescentes.
const Tunnel := preload("res://sim/tunnel.gd")
const Probe := preload("res://sim/flow_probe.gd")
const Slice := preload("res://sim/flow_slice.gd")
const Volume := preload("res://sim/flow_volume.gd")
const Export := preload("res://play/cut_export.gd")
const PROFILE := "i,visivel,x_m,y_m,z_m,vx_ms,vy_ms,vz_ms,v_ms,q_local_pa"
const SECTION := "plano,i,j,visivel,x_m,y_m,z_m,vx_ms,vy_ms,vz_ms,v_ms,q_local_pa,rho_kg_m3,vx_livre_ms,vy_livre_ms,vz_livre_ms,tempo_s"
const PROJECTED := ",nx,ny,nz,dx_m,dy_m,dz_m,iteracoes,desequilibrio_inicial,desequilibrio_final,saldo_m3s,vazao_imposta_m3s,vx_inicial_ms,vy_inicial_ms,vz_inicial_ms"
const LOCAL := ",rho_local_kg_m3"
var folder := ""
var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args:
		quit(2)
		return
	folder = "res://../.cache/flow-csv-%d" % OS.get_process_id()
	for arg in args:
		if arg.begins_with("--out="): folder = arg.trim_prefix("--out=")
	folder = ProjectSettings.globalize_path(folder)
	_check(DirAccess.make_dir_recursive_absolute(folder)==OK,"pasta de ensaios")
	var b := Tunnel.new()
	var probe := Probe.new()
	var cut := Slice.new()
	b.preset(0)
	for drive: int in [Tunnel.SINGLE_JET,Tunnel.PISTON]:
		b.set_drive(drive)
		var jet := drive==Tunnel.SINGLE_JET
		probe.place(b,-1)
		probe.axis = 2
		probe.sample(b)
		cut.begin(b,probe.point,probe.width,0)
		cut.advance(Slice.W)
		_check(probe.visible[Probe.HALF] and (not jet or not probe.visible[0]),"bocal e interior")
		var uniform := not jet
		_check(probe.density.is_empty()==uniform and cut.density.is_empty()==uniform,"troca de propulsor")
		if jet:
			var engine := b.jets[0]
			var expected := engine.exit_pa/(Tunnel.Air.R*engine.exhaust_k)
			_check(expected<b.rho and absf(probe.density_at(Probe.HALF)-expected)<1.e-6,"densidade de saída")
			_check(cut.density_at(cut.index(Slice.MID))==probe.density_at(Probe.HALF),"centro da seção")
		_check(_profile(b,probe,jet),"perfil da sonda em "+probe.name_)
		_check(_section(b,cut,jet),"corte inicial em "+probe.name_)
		if jet and "--volume" in args:
			var volume := Volume.new(cut)
			volume.run()
			_check(volume.result!=null,"volume do turbojato "+volume.error)
			if volume.result:
				_check(_section(b,volume.result,true,volume),"corte projetado com velocidade e densidade")
	print("FLOW_CSV checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))


func _sample(row: PackedStringArray, at: int, valid: int, velocity: Vector3, rho: float, jet: bool) -> bool:
	if row[at]!=str(valid): return false
	if not valid:
		for j in range(at+4,at+9):
			if not row[j].is_empty(): return false
		return not jet or row[-1].is_empty()
	var k := at+4
	var v := Vector3(row[k].to_float(),row[k+1].to_float(),row[k+2].to_float())
	if v.distance_to(velocity)>1.e-6 or absf(row[k+3].to_float()-v.length())>1.e-5: return false
	if absf(row[k+4].to_float()-.5*rho*v.length_squared())>1.e-5: return false
	return not jet or absf(row[-1].to_float()-rho)<1.e-7


func _profile(b: Tunnel, probe: Probe, jet: bool) -> bool:
	var path := folder.path_join("perfil-%d.csv" % b.drive)
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file: return false
	var values := b.snapshot()
	Export.write_profile(file,probe,values)
	file.close()
	file = FileAccess.open(path,FileAccess.READ)
	if not file: return false
	var header := file.get_csv_line()
	var fields := PROFILE + "," + ",".join(PackedStringArray(values.keys()))
	if ",".join(header)!=fields+(LOCAL if jet else ""): return false
	var ref := header.find("rho")
	if ref<0: return false
	for i in Probe.COUNT:
		var row := file.get_csv_line()
		if row.size()!=header.size() or row[0].to_int()!=i or absf(row[ref].to_float()-b.rho)>1.e-8: return false
		if not _sample(row,1,probe.visible[i],probe.samples[i],probe.density_at(i),jet): return false
	return file.get_position()==file.get_length()


func _section(b: Tunnel, cut: Slice, jet: bool, volume: Volume = null) -> bool:
	var writer := Export.new()
	writer.folder = folder
	writer.cut = cut
	writer.volume = volume
	writer.depth = Volume.MIDDLE
	writer.wind = b.wind
	writer.elapsed = b.elapsed
	writer.run()
	if not writer.error.is_empty() or writer.vtk.is_empty()!=(volume==null): return false
	var file := FileAccess.open(folder.path_join(writer.filename),FileAccess.READ)
	if not file: return false
	var header := file.get_csv_line()
	if ",".join(header)!=SECTION+(PROJECTED if volume else "")+(LOCAL if jet else ""): return false
	var old := header.find("vx_inicial_ms")
	for k in Slice.W*Slice.H:
		var row := file.get_csv_line()
		if row.size()!=header.size() or k!=row[1].to_int()+Slice.W*row[2].to_int(): return false
		if absf(row[12].to_float()-b.rho)>1.e-8: return false
		if not _sample(row,3,cut.mask[k],cut.flow[k],cut.density_at(k),jet): return false
		if volume and volume.source.mask[k]:
			var before := Vector3(row[old].to_float(),row[old+1].to_float(),row[old+2].to_float())
			if before.distance_to(volume.source.flow[k])>1.e-6: return false
	return file.get_position()==file.get_length()
