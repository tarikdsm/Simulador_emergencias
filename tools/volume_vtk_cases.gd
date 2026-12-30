# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Gerador de pares e dados de referência para check_volume_vtk.py.
## Executar com a raiz do projeto Godot em game/, sem renderização.
const Export := preload("res://play/cut_export.gd")
const Volume := preload("res://sim/flow_volume.gd")
const Slice := preload("res://sim/flow_slice.gd")
const Tunnel := preload("res://sim/tunnel.gd")
const Probe := preload("res://sim/flow_probe.gd")
const LabSkin := preload("res://aircraft/lab_skin.gd")
const CASES := {Tunnel.PISTON:"helice", Tunnel.SINGLE_JET:"jato", Tunnel.TWIN_JET:"duplo"}


func _initialize() -> void:
	var output := ""
	for item in OS.get_cmdline_user_args():
		if item.begins_with("--out="): output = item.trim_prefix("--out=")
	if output.is_empty():
		quit(2)
		return
	_run.call_deferred(output)


func _run(output: String) -> void:
	var model := LabSkin.Trainer.new()
	root.add_child(model)
	var skin := LabSkin.new()
	skin.extract(model)
	for drive: int in CASES:
		var bench := Tunnel.new()
		bench.preset(0)
		bench.set_drive(drive)
		model.sync(bench.f,0.,false)
		var surface := skin.assemble(skin.poses(model))
		var probe := Probe.new()
		probe.place(bench,-1)
		probe.axis = 2
		probe.sample(bench,surface)
		var folder := output.path_join(CASES[drive])
		if DirAccess.make_dir_recursive_absolute(folder)!=OK or not _profile(folder,bench,probe):
			printerr("Falha ao gravar o perfil em ",folder)
			quit(1)
			return
		for direction in 3:
			var cut := Slice.new()
			cut.begin(bench,probe.point,probe.width,direction,surface)
			cut.advance(Slice.W)
			if not _export(folder,bench,cut):
				printerr("Falha na orientação ",direction," em ",folder)
				quit(1)
				return
	model.free()
	quit()


func _profile(folder: String, bench: Tunnel, probe: Probe) -> bool:
	var path := folder.path_join("sonda.csv")
	if FileAccess.file_exists(path): return false
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file: return false
	Export.write_profile(file,probe,bench.snapshot())
	file.flush()
	return file.get_error()==OK


func _export(folder: String, bench: Tunnel, cut: Slice) -> bool:
	var volume := Volume.new(cut)
	volume.run()
	if not volume.result:
		printerr(volume.error)
		return false
	var writer := Export.new()
	writer.cut = volume.result
	writer.volume = volume
	writer.depth = Volume.MIDDLE
	writer.wind = bench.wind
	writer.elapsed = bench.elapsed
	writer.folder = folder
	writer.run()
	if not writer.error.is_empty():
		printerr(writer.error)
		return false
	# Ler diretamente da grade com halo. Não usar os índices, as máscaras
	# ou os vetores reordenados pelos exportadores de CSV e VTI.
	var grid := volume.grid
	var reference := PackedFloat32Array()
	var local := not grid.density.is_empty()
	for z in grid.n.z:
		for y in grid.n.y:
			for x in grid.n.x:
				var i := grid.index(x,y,z)
				var valid := grid.cell[i]==1
				var v := grid.velocity(i) if valid else Vector3.ZERO
				var rho := grid.density[i] if local else bench.rho
				reference.append(v.x)
				reference.append(v.y)
				reference.append(v.z)
				reference.append(rho if valid else 0.)
	var file := FileAccess.open(folder.path_join(writer.vtk.get_basename()+".raw"),FileAccess.WRITE)
	if not file or not file.store_buffer(reference.to_byte_array()): return false
	file.flush()
	print("VTI ",CASES[bench.drive]," ",cut.plane," ",writer.vtk)
	return file.get_error()==OK
