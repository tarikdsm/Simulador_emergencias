# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Importação em três etapas. O leitor valida o documento. Entre
## as tarefas, a thread principal converte as malhas em lotes. Nunca se
## compartilha uma instância 3D entre o importador e a tela do túnel.
const Model := preload("res://aircraft/lab_model.gd")
const Reader := preload("res://aircraft/lab_model_glb.gd")
const BUDGET_US := 4000
var error := ""
var reader: Reader
var state: GLTFState
var spec := {}
var _sources: Array[ImporterMesh] = []
var _meshes: Array[ArrayMesh] = []
var _surfaces: Array[Array] = []
var _data := []
var _poses: Array[Transform3D] = []
var _ids := PackedInt32Array()


func read(path: String, pose: Transform3D) -> bool:
	reader = Reader.new()
	state = reader.prepare(path)
	if not state:
		error = reader.error
		return false
	# Somente a armação precisa dos nós originais. Conservar o documento
	# já validado para a montagem das dobradiças na thread principal.
	if not reader._controls.is_empty(): return true
	spec = reader.aero
	var nodes := state.get_nodes()
	var meshes := state.get_meshes()
	var used := {}
	error = Model.NO_GEOMETRY
	for id in reader._scene.nodes:
		if not _visit(id,pose,nodes,meshes,used): return false
	if _poses.is_empty(): return false
	state = null
	reader = null
	error = ""
	return true


func _visit(id: int, parent: Transform3D, nodes: Array[GLTFNode], meshes: Array[GLTFMesh], used: Dictionary) -> bool:
	if id<0 or id>=nodes.size(): return false
	var node := nodes[id]
	var pose := parent*node.xform
	if not pose.is_finite(): return false
	if node.mesh>=0:
		if not used.has(node.mesh):
			if node.mesh>=meshes.size() or not meshes[node.mesh].mesh: return false
			used[node.mesh] = _sources.size()
			_sources.append(meshes[node.mesh].mesh)
		_ids.append(used[node.mesh])
		_poses.append(pose)
	for child in node.children:
		if not _visit(child,pose,nodes,meshes,used): return false
	return true


## Obter os vértices da malha efetivamente desenhada. Os dados originais
## do ImporterMesh podem ter arredondamento diferente da malha final.
func pull() -> bool:
	var deadline := Time.get_ticks_usec()+BUDGET_US
	while _surfaces.size()<_sources.size():
		var id := _surfaces.size()
		if id==_meshes.size():
			var resource := _sources[id].get_mesh()
			if not resource:
				error = Model.NO_GEOMETRY
				return true
			_meshes.append(resource)
			_sources[id] = null
			# Uma superfície pode conter quase todo o orçamento de triângulos.
			if Time.get_ticks_usec()>=deadline: return false
		var mesh := _meshes[id]
		while _data.size()<2*mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(_data.size()>>1)
			_data.append(arrays[Mesh.ARRAY_VERTEX])
			_data.append(arrays[Mesh.ARRAY_INDEX])
			if Time.get_ticks_usec()>=deadline: return false
		_surfaces.append(_data)
		_data = []
		if Time.get_ticks_usec()>=deadline: break
	return _surfaces.size()==_sources.size()


func fraction() -> float:
	return float(_surfaces.size())/_sources.size()


## A conversão nativa em TriangleMesh é a mesma feita por get_faces().
## Uma única cópia por recurso, mesmo se houver várias instâncias.
func collect() -> PackedVector3Array:
	var geometry: Array[PackedVector3Array] = []
	for data in _surfaces:
		var tri := PackedVector3Array()
		for j in range(0,data.size(),2):
			var points: PackedVector3Array = data[j]
			if data[j+1]==null:
				tri.append_array(points)
			else:
				var indices: PackedInt32Array = data[j+1]
				for index in indices: tri.append(points[index])
		var canonical := TriangleMesh.new()
		if tri.is_empty() or not canonical.create_from_faces(tri): return PackedVector3Array()
		geometry.append(canonical.get_faces())
	_surfaces.clear()
	var faces := PackedVector3Array()
	var anchor := _poses[0].origin
	for i in _poses.size():
		_poses[i].origin -= anchor
		faces.append_array(_poses[i]*geometry[_ids[i]])
	return faces


func assemble() -> Node3D:
	var branch := Node3D.new()
	for i in _poses.size():
		var copy := MeshInstance3D.new()
		copy.mesh = _meshes[_ids[i]]
		copy.transform = _poses[i]
		branch.add_child(copy)
	return branch
