# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## O campo sintético codifica cada posição nas próprias componentes.
## Conferir a ordem de leitura do VTK sem resolver de novo o escoamento.
const Writer := preload("res://play/volume_export.gd")
const Volume := preload("res://sim/flow_volume.gd")
const Slice := preload("res://sim/flow_slice.gd")
const CENTER := Vector3(-3.25,.8125,.125)
const STEP := .03125
const RHO := 1.125
const SIZES := [Vector3i(25,49,97),Vector3i(97,49,25),Vector3i(97,25,49)]
const SPACING := [Vector3(2,1,1)*STEP,Vector3(1,1,2)*STEP,Vector3(1,2,1)*STEP]
const COUNT := 118825
var checks := 0
var failures := 0
var folder := ""


func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	folder = "res://../.cache/volume-export-%d" % OS.get_process_id()
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--out="): folder = opt.trim_prefix("--out=")
	for plane in 3: _exercise(plane)
	_exercise(1,true)
	print("VOLUME_EXPORT checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL ",label)


func _density(d: Vector3) -> float:
	return .75+.0625*d.x+.125*d.y+.03125*d.z


func _fixture(plane: int, local: bool) -> Volume:
	var source := Slice.new()
	source.step = STEP
	source.plane = plane
	source.center = CENTER
	source.rho = RHO
	var v := Volume.new(source)
	v.grid.n = SIZES[plane]
	v.grid.dx = SPACING[plane]
	v.origin = CENTER-Vector3(v.grid.n-Vector3i.ONE)*v.grid.dx*.5
	for depth in 25:
		var p: Vector3 = CENTER+Slice.NORMAL[plane]*(depth-12)*2.*STEP
		var layer := v._layer(p)
		var base := v._layer(p)
		if local:
			layer.density.resize(Slice.W*Slice.H)
			base.density.resize(Slice.W*Slice.H)
		for j in Slice.H:
			for i in Slice.W:
				var k := i+j*Slice.W
				var d := layer.position(i,j)-CENTER
				# Um bloco opaco e uma cavidade separada do ar exterior.
				# A amostra central é ar parado, embora tenha vetor nulo.
				if d.x<-.5 and d.z>.125: continue
				if local: base.density[k] = _density(d)
				base.add_value(k,Vector3(d.z,1.-d.x,d.y))
				if d.y>.375 and d.z<-.125: continue
				if local: layer.density[k] = _density(d)
				layer.add_value(k,Vector3(4.*d.x,-d.y,8.*d.z))
		v.sections.append(layer)
		v.bases.append(base)
	v.source = v.bases[12]
	v.result = v.sections[12]
	return v


func _read(path: String, v: Volume) -> Dictionary:
	var xml := XMLParser.new()
	_check(xml.open(path)==OK,"abrir XML")
	var key := ""
	var result := {}
	var n := v.grid.n
	var extent := "0 %d 0 %d 0 %d" % [n.x-1,n.y-1,n.z-1]
	var closed := false
	var reference := false
	var size := 0
	var valid := true
	while xml.read()==OK:
		match xml.get_node_type():
			XMLParser.NODE_ELEMENT:
				match xml.get_node_name():
					"VTKFile":
						_check(xml.get_named_attribute_value("type")=="ImageData" and
							xml.get_named_attribute_value("byte_order")=="LittleEndian" and
							xml.get_named_attribute_value("header_type")=="UInt32","formato e ordem de bytes")
					"ImageData":
						_check(xml.get_named_attribute_value("WholeExtent")==extent,"extensão XYZ")
						for attr in ["Origin","Spacing"]:
							var values := xml.get_named_attribute_value(attr).split_floats(" ")
							var wanted := v.origin if attr=="Origin" else v.grid.dx
							_check(values.size()==3 and Vector3(values[0],values[1],values[2])==wanted,attr)
					"Piece": _check(xml.get_named_attribute_value("Extent")==extent,"peça única")
					"PointData":
						_check(xml.get_named_attribute_value("Vectors")=="velocidade_ms" and
							xml.get_named_attribute_value("Scalars")=="rapidez_ms","campos ativos")
					"DataArray":
						key = xml.get_named_attribute_value("Name")
						if key=="rho_kg_m3": continue
						var mask := key.begins_with("ar")
						var components := 3 if key.begins_with("velocidade") else 1
						size = COUNT*components*(1 if mask else 4)
						_check(xml.get_named_attribute_value("format")=="binary" and
							xml.get_named_attribute_value("type")==("UInt8" if mask else "Float32") and
							xml.get_named_attribute_value("NumberOfComponents")==str(components),key)
			XMLParser.NODE_TEXT:
				if key.is_empty(): continue
				if key=="rho_kg_m3":
					reference = xml.get_node_data().to_float()==RHO
				else:
					var bytes := Marshalls.base64_to_raw(xml.get_node_data())
					if bytes.size()!=size+4 or bytes.decode_u32(0)!=size or result.has(key): valid = false
					result[key] = bytes.slice(4)
				key = ""
			XMLParser.NODE_ELEMENT_END:
				if xml.get_node_name()=="VTKFile": closed = true
	var local := not v.source.density.is_empty()
	_check(reference and result.has("rho_local_kg_m3")==local,"densidades de referência e local")
	_check(closed and valid and result.size()==(7 if local else 6),"blocos completos sem colisão")
	return result if valid else {}


func _values(data: Dictionary, v: Volume) -> bool:
	for key in ["velocidade_ms","velocidade_inicial_ms","ar","ar_inicial","q_local_pa","rapidez_ms"]:
		if not data.has(key): return false
	var current := (data.velocidade_ms as PackedByteArray).to_float32_array()
	var initial := (data.velocidade_inicial_ms as PackedByteArray).to_float32_array()
	var pressure := (data.q_local_pa as PackedByteArray).to_float32_array()
	var speed := (data.rapidez_ms as PackedByteArray).to_float32_array()
	var air: PackedByteArray = data.ar
	var old: PackedByteArray = data.ar_inicial
	var local := data.has("rho_local_kg_m3")
	var density := PackedFloat32Array()
	if local: density = (data.rho_local_kg_m3 as PackedByteArray).to_float32_array()
	var k := 0
	for z in v.grid.n.z:
		for y in v.grid.n.y:
			for x in v.grid.n.x:
				var d := v.origin+v.grid.dx*Vector3(x,y,z)-CENTER
				var a := not (d.x<-.5 and d.z>.125)
				var b := a and not (d.y>.375 and d.z<-.125)
				if old[k]!=int(a) or air[k]!=int(b): return false
				var u := Vector3(4.*d.x,-d.y,8.*d.z) if b else Vector3.ZERO
				var raw := Vector3(d.z,1.-d.x,d.y) if a else Vector3.ZERO
				var t := 3*k
				if Vector3(current[t],current[t+1],current[t+2])!=u: return false
				if Vector3(initial[t],initial[t+1],initial[t+2])!=raw: return false
				var rho := _density(d) if local else RHO
				if local and density[k]!=(rho if b else 0.): return false
				if not is_equal_approx(speed[k],u.length()) or not is_equal_approx(pressure[k],.5*rho*u.length_squared()): return false
				k += 1
	return k==COUNT


func _exercise(plane: int, local := false) -> void:
	var v := _fixture(plane,local)
	var destination := folder.path_join("grade-local.vti" if local else "grade-%d.vti" % plane)
	var writer := Writer.new()
	var start := Time.get_ticks_usec()
	var task := WorkerThreadPool.add_task(writer.save.bind(v,destination))
	_check(task>=0 and WorkerThreadPool.wait_for_task_completion(task)==OK,"exportar em segundo plano")
	_check(not writer.path.is_empty() and writer.error.is_empty(),"gravar o volume "+writer.error)
	if writer.path.is_empty(): return
	var path := writer.path
	var file := FileAccess.open(path,FileAccess.READ)
	if not file:
		_check(false,"arquivo final")
		return
	var bytes := file.get_length()
	file.close()
	print("VTI plane=",plane," points=",COUNT," bytes=",bytes," ms=",(Time.get_ticks_usec()-start)*.001)
	var extra := 4*ceili((COUNT*4+4)/3.) if local else 0
	_check(bytes>5300000+extra and bytes<5500000+extra and not FileAccess.file_exists(path+".tmp"),"tamanho e publicação")
	_check(_values(_read(path,v),v),"vetores, máscaras, velocidades e q em todos os pontos")
	if local:
		var k := v.result.index(Slice.MID)
		for invalid: float in [NAN,INF,0.,-1.]:
			v.result.density[k] = invalid
			_check(not writer.save(v,path),"densidade local inválida em ar parado")
		v.result.density[k] = _density(Vector3.ZERO)
		v.result.density.resize(Slice.W)
		_check(not writer.save(v,path),"densidade local truncada")
		return
	if plane!=0: return
	var first := FileAccess.get_file_as_bytes(path)
	_check(writer.save(v,path) and writer.path!=path and FileAccess.get_file_as_bytes(path)==first and
		FileAccess.get_file_as_bytes(writer.path)==first,"repetição sem substituir o arquivo")
	_check(not writer.save(v,path.get_basename()+".csv"),"não gravar VTK sobre CSV")
	_check(not writer.save(null,path) and writer.path.is_empty() and not writer.error.is_empty(),"volume ausente")
	v.grid.n.x += 1
	_check(not writer.save(v,path),"dimensões inconsistentes")
	v.grid.n.x -= 1
	var step := v.grid.dx
	v.grid.dx.x = 0.
	_check(not writer.save(v,path),"passo nulo")
	v.grid.dx = step
	v.sections[0].flow[0] = Vector3(NAN,0.,0.)
	v.sections[0].mask[0] = 1
	_check(not writer.save(v,path),"vetor não finito")
	v.bases[1].mask.clear()
	_check(not writer.save(v,path),"máscara truncada")
	v.sections.pop_back()
	_check(not writer.save(v,path),"volume incompleto")
