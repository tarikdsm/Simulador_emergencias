# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Leitura local de geometria estática. Os arquivos auxiliares de OBJ
## são ignorados. A unidade e a orientação pertencem à montagem.
const Aero := preload("res://sim/mesh_aero.gd")
const MAX_BYTES := 32*1024*1024
const MAX_LINE := 16*1024
const MAX_LINES := 8*Aero.MAX_FACES+8192
const MAX_POLYGON := 256
const MAX_COORD := 1.e8

var error := ""
var _data := PackedByteArray()
var _offset := 0
var _line := 0
var _separator := 10
var _faces := PackedVector3Array()
var _normals := PackedVector3Array()
var _count := 0


static func local_path(path: String) -> String:
	var local := path.replace("\\","/")
	if local.get_extension().to_lower() not in ["obj","stl"] or local.begins_with("//") or not local.is_absolute_path(): return ""
	if local.begins_with("res://") or local.begins_with("user://"):
		var relative := local.substr(local.find("://")+3)
		if ".." in relative.split("/") or relative.begins_with("/") or relative.contains(":"): return ""
	elif local.contains("://") or local.substr(2).contains(":"):
		return ""
	return local


## O leitor síncrono e a tarefa de importação têm as mesmas validações.
func read(path: String) -> MeshInstance3D:
	return build() if decode(path) else null


func decode(path: String) -> bool:
	error = "Escolha um arquivo OBJ ou STL local."
	var local := local_path(path)
	if local.is_empty(): return false
	var ext := local.get_extension().to_lower()
	error = "Não foi possível ler o modelo."
	var file := FileAccess.open(local,FileAccess.READ)
	if not file: return false
	var size := file.get_length()
	if size<=0 or size>MAX_BYTES:
		error = "Use um OBJ ou STL de até 32 MiB com faces."
		return false
	_data = file.get_buffer(size)
	file.close()
	if _data.size()!=size: return false
	error = ""
	_faces.clear()
	_normals.clear()
	_count = 0
	_offset = 0
	_line = 0
	# O cabeçalho binário é livre e também pode começar por "solid".
	if ext=="stl" and size>=84 and 84+50*_data.decode_u32(80)==size:
		if not _binary(_data.decode_u32(80)): return false
	else:
		if _data.find(0)!=-1:
			error = "STL binário truncado ou com contagem inválida." if ext=="stl" else "Use OBJ em texto."
			return false
		if _data.size()>=3 and _data[0]==239 and _data[1]==187 and _data[2]==191: _offset = 3
		_separator = 13 if _data.find(10)<0 else 10
		if ext=="obj":
			if not _obj(): return false
		elif not _ascii(): return false
	if _faces.is_empty():
		error = "O modelo não contém triângulos com área."
		return false
	_data.clear()
	return true


func prepare_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _faces
	arrays[Mesh.ARRAY_NORMAL] = _normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


func build(prepared: ArrayMesh = null) -> MeshInstance3D:
	var mesh := prepared if prepared else prepare_mesh()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a0b6bd")
	material.roughness = .72
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,material)
	var item := MeshInstance3D.new()
	item.mesh = mesh
	return item


func _fail(detail: String) -> bool:
	error = ("Linha %d · " % _line if _line>0 else "")+detail
	return false


## Leitores em segundo plano podem comunicar avanço e interrupção.
func _reading(_fraction: float) -> bool:
	return true


func _next(obj := false) -> PackedStringArray:
	var text := ""
	while _offset<_data.size():
		_line += 1
		if _line%2048==0 and not _reading(float(_offset)/_data.size()):
			_fail("Leitura cancelada.")
			return PackedStringArray()
		var end := _data.find(_separator,_offset)
		if end<0: end = _data.size()
		if _line>MAX_LINES or end-_offset+text.length()>MAX_LINE:
			_fail("Texto muito longo. Triangule e simplifique a malha.")
			return PackedStringArray()
		var raw := _data.slice(_offset,end).get_string_from_ascii()
		_offset = end+1
		var comment := raw.find("#")
		if comment>=0: raw = raw.left(comment)
		raw = raw.strip_edges()
		if raw.is_empty(): continue
		if obj and raw.ends_with("\\"):
			text += raw.left(-1)+" "
			continue
		return (text+raw).replace("\t"," ").split(" ",false)
	if not text.is_empty(): _fail("Continuação de linha incompleta.")
	return PackedStringArray()


static func _numbers(words: PackedStringArray, start: int) -> bool:
	for i in range(start,words.size()):
		var token := words[i]
		if token.length()>64 or not token.is_valid_float(): return false
		var value := token.to_float()
		if not is_finite(value) or absf(value)>MAX_COORD: return false
	return true


static func _index(token: String, count: int) -> int:
	if token.length()>12 or not token.is_valid_int(): return -1
	var number := token.to_int()
	var id := number-1 if number>0 else count+number
	return id if id>=0 and id<count else -1


func _obj() -> bool:
	var vertices := PackedVector3Array()
	var tex_count := 0
	var normal_count := 0
	while _offset<_data.size():
		var parts := _next(true)
		if parts.is_empty(): break
		match parts[0]:
			"v":
				if parts.size() not in [4,5,7,8] or not _numbers(parts,1): return _fail("Vértice OBJ inválido.")
				if vertices.size()>=3*Aero.MAX_FACES: return _fail("Vértices OBJ demais.")
				vertices.append(Vector3(parts[1].to_float(),parts[2].to_float(),parts[3].to_float()))
			"vn":
				if parts.size()!=4 or not _numbers(parts,1): return _fail("Normal OBJ inválida.")
				normal_count += 1
			"vt":
				if parts.size()<2 or parts.size()>4 or not _numbers(parts,1): return _fail("Coordenada OBJ inválida.")
				tex_count += 1
			"f":
				if parts.size()<4 or parts.size()>MAX_POLYGON+1: return _fail("Use faces OBJ de 3 a 256 vértices.")
				var polygon := PackedVector3Array()
				for i in range(1,parts.size()):
					var fields := parts[i].split("/",true)
					if fields.size()>3: return _fail("Referência OBJ inválida.")
					var id := _index(fields[0],vertices.size())
					if id<0: return _fail("Índice de vértice OBJ fora da lista.")
					if fields.size()==2 or (fields.size()==3 and not fields[1].is_empty()):
						if _index(fields[1],tex_count)<0: return _fail("Índice de textura OBJ fora da lista.")
					if fields.size()==3 and _index(fields[2],normal_count)<0: return _fail("Índice de normal OBJ fora da lista.")
					polygon.append(vertices[id])
				if not _polygon(polygon): return false
			"o","g","s","mtllib","usemtl","p","l":
				continue
			_:
				return _fail("Instrução OBJ incompatível. Exporte a malha em faces.")
	return error.is_empty()


## Projetar no plano de maior área antes de triangular. Isso preserva
## reentrâncias de faces simples que um leque de triângulos fecharia.
func _polygon(poly: PackedVector3Array) -> bool:
	if poly.size()>3 and poly[0]==poly[-1]: poly.resize(poly.size()-1)
	if poly.size()==3: return _emit(poly[0],poly[1],poly[2])
	var normal := Vector3.ZERO
	for i in range(1,poly.size()-1):
		normal += (poly[i]-poly[0]).cross(poly[i+1]-poly[0])
	if normal.length_squared()<=0.: return _fail("Face OBJ sem área ou cruzada.")
	var axis := normal.abs().max_axis_index()
	var flat := PackedVector2Array()
	var scale := 0.
	for point in poly:
		var delta := point-poly[0]
		var v := Vector2(delta[(axis+1)%3],delta[(axis+2)%3])
		scale = maxf(scale,maxf(absf(v.x),absf(v.y)))
		flat.append(v)
	for i in flat.size(): flat[i] /= scale
	var ids := Geometry2D.triangulate_polygon(flat)
	if ids.size()!=3*(poly.size()-2): return _fail("Triangule a face OBJ antes de importar.")
	for i in range(0,ids.size(),3):
		var second := 1 if normal[axis]>0. else 2
		if not _emit(poly[ids[i]],poly[ids[i+second]],poly[ids[i+3-second]]): return false
	return true


func _binary(count: int) -> bool:
	if count<1 or count>Aero.MAX_FACES: return _fail("Use STL com até %d triângulos." % Aero.MAX_FACES)
	for i in count:
		if i%2048==0 and not _reading(float(i)/count): return _fail("Leitura cancelada.")
		var base := 84+50*i
		var a := _vector(base+12)
		var b := _vector(base+24)
		var c := _vector(base+36)
		if not _vector(base).is_finite() or not a.is_finite() or not b.is_finite() or not c.is_finite():
			return _fail("STL com valor não finito no triângulo %d." % (i+1))
		if not _emit(a,b,c): return false
	return true


func _vector(pos: int) -> Vector3:
	return Vector3(_data.decode_float(pos),_data.decode_float(pos+4),_data.decode_float(pos+8))


func _ascii() -> bool:
	var open := false
	while _offset<_data.size():
		var parts := _next()
		if parts.is_empty(): break
		var command := parts[0].to_lower()
		if command=="solid" and not open:
			open = true
			continue
		if not open: return _fail("Esperado início de sólido STL.")
		if command=="endsolid":
			open = false
			continue
		if command!="facet" or parts.size()!=5 or parts[1].to_lower()!="normal" or not _numbers(parts,2):
			return _fail("Face STL inválida.")
		parts = _next()
		if parts.size()!=2 or parts[0].to_lower()!="outer" or parts[1].to_lower()!="loop":
			return _fail("Esperado contorno de triângulo STL.")
		var triangle := PackedVector3Array()
		for i in 3:
			parts = _next()
			if parts.size()!=4 or parts[0].to_lower()!="vertex" or not _numbers(parts,1):
				return _fail("Esperado vértice STL com três coordenadas.")
			triangle.append(Vector3(parts[1].to_float(),parts[2].to_float(),parts[3].to_float()))
		for end in ["endloop","endfacet"]:
			parts = _next()
			if parts.size()!=1 or parts[0].to_lower()!=end: return _fail("Triângulo STL incompleto.")
		if not _emit(triangle[0],triangle[1],triangle[2]): return false
	if open: return _fail("Sólido STL sem fechamento.")
	return error.is_empty()


func _emit(a: Vector3, b: Vector3, c: Vector3) -> bool:
	_count += 1
	if _count>Aero.MAX_FACES: return _fail("O modelo ultrapassa %d triângulos." % Aero.MAX_FACES)
	var extent := a.abs().max(b.abs()).max(c.abs())
	if extent[extent.max_axis_index()]>MAX_COORD: return _fail("Coordenada muito grande. Exporte perto da origem.")
	var n := (b-a).cross(c-a)
	if n.length_squared()<=0.: return true
	n = n.normalized()
	# OBJ e STL usam frente anti-horária. No Godot a frente é horária.
	_faces.append(a)
	_faces.append(c)
	_faces.append(b)
	for i in 3: _normals.append(n)
	return true
