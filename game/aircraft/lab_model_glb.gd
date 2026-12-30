# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Importação estática. Reconstrói o contêiner com uma lista positiva de
## campos de geometria. Nenhum URI, extensão, imagem, animação ou script
## do arquivo original chega ao importador de cenas.
const MeshAero := preload("res://sim/mesh_aero.gd")
const Rig := preload("res://aircraft/lab_model_rig.gd")
const MAX_FILE := 64*1024*1024
const MAX_JSON := 4*1024*1024
const MAX_NODES := 2048
const MAX_SURFACES := 4096
const MAX_ELEMENTS := 3*MeshAero.MAX_FACES
const MAGIC := 0x46546c67
const JSON_CHUNK := 0x4e4f534a
const BIN_CHUNK := 0x004e4942
var error := ""
var _views: Array[Dictionary] = []
var _accessors: Array[Dictionary] = []
var _meshes: Array[Dictionary] = []
var _sizes: Array[int] = []
var _materials: Array[Dictionary] = []
var _nodes: Array[Dictionary] = []
var _root := {}
var _bin := PackedByteArray()
var _scene := {}
var _checked_vertices := {}
var _checked_indices := {}
var bindings := {}
var aero := {}
var _controls := {}
var _document: GLTFDocument


static func local_path(path: String) -> String:
	var local := path.replace("\\","/")
	if local.get_extension().to_lower() != "glb" or local.begins_with("//") or not local.is_absolute_path(): return ""
	if local.begins_with("res://") or local.begins_with("user://"):
		var relative := local.substr(local.find("://")+3)
		if ".." in relative.split("/") or relative.begins_with("/") or relative.contains(":"): return ""
	elif local.contains("://") or local.substr(2).contains(":"):
		return ""
	return local


func load_glb(path: String) -> Node3D:
	var state := prepare(path)
	return build(state) if state else null


func prepare(path: String) -> GLTFState:
	bindings.clear()
	aero = {}
	_controls.clear()
	error = "Escolha um arquivo GLB local."
	var local := local_path(path)
	if local.is_empty(): return null
	error = "Não foi possível ler o GLB."
	var file := FileAccess.open(local,FileAccess.READ)
	if not file: return null
	var length := file.get_length()
	error = "Use GLB 2.0 com até 64 MiB e geometria incorporada."
	if length < 32 or length > MAX_FILE: return null
	var data := file.get_buffer(length)
	file.close()
	if data.size()!=length or data.decode_u32(0)!=MAGIC or data.decode_u32(4)!=2 or data.decode_u32(8)!=length: return null
	var chars := data.decode_u32(12)
	var index := 20+chars
	if chars%4!=0 or chars>MAX_JSON or index+8>length or data.decode_u32(16)!=JSON_CHUNK: return null
	if data.decode_u32(index+4)!=BIN_CHUNK or index+8+data.decode_u32(index)!=length: return null
	if data.decode_u32(index)%4: return null
	var json := JSON.new()
	if json.parse(data.slice(20,index).get_string_from_utf8())!=OK or not json.data is Dictionary: return null
	_views.clear()
	_accessors.clear()
	_meshes.clear()
	_sizes.clear()
	_materials.clear()
	_nodes.clear()
	_checked_vertices.clear()
	_checked_indices.clear()
	_root = json.data
	_bin = data.slice(index+8)
	if not _geometry(): return null
	var extras: Variant = _root.asset.get("extras")
	if extras is Dictionary and extras.has("sdv_aero"):
		error = "Confira a ficha sdv_aero do modelo."
		if not extras.sdv_aero is Dictionary or extras.sdv_aero.is_empty(): return null
		# A ficha é validada contra a escala e as dobradiças em lab_model.
		# O documento usado pelo importador continua sem metadados do autor.
		aero = extras.sdv_aero
	var header := JSON.stringify({"asset":{"version":"2.0"},"scene":0,"scenes":[_scene],"nodes":_nodes,
		"meshes":_meshes,"materials":_materials,"buffers":[{"byteLength":_bin.size()}],
		"bufferViews":_views,"accessors":_accessors}).to_utf8_buffer()
	while header.size()%4: header.append(32)
	var clean := PackedByteArray()
	clean.resize(20)
	clean.encode_u32(0,MAGIC)
	clean.encode_u32(4,2)
	clean.encode_u32(8,28+header.size()+_bin.size())
	clean.encode_u32(12,header.size())
	clean.encode_u32(16,JSON_CHUNK)
	clean.append_array(header)
	clean.resize(clean.size()+8)
	clean.encode_u32(clean.size()-8,_bin.size())
	clean.encode_u32(clean.size()-4,BIN_CHUNK)
	clean.append_array(_bin)
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
	_document = GLTFDocument.new()
	error = "Não foi possível montar a malha do GLB."
	if _document.append_from_buffer(clean,"",state)!=OK: return null
	return state


func build(state: GLTFState) -> Node3D:
	var model := _document.generate_scene(state) as Node3D
	# Os nomes vêm somente de índices internos. Nem nomes do autor nem
	# metadados arbitrários são usados para associar os comandos.
	if model and not _controls.is_empty():
		for node in model.find_children("SDV_Hinge_*","MeshInstance3D",true,false):
			if _controls.has(String(node.name)): bindings[node] = _controls[String(node.name)]
		if bindings.size()!=_controls.size():
			error = "A articulação requer uma malha na cena principal."
			model.free()
			return null
	if model: error = ""
	return model


static func _integer(value: Variant, limit: int) -> bool:
	return (value is float or value is int) and value >= 0.0 and value < limit and value == int(value)


static func _vector(value: Variant, n: int) -> bool:
	if not value is Array or value.size()!=n: return false
	for component in value:
		if not (component is float or component is int) or not is_finite(component) or absf(component)>1.e6: return false
	return true


func _geometry() -> bool:
	if not _root.get("asset") is Dictionary or not _root.asset.get("version") is String or _root.asset.version!="2.0": return false
	for key in ["buffers","bufferViews","accessors","meshes","nodes","scenes"]:
		if not _root.get(key) is Array or _root[key].is_empty(): return false
	if _root.buffers.size()!=1 or not _root.buffers[0] is Dictionary or _root.buffers[0].has("uri"): return false
	var length: Variant = _root.buffers[0].get("byteLength")
	if not _integer(length,_bin.size()+1) or _bin.size()-length > 3: return false
	error = "O GLB contém dados inválidos ou geometria comprimida."
	if _root.bufferViews.size()>32768 or _root.accessors.size()>32768: return false
	for view in _root.bufferViews:
		if not view is Dictionary or not _integer(view.get("buffer"),1): return false
		var n: Variant = view.get("byteLength")
		var start: Variant = view.get("byteOffset",0)
		if not _integer(n,length+1) or n<1 or not _integer(start,length) or start+n>length: return false
		var record := {"buffer":0,"byteOffset":int(start),"byteLength":int(n)}
		if view.has("byteStride"):
			if not _integer(view.byteStride,253) or view.byteStride < 4 or int(view.byteStride)%4: return false
			record.byteStride = int(view.byteStride)
		_views.append(record)
	for acc in _root.accessors:
		if not acc is Dictionary or not _accessor(acc): return false
	if not _root.get("materials",[]) is Array or _root.get("materials",[]).size()>4096: return false
	for mat in _root.get("materials",[]):
		if not mat is Dictionary or not mat.get("pbrMetallicRoughness",{}) is Dictionary: return false
		var src: Dictionary = mat.get("pbrMetallicRoughness",{})
		var shading := {}
		if _vector(src.get("baseColorFactor"),4):
			var rgba := []
			for channel in src.baseColorFactor: rgba.append(clampf(channel,0.,1.))
			shading.baseColorFactor = rgba
		for k in ["roughnessFactor","metallicFactor"]:
			if (src.get(k) is float or src.get(k) is int) and src[k]>=0.0 and src[k]<=1.0: shading[k] = src[k]
		_materials.append({"doubleSided":true,"pbrMetallicRoughness":shading})
	# Uma placa aberta sem material explícito também precisa aparecer
	# quando a câmera passa para o outro lado.
	_materials.append({"doubleSided":true,"pbrMetallicRoughness":{"metallicFactor":0.,"roughnessFactor":.75}})
	error = "Use malhas de triângulos sem compressão, com até %d faces." % MeshAero.MAX_FACES
	if _root.meshes.size()>MAX_NODES or _root.nodes.size()>MAX_NODES: return false
	var total := 0
	var vertices := 0
	var surfaces := 0
	for mesh in _root.meshes:
		if not mesh is Dictionary or not mesh.get("primitives") is Array: return false
		surfaces += mesh.primitives.size()
		if surfaces>MAX_SURFACES or mesh.primitives.is_empty() or mesh.primitives.size()>256: return false
		var prims := []
		var count := 0
		for primitive in mesh.primitives:
			if not primitive is Dictionary: return false
			var panel := _primitive(primitive)
			if panel.is_empty(): return false
			var n: int = _accessors[panel.attributes.POSITION].count
			vertices += n
			if vertices > MAX_ELEMENTS: return false
			if panel.has("indices"): n = _accessors[panel.indices].count
			if n%3: return false
			count += n
			total += n
			if total>MAX_ELEMENTS: return false
			if not _bounded(panel): return false
			prims.append(panel)
		_meshes.append({"primitives":prims})
		_sizes.append(count)
	error = "A hierarquia do GLB é inválida ou grande demais."
	return _hierarchy()


func _accessor(acc: Dictionary) -> bool:
	if not _integer(acc.get("bufferView"),_views.size()) or acc.has("sparse"): return false
	if not _integer(acc.get("count"),MAX_ELEMENTS+1) or acc.count<1: return false
	var start: Variant = acc.get("byteOffset",0)
	if not _integer(start,MAX_FILE): return false
	var view := _views[acc.bufferView]
	if not _integer(acc.get("componentType"),5127): return false
	if not acc.get("normalized",false) is bool or not acc.get("type") is String: return false
	var bytes: int = {5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}.get(int(acc.componentType),0)
	var components: int = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT2":4,"MAT3":9,"MAT4":16}.get(acc.get("type"),0)
	if bytes==0 or components==0: return false
	var width := bytes * components
	var stride: int = view.get("byteStride",width)
	if stride<width or int(start)%bytes!=0 or (int(view.byteOffset)+int(start))%bytes!=0: return false
	if start+(acc.count-1)*stride+width > view.byteLength: return false
	_accessors.append({"bufferView":int(acc.bufferView),"componentType":int(acc.componentType),
		"type":acc.type,"count":int(acc.count),"byteOffset":int(start),"normalized":acc.get("normalized",false)==true})
	return true


func _primitive(src: Dictionary) -> Dictionary:
	if not _integer(src.get("mode",4),5) or src.get("mode",4)!=4 or not src.get("attributes") is Dictionary: return {}
	var attrs := {}
	for key in ["POSITION","NORMAL","COLOR_0"]:
		if not src.attributes.has(key): continue
		var id: Variant = src.attributes[key]
		if not _integer(id,_accessors.size()): return {}
		var acc := _accessors[id]
		if key == "COLOR_0":
			if acc.type not in ["VEC3","VEC4"] or acc.componentType not in [5121,5123,5126]: return {}
			if acc.normalized!=(acc.componentType!=5126): return {}
		elif acc.type!="VEC3" or acc.componentType!=5126 or acc.normalized: return {}
		if key!="POSITION" and (not attrs.has("POSITION") or acc.count!=_accessors[attrs.POSITION].count): return {}
		attrs[key] = int(id)
	if not attrs.has("POSITION"): return {}
	var result := {"attributes":attrs}
	if src.has("indices"):
		if not _integer(src.indices,_accessors.size()): return {}
		var indices := _accessors[src.indices]
		if indices.type!="SCALAR" or indices.componentType not in [5121,5123,5125]: return {}
		if _views[indices.bufferView].has("byteStride") or indices.normalized: return {}
		result.indices = int(src.indices)
	var fallback := _materials.size()-1
	result.material = int(src.material) if _integer(src.get("material"),fallback) else fallback
	return result


## O tamanho de um acessor garante a leitura dentro do bloco binário.
## Conferir também o destino de cada índice antes de montar o ArrayMesh.
func _bounded(panel: Dictionary) -> bool:
	for id: int in panel.attributes.values():
		var attr := _accessors[id]
		if _checked_vertices.has(id) or attr.componentType!=5126: continue
		var view := _views[attr.bufferView]
		var start: int = view.byteOffset + attr.byteOffset
		var rgba: bool = attr.type=="VEC4"
		var stride: int = view.get("byteStride",16 if rgba else 12)
		for i in attr.count:
			var offset: int = start + stride*i
			var p := Vector3(_bin.decode_float(offset),_bin.decode_float(offset+4),_bin.decode_float(offset+8))
			if not p.is_finite() or p.length_squared()>1.e12: return false
			if rgba and not is_finite(_bin.decode_float(offset+12)): return false
		_checked_vertices[id] = true
	if not panel.has("indices"): return true
	var index: int = panel.indices
	if not _checked_indices.has(index):
		var indices := _accessors[index]
		var start: int = _views[indices.bufferView].byteOffset + indices.byteOffset
		var largest := -1
		match int(indices.componentType):
			5121:
				for i in indices.count: largest = maxi(largest,_bin[start+i])
			5123:
				for i in indices.count: largest = maxi(largest,_bin.decode_u16(start+2*i))
			5125:
				for i in indices.count: largest = maxi(largest,_bin.decode_u32(start+4*i))
		_checked_indices[index] = largest
	return _checked_indices[index] < _accessors[panel.attributes.POSITION].count


func _hierarchy() -> bool:
	var size: int = _root.nodes.size()
	var parent := PackedInt32Array()
	parent.resize(size)
	parent.fill(-1)
	var total := 0
	var surfaces := 0
	for i in size:
		var src: Variant = _root.nodes[i]
		if not src is Dictionary: return false
		var node := {}
		if src.has("mesh"):
			if not _integer(src.mesh,_meshes.size()): return false
			node.mesh = int(src.mesh)
			total += _sizes[node.mesh]
			surfaces += _meshes[node.mesh].primitives.size()
			if total > MAX_ELEMENTS or surfaces > MAX_SURFACES: return false
		for key in ["translation","rotation","scale","matrix"]:
			if not src.has(key): continue
			if not _vector(src[key],16 if key=="matrix" else 4 if key=="rotation" else 3): return false
			node[key] = src[key]
		if node.has("matrix"):
			if node.has("translation") or node.has("scale") or node.has("rotation"): return false
			var m: Array = node.matrix
			if m[3]!=0. or m[7]!=0. or m[11]!=0. or m[15]!=1.: return false
		if node.has("rotation"):
			var r: Array = node.rotation
			var q := Quaternion(r[0],r[1],r[2],r[3])
			if absf(q.length_squared()-1.)>.005: return false
			q = q.normalized()
			node.rotation = [q.x,q.y,q.z,q.w]
		if not src.get("children",[]) is Array: return false
		for child in src.get("children",[]):
			if not _integer(child,size) or parent[child]!=-1: return false
			parent[child] = i
			if not node.has("children"): node.children = []
			node.children.append(int(child))
		_nodes.append(node)
	for i in size:
		var p := i
		for depth in 96:
			p = parent[p]
			if p < 0: break
		if p>=0: return false
	if not _integer(_root.get("scene",0),_root.scenes.size()): return false
	var scene: Variant = _root.scenes[_root.get("scene",0)]
	if not scene is Dictionary or not scene.get("nodes") is Array: return false
	var roots := []
	for id in scene.nodes:
		if not _integer(id,size) or parent[id]!=-1 or int(id) in roots: return false
		roots.append(int(id))
	_scene = {"nodes":roots}
	if roots.is_empty() or total<=0: return false
	return _read_controls()


## Ler só os comandos da cena ativa. Os extras originais não fazem parte
## do contêiner reconstruído, inclusive em modelos com comandos.
func _read_controls() -> bool:
	var todo: Array = _scene.nodes.duplicate()
	var triangles := 0
	while not todo.is_empty():
		var id: int = todo.pop_back()
		var node := _nodes[id]
		if node.has("mesh"): triangles += _sizes[node.mesh]/3
		if node.has("children"): todo.append_array(node.children)
		var raw: Dictionary = _root.nodes[id]
		var extras: Variant = raw.get("extras")
		if not extras is Dictionary or not extras.has("sdv_control"): continue
		if not node.has("mesh") or node.has("children") or raw.has("skin"):
			error = "Use sdv_control em uma peça rígida sem filhos."
			return false
		var spec := Rig.parse(extras.sdv_control)
		if spec.is_empty():
			error = "Confira o canal, o eixo e o curso de sdv_control no nó %d." % id
			return false
		var internal := "SDV_Hinge_%d" % id
		node.name = internal
		_controls[internal] = spec
		if _controls.size()>Rig.MAX_HINGES:
			error = "Use até %d articulações." % Rig.MAX_HINGES
			return false
	if not _controls.is_empty() and triangles>Rig.MAX_TRIANGLES:
		error = "GLB articulado admite até %d triângulos." % Rig.MAX_TRIANGLES
		return false
	return true
