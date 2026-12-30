# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## O caminho em segundo plano deve publicar a mesma geometria e as mesmas
## cargas que o síncrono. Nenhum erro ou cancelamento troca o corpo de prova.
const Model := preload("res://aircraft/lab_model.gd")
const ImportCAD := preload("res://aircraft/lab_model_import.gd")
const N := 34
const FACES := 2*N*N
var checks := 0
var failures := 0
var model := Model.new()
var reader := ImportCAD.new()
var paths := PackedStringArray()


func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		model.free()
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<=12: printerr("FAIL ",label," ",reader.error)


func _save(path: String, data: PackedByteArray) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	_check(file!=null,"criação da amostra")
	if not file: return
	paths.append(path)
	file.store_buffer(data)
	file.close()


func _fixtures(stem: String) -> void:
	var obj := PackedStringArray()
	var ascii := PackedStringArray(["solid placa"])
	var data := PackedByteArray()
	data.resize(84+50*FACES)
	data.encode_u32(80,FACES)
	var face := 0
	for j in N:
		for i in N:
			var a := Vector3(i*2.01347,j*1.47283,.31)
			var b := a+Vector3(2.01347,0,0)
			var c := a+Vector3(2.01347,1.47283,0)
			var d := a+Vector3(0,1.47283,0)
			for triangle in [[a,b,c],[a,c,d]]:
				ascii.append("facet normal 0 0 1\nouter loop")
				for k in 3:
					var v: Vector3 = triangle[k]
					var coords := "%.7f %.7f %.7f"%[v.x,v.y,v.z]
					obj.append("v "+coords)
					ascii.append("vertex "+coords)
					for axis in 3: data.encode_float(96+50*face+12*k+4*axis,v[axis])
				obj.append("f -3 -2 -1")
				ascii.append("endloop\nendfacet")
				face += 1
	ascii.append("endsolid")
	_save(stem+".OBJ","\n".join(obj).to_ascii_buffer())
	_save(stem+" texto.stl","\n".join(ascii).to_ascii_buffer())
	_save(stem+" binário.stl",data)
	_save(stem+" inválido.obj",("\n".join(obj)+"\nf 1 2 0\n").to_ascii_buffer())
	_save(stem+" pequeno.obj","v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n".to_ascii_buffer())


func _wait() -> void:
	var deadline := Time.get_ticks_msec()+15000
	var previous := 0.
	var valid := true
	while reader.busy() and not reader.completed() and Time.get_ticks_msec()<deadline:
		var fraction := reader.progress()
		valid = valid and fraction>=previous and fraction<=1. and not reader.status().is_empty()
		previous = fraction
		await process_frame
	_check(valid and reader.completed(),"andamento monotônico e conclusão")
	if not reader.completed(): reader.drain()


func _accept(path: String, scale: float, axes: Basis) -> void:
	var reference := Model.new()
	var previous := model.solver
	_check(reference.load_geometry(path,scale,axes),"leitor de referência")
	_check(reader.start(path,scale,axes) and reader.busy() and not reader.cancelled,"iniciar")
	_check(not reader.start(paths[3],1.,Basis.IDENTITY),"recusar segunda tarefa")
	await _wait()
	_check(model.solver==previous and reader.progress()==1.,"montagem antiga preservada até aceitar")
	var ok := reader.accept(model)
	_check(ok and not reader.busy() and not reader.completed() and not reader.accept(model),"publicação única")
	if ok:
		var a := reference.solver
		var b := model.solver
		_check(model.title==reference.title and model.bounds==reference.bounds and model.center==reference.center,
			"identificação, escala e orientação")
		var glb := path.get_extension().to_lower()=="glb"
		_check(model.get_child_count()==1 and b.face_count==(a.face_count if glb else FACES) and b.panel_count==a.panel_count,
			"uma montagem e todas as faces")
		_check(a._triangles==b._triangles and a._normals==b._normals,"triângulos de cálculo")
		_check(model.setup_id==reference.setup_id and a.geometry_id==b.geometry_id,"identidade em ambos os leitores")
		var first: MeshInstance3D = reference.get_child(0).get_child(0)
		var next: MeshInstance3D = model.get_child(0).get_child(0)
		_check(first.transform==next.transform and first.mesh.surface_get_arrays(0)==next.mesh.surface_get_arrays(0),
			"vértices, normais e pose visual")
		if glb:
			_check(_same_parts(reference),"peças, materiais e poses do GLB")
			_check(model.controls==reference.controls and model.mass_kg==reference.mass_kg and
					model.cg_local==reference.cg_local and (model.lifting==null)==(reference.lifting==null),"ficha e comandos")
			if not reference.controls.is_empty():
				_check(reference.set_controls(.5,.2,-.8,.1) and model.set_controls(.5,.2,-.8,.1) and
						model.solver._triangles==reference.solver._triangles,"articulação após a leitura")
				a = reference.solver
				b = model.solver
		for wind in [Vector3.UP,Vector3.BACK,Vector3(.3,.1,-.7),Vector3.LEFT]:
			a.evaluate(wind*21.,1.18)
			b.evaluate(wind*21.,1.18)
			_check(a.force==b.force and a.moment==b.moment and a.projected_area==b.projected_area,
				"cargas e área projetada")
			if reference.lifting and model.lifting:
				reference.lifting.evaluate(wind*21.,1.18,Vector4.ZERO)
				model.lifting.evaluate(wind*21.,1.18,Vector4.ZERO)
				_check(reference.lifting.force==model.lifting.force and reference.lifting.moment==model.lifting.moment,
						"linha sustentadora da ficha")
	reference.free()


func _same_parts(reference: Model) -> bool:
	var source := reference._mount
	var target := model._mount
	if source.get_child_count()!=target.get_child_count() or source.transform!=target.transform: return false
	for i in source.get_child_count():
		var a: MeshInstance3D = source.get_child(i)
		var b: MeshInstance3D = target.get_child(i)
		if a.transform!=b.transform or a.mesh.get_surface_count()!=b.mesh.get_surface_count(): return false
		for j in a.mesh.get_surface_count():
			if a.mesh.surface_get_arrays(j)!=b.mesh.surface_get_arrays(j): return false
			var m := a.get_active_material(j) as BaseMaterial3D
			var n := b.get_active_material(j) as BaseMaterial3D
			if not m or not n or m.albedo_color!=n.albedo_color or m.metallic!=n.metallic or m.roughness!=n.roughness: return false
	return true


func _static_profile(file: String) -> void:
	# Mesma ficha do planador, com as dobradiças retiradas. O corpo rígido
	# percorre as etapas de conversão em lotes e calibração na tarefa.
	var raw := FileAccess.get_file_as_bytes("res://art/plane/planador.glb")
	var end := raw.decode_u32(12)+20
	var body: Dictionary = JSON.parse_string(raw.slice(20,end).get_string_from_utf8())
	for node in body.nodes: node.erase("extras")
	for wing in body.asset.extras.sdv_aero.surfaces: wing.erase("controls")
	preload("res://tests/lab_model_test.gd")._write(file,body,raw.slice(end+8),false)
	paths.append(file)
	await _accept(file,.77,Basis(Vector3(.6,.4,.1).normalized(),.35))
	_check(model.controls.is_empty() and model.lifting!=null,"ficha sem peças móveis")
	var previous := model.solver
	body.asset.extras.sdv_aero.mass_kg = -1
	preload("res://tests/lab_model_test.gd")._write(file,body,raw.slice(end+8),false)
	_check(not model.load_glb(file) and reader.start(file,1.,Basis.IDENTITY),"ficha inválida")
	await _wait()
	_check(not reader.accept(model) and reader.error==model.error and model.solver==previous,
			"aviso da ficha e retenção da geometria anterior")


func _glb(stem: String) -> void:
	var path := "res://art/plane/pilot.glb"
	_check(ImportCAD.is_large(path) and not ImportCAD.is_large("res://art/plane/visitante.glb"),"limiar dos GLB")
	await _accept(path,.87,Basis(Vector3(.2,.5,.1).normalized(),.7))
	await _static_profile(stem+" rígido.glb")
	await _accept("res://art/plane/planador.glb",1.,Basis.IDENTITY)
	var original := model.solver
	var branch := model._mount
	for milestone in [0.,.42,.56,1.]:
		_check(reader.start(path,1.,Basis.IDENTITY),"reiniciar GLB")
		var deadline := Time.get_ticks_msec()+15000
		while reader.progress()<milestone and not reader.completed() and Time.get_ticks_msec()<deadline:
			await process_frame
		if milestone==0.: reader.drain()
		else:
			reader.cancel()
			await _wait()
			_check(not reader.accept(model),"cancelamento no GLB")
		_check(reader.cancelled and not reader.busy() and model._mount==branch and model.solver==original,
				"preservar planador após cancelamento")
	var invalid := stem+" incompleto.glb"
	_save(invalid,FileAccess.get_file_as_bytes(path).slice(0,ImportCAD.LIMIT+1))
	_check(ImportCAD.is_large(invalid) and not model.load_glb(invalid),"GLB truncado")
	var warning := model.error
	_check(reader.start(invalid,1.,Basis.IDENTITY),"iniciar com conteúdo inválido")
	await _wait()
	_check(not reader.accept(model) and reader.error==warning and not warning.is_empty() and model.solver==original,
			"mesma validação e mesmo aviso sem trocar a montagem")
	_check(not reader.start("res://../outro.glb",1.,Basis.IDENTITY),"origem GLB inválida")


func _interrupt() -> void:
	var previous := model.solver
	var previous_node := model.get_child(0)
	for phase in 3:
		_check(reader.start(paths[0],1.,Basis.IDENTITY),"reinício")
		if phase==2:
			reader.drain()
		else:
			if phase==1: await _wait()
			reader.cancel()
			_check(reader.busy() and not reader.start(paths[2],1.,Basis.IDENTITY),"cancelamento sem sobreposição")
			if phase==0: await _wait()
			_check(not reader.accept(model),"não instalar mesmo com resultado disponível")
		_check(reader.cancelled and not reader.busy() and model.solver==previous,"cancelamento ou encerramento")
	_check(not reader.start(paths[0],NAN,Basis.IDENTITY) and not reader.error.is_empty(),"escala inválida")
	_check(not reader.start(paths[0],1.,Basis.from_scale(Vector3.ZERO)),"eixos singulares")
	_check(not reader.start("../teste.obj",1.,Basis.IDENTITY),"caminho inválido")
	_check(reader.start(paths[3],1.,Basis.IDENTITY),"aceitar leitura antes de verificar o conteúdo")
	await _wait()
	_check(not reader.accept(model) and not reader.cancelled and not reader.error.is_empty(),"erro do leitor")
	_check(model.solver==previous and model.get_child(0)==previous_node,"falha preserva modelo e superfície")
	reader.drain()


func _run() -> void:
	var dir := ProjectSettings.globalize_path("res://../.cache/ciclo03/perf/modelos").simplify_path()
	var stem := dir.path_join("ensaio assíncrono %d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(dir)==OK: _fixtures(stem)
	_check(paths.size()==5,"amostras prontas")
	if paths.size()==5:
		for i in 5: _check(ImportCAD.is_large(paths[i])==(i<4),"limiar do leitor")
		await _accept(paths[0],.01,Basis.IDENTITY)
		await _interrupt()
		await _accept(paths[1],.0254,Basis(Vector3.RIGHT,-PI*.5))
		await _accept(paths[2],.001,Basis(Vector3.UP,.37))
		await _glb(stem)
		var solver: WeakRef = weakref(model.solver)
		model.unmount()
		await process_frame
		_check(model.get_child_count()==0 and not solver.get_ref(),"liberação da última montagem")
	reader.drain()
	model.free()
	for file in paths: _check(DirAccess.remove_absolute(file)==OK,"limpeza da amostra")
	print("CAD_IMPORT checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
