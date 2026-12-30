# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Amostras sintéticas locais. A execução não precisa de um modelador 3D.
const Model := preload("res://aircraft/lab_model.gd")
const Cad := preload("res://aircraft/lab_model_cad.gd")
const PLATE := "v 0 0 0\nv 2 0 0\nv 2 1 0\nv 0 1 0\n"
const FACE := "f 1 2 3 4\n"
const TRI := "facet normal 0 0 1\nouter loop\nvertex 0 0 0\nvertex 2E0 0 0\nvertex 2 1 0\nendloop\nendfacet\n"
const SECOND := "facet normal 0 0 0\nouter loop\nvertex 0 0 0\nvertex 2 1 0\nvertex 0 1 0\nendloop\nendfacet\n"
var checks := 0
var failures := 0
var obj := ""
var stl := ""
var model := Model.new()


func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		printerr("Use -- --test para criar os arquivos temporários em .cache.")
		model.free()
		quit(2)
		return
	var folder := ProjectSettings.globalize_path("res://../.cache/ciclo03/modelos-qa")
	var stem := "peça de teste %d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	obj = folder.path_join(stem+".OBJ")
	stl = folder.path_join(stem+".stl")
	if DirAccess.make_dir_recursive_absolute(folder)==OK:
		_obj()
		_stl()
		_invalid()
		_check(DirAccess.remove_absolute(obj)==OK and DirAccess.remove_absolute(stl)==OK,"limpeza dos arquivos")
	else:
		_check(false,"pasta temporária")
	model.free()
	print("CAD_MODELS checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<=15: printerr("FAIL ",label," ",model.error)


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	_check(file!=null,"gravação da amostra")
	if file:
		file.store_buffer(bytes)
		file.close()


func _plate(path: String, unit := 1.0, rotate := false) -> void:
	var basis := Basis(Vector3.RIGHT,-PI*.5) if rotate else Basis.IDENTITY
	var ok := model.load_geometry(path,unit,basis)
	_check(ok and model.error.is_empty() and model.get_child_count()==1,"abertura "+path.get_extension())
	if not ok: return
	var size := Vector3(2,0,1) if rotate else Vector3(2,1,0)
	_check(model.bounds.size.distance_to(size)<.0001 and model.center.length()<.0001,"escala, eixos e caixa")
	_check(model.solver.face_count==2 and absf(model.diameter-2.)<.0001,"triângulos e extensão")
	var item := model.get_child(0).get_child(0) as MeshInstance3D
	var mat := item.get_active_material(0) as BaseMaterial3D
	_check(mat and mat.cull_mode==BaseMaterial3D.CULL_DISABLED and not mat.albedo_texture,"faces sem dependências")
	var normals: PackedVector3Array = item.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	_check(normals.size()==6 and absf(normals[0].length()-1.)<.001,"normais recalculadas")
	var wind := Vector3.UP if rotate else Vector3.BACK
	model.solver.evaluate(wind*10.,1.225)
	_check(model.solver.force.distance_to(wind*156.8)<.002,"força de 156,8 N")
	_check(model.solver.moment.length()<.001 and absf(model.solver.projected_area-2.)<.0001,"momento e área")
	model.solver.evaluate(Vector3.RIGHT*10.,1.225)
	_check(model.solver.force.length()<.001,"perfil da placa")


func _obj() -> void:
	var source := "\ufeff# Placa de dois metros\r\nmtllib ignorado.mtl\r\no Placa\r\n"
	source += "v 0 0 0 1\nv 2000 0 0 1 0 0\nv\t2000\t1000\t0\nv 0 1000 0\n"
	source += "vt 0 0\nvt 1 0\nvt 1 1\nvt 0 1\nvn 0 0 1\ng painel\ns off\nusemtl cor\n"
	source += "f -4/-4/1 -3/-3/1 -2/-2/1 -1/-1/1 # quadrilátero\n"
	_write(obj,source.to_utf8_buffer())
	_plate(obj,.001)
	_plate(obj,.001,true)
	_write(obj,(PLATE+"vn 0 0 1\nf 1//1 2//1 \\\n3//1 4//1").to_utf8_buffer())
	_plate(obj)
	_write(obj,(PLATE+"f 1 2 3\nf 1 3 4\n").to_utf8_buffer())
	_plate(obj)
	var hollow := "v 0 0 0\nv 3 0 0\nv 3 3 0\nv 2 3 0\nv 2 1 0\nv 1 1 0\nv 1 3 0\nv 0 3 0\n"
	for face in ["f 1 2 3 4 5 6 7 8 1","f 8 7 6 5 4 3 2 1"]:
		_write(obj,(hollow+face).to_utf8_buffer())
		_check(model.load_geometry(obj) and model.solver.face_count==6,"polígono côncavo")
		model.solver.evaluate(Vector3.BACK*10.,1.225)
		_check(absf(model.solver.projected_area-7.)<.001,"área recortada em U")
		var p := Vector3.UP*.5
		_check(model.solver.surface.first_hit(p+Vector3.FORWARD,p+Vector3.BACK).is_empty(),"abertura em U preservada")


static func _binary() -> PackedByteArray:
	var data := "solid texto em cabecalho binario".to_ascii_buffer()
	data.resize(84+2*50)
	data.encode_u32(80,2)
	var vertices := [Vector3.ZERO,Vector3(2000,0,0),Vector3(2000,1000,0),
		Vector3.ZERO,Vector3(2000,1000,0),Vector3(0,1000,0)]
	for i in 2:
		var base := 84+i*50
		for j in 3:
			for k in 3:
				data.encode_float(base+12+12*j+4*k,vertices[i*3+j][k])
		data.encode_u16(base+48,0x801f)
	return data


func _stl() -> void:
	var text := "solid primeiro\n"+TRI+"endsolid primeiro\nsolid segundo\n"+SECOND+"endsolid segundo\n"
	_write(stl,text.replace("\n","\r\n").to_utf8_buffer())
	_plate(stl)
	_write(stl,("solid\n"+TRI+SECOND+"endsolid").to_upper().to_utf8_buffer())
	_plate(stl,1.,true)
	var data := _binary()
	_write(stl,data)
	_plate(stl,.001)
	data[0] = 0
	_write(stl,data)
	_plate(stl,.001,true)


func _reject(path: String, label: String, unit := 1.0, rotation := Basis.IDENTITY) -> void:
	var before := model.solver
	var old_title := model.title
	var rejected := not model.load_geometry(path,unit,rotation)
	_check(rejected and not model.error.is_empty() and before==model.solver and old_title==model.title,label)


func _invalid() -> void:
	for path in ["foo.obj","//servidor/teste.stl","res://../a.obj","user:///a.stl","https://example.invalid/a.obj","a.step"]:
		_reject(path,"origem ou extensão inválida")
	for value in [0.,-1.,INF,NAN]:
		_reject(stl,"escala inválida",value)
	_reject(stl,"eixos singulares",.001,Basis.from_scale(Vector3(0,1,1)))
	_reject(stl,"cisalhamento",.001,Basis(Vector3.RIGHT,Vector3(1,1,0),Vector3.BACK))
	_check(not model.load_glb(stl),"método GLB continua restrito a GLB")
	for source in ["","# vazio","v NaN 0 0\nf 1 2 3","v 2e99 0 0\nf 1 2 3","call outro.obj",
			PLATE+"f 0 1 2",PLATE+"f -5 -2 -1",PLATE+"f 1 2 5",PLATE+"f 1 2 3/1",
			PLATE+"f 1//2 2//2 3//2",PLATE+"f 1 3 2 4",PLATE+"f 1 1 1",PLATE+"f 1 2",
			PLATE+"f 1 2 3 4/5/6/7",PLATE+"f "+"1 ".repeat(257),PLATE+FACE+"#".repeat(Cad.MAX_LINE+1)]:
		_write(obj,source.to_utf8_buffer())
		_reject(obj,"OBJ inválido")
	for source in ["solid teste\n"+TRI,"solid\n"+TRI.replace("endloop","")+"endsolid",
			"solid\n"+TRI.replace("2E0","inf")+"endsolid","solid\nendsolid"]:
		_write(stl,source.to_utf8_buffer())
		_reject(stl,"STL ASCII inválido")
	var data := _binary()
	_write(stl,data.slice(0,data.size()-1))
	_reject(stl,"STL binário truncado")
	data.encode_float(96,NAN)
	_write(stl,data)
	_reject(stl,"vértice não finito")
	data.encode_u32(80,0xffffffff)
	_write(stl,data)
	_reject(stl,"número de triângulos inválido")
