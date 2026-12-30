# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Adaptador para o túnel. A malha visual e os triângulos do cálculo
## recebem a mesma transformação, expressa em metros.
const MeshAero := preload("res://sim/mesh_aero.gd")
const Canopy := preload("res://aircraft/lab_model_canopy.gd")
const NO_GEOMETRY := "Use um modelo visível com até %d triângulos." % MeshAero.MAX_FACES
const Reader := preload("res://aircraft/lab_model_glb.gd")
const Cad := preload("res://aircraft/lab_model_cad.gd")
const Rig := preload("res://aircraft/lab_model_rig.gd")
const Lifting := preload("res://sim/lifting_line.gd")
var lifting: Lifting
var controls := PackedStringArray()
var flaps_max := 0.
var _rig: Rig
var error := ""
var solver := MeshAero.new()
var diameter := 1.0
var title := ""
## Identificador da pose neutra para restaurar ensaios, sem guardar o
## caminho pessoal, carregar arquivos do disco ou incluir nós da cena.
var setup_id := 0
var center := Vector3.ZERO
var bounds := AABB()
var mass_kg := 100.0
var cg_local := Vector3.ZERO
var _mount: Node3D


func make_canopy() -> void:
	var canopy := Canopy.new().make()
	var model := MeshAero.new()
	if not model.configure(canopy.mesh.get_faces(), PI*Canopy.RADIUS*Canopy.RADIUS,Canopy.SKIRT):
		error = model.error
		canopy.free()
		return
	_install(canopy,model,"Paraquedas de carga")
	mass_kg = 90.0
	cg_local = (83.0 * Canopy.PACK + 7.0 * Vector3.UP * 2.6) / mass_kg


func load_glb(path: String) -> bool:
	if path.get_extension().to_lower()!="glb":
		error = "Escolha um arquivo GLB local."
		return false
	return load_geometry(path)


static func mount_error(meters_per_unit: float, rotation: Basis) -> String:
	if not is_finite(meters_per_unit) or meters_per_unit<=0. or meters_per_unit>1.e6:
		return "Informe uma escala positiva em metros por unidade."
	if not rotation.is_finite() or absf(rotation.determinant()-1.)>.0001 or not (rotation.transposed()*rotation).is_equal_approx(Basis.IDENTITY):
		return "Confira a orientação dos eixos do modelo."
	return ""


## Conversão explícita de unidade e orientação antes da centralização.
## Só substitui a montagem quando o leitor e a balança aceitarem a malha.
func load_geometry(path: String, meters_per_unit := 1.0, rotation := Basis.IDENTITY) -> bool:
	error = mount_error(meters_per_unit,rotation)
	if not error.is_empty(): return false
	var scene: Node3D
	var reader: Reader
	match path.get_extension().to_lower():
		"glb":
			reader = Reader.new()
			scene = reader.load_glb(path)
		"obj","stl":
			var cad := Cad.new()
			scene = cad.read(path)
			if not scene: error = cad.error
		_:
			error = "Escolha um arquivo local GLB, OBJ ou STL."
	return _assemble(scene,path,meters_per_unit,rotation,reader)


func _assemble(scene: Node3D, path: String, meters_per_unit: float, rotation: Basis, reader: Reader) -> bool:
	if not scene:
		if reader: error = reader.error
		return false
	var rig: Rig
	if reader and not reader.bindings.is_empty():
		rig = Rig.new()
		rig.bindings = reader.bindings
	var spec := reader.aero if reader else {}
	scene.transform = Transform3D(rotation,Vector3.ZERO)*scene.transform
	var ok := _load(scene,path.get_file().get_basename().left(40),meters_per_unit,rig,spec,rotation)
	scene.free()
	return ok


## Aceita também uma cena já preparada por código. Não altera o original,
## copia só a geometria visível e preserva os materiais da malha.
func load_model(node: Node3D, label: String, meters_per_unit := 1.0) -> bool:
	return _load(node,label,meters_per_unit,null)


func _load(node: Node3D, label: String, meters_per_unit: float, rig: Rig,
		spec := {}, rotation := Basis.IDENTITY) -> bool:
	if not node or not is_finite(meters_per_unit) or meters_per_unit <= 0.0:
		error = "Confira o modelo e a escala em metros."
		return false
	var branch := Node3D.new()
	var faces := PackedVector3Array()
	var factor := Transform3D(Basis.from_scale(Vector3.ONE*meters_per_unit),Vector3.ZERO)
	if not _collect(node,factor,branch,faces,PackedVector3Array(),rig) or faces.is_empty():
		error = rig.error if rig and not rig.error.is_empty() else NO_GEOMETRY
		branch.free()
		return false
	var box := AABB(faces[0],Vector3.ZERO)
	for p in faces: box = box.expand(p)
	branch.position = -box.get_center()
	faces = branch.transform * faces
	var model := MeshAero.new()
	if not model.configure(faces):
		error = model.error
		branch.free()
		return false
	if rig and not rig.prepare(faces,branch.transform,model):
		error = rig.error
		branch.free()
		return false
	var line: Lifting
	if not spec.is_empty():
		line = Lifting.new()
		if not prepare_profile(line,spec,meters_per_unit,rotation,model,faces,rig):
			error = line.error
			branch.free()
			return false
	_install(branch,model,label,rig)
	_apply_profile(line,spec,meters_per_unit,rotation)
	return true


## A mesma ficha serve para as duas montagens. Sem dobradiças, toda a
## preparação pode ocorrer na tarefa que calculou a caixa da geometria.
static func prepare_profile(line: Lifting, spec: Dictionary, meters_per_unit: float,
		rotation: Basis, model: MeshAero, faces: PackedVector3Array, rig: Rig = null) -> bool:
	var hinges: Array[Dictionary] = []
	if rig: hinges = rig.hinges()
	var size := model.bounds.size
	# Nas permutações de eixos a caixa roda com o modelo. Em rotações
	# oblíquas, localizar o centro original da ficha na nova montagem.
	var offset := Vector3.ZERO
	if not (rotation.x.abs()+rotation.y.abs()+rotation.z.abs()).is_equal_approx(Vector3.ONE):
		var original := Transform3D(rotation.transposed(),Vector3.ZERO)*faces
		var neutral := AABB(original[0],Vector3.ZERO)
		for point in original: neutral = neutral.expand(point)
		offset = rotation*neutral.get_center()
		size = neutral.size
	return line.setup(spec,meters_per_unit,rotation,hinges,size[size.max_axis_index()],offset)


func _apply_profile(line: Lifting, spec: Dictionary, meters_per_unit: float, rotation: Basis) -> void:
	lifting = line
	if line: setup_id = hash([setup_id,spec,meters_per_unit,rotation])
	mass_kg = line.mass if line else 100.
	cg_local = line.cg if line else Vector3.ZERO


static func _collect(node: Node, parent: Transform3D, branch: Node3D, faces: PackedVector3Array,
		anchor: PackedVector3Array, rig: Rig = null) -> bool:
	var pose := parent
	if node is Node3D:
		if not node.visible: return true
		pose *= node.transform
		if not pose.is_finite(): return false
	if node is MeshInstance3D and node.mesh:
		var source: Mesh = node.mesh
		var triangles := source.get_faces()
		if faces.size()+triangles.size() > MeshAero.MAX_FACES*3: return false
		if not triangles.is_empty():
			# Remover a translação comum antes de transformar os vértices.
			# Assim um nó distante não arredonda espessuras centimétricas.
			if anchor.is_empty(): anchor.append(pose.origin)
			var local := Transform3D(pose.basis,pose.origin-anchor[0])
			faces.append_array(local*triangles)
			var copy := MeshInstance3D.new()
			copy.mesh = source
			copy.transform = local
			copy.material_override = node.material_override
			for i in source.get_surface_count():
				copy.set_surface_override_material(i,node.get_surface_override_material(i))
			branch.add_child(copy)
			if rig and not rig.add(node,copy,faces.size()-triangles.size(),triangles): return false
	for child in node.get_children():
		if not _collect(child,pose,branch,faces,anchor,rig): return false
	return true


func _reset_controls() -> void:
	_rig = null
	lifting = null
	controls = PackedStringArray()
	flaps_max = 0.


## A referência de comparação tem sua própria cópia da balança. Ao voltar
## ao treinador, liberar a malha importada e a árvore de colisão da montagem.
func unmount() -> void:
	if is_instance_valid(_mount): _mount.free()
	_mount = null
	solver = MeshAero.new()
	error = ""
	title = ""
	setup_id = 0
	diameter = 1.
	bounds = AABB()
	center = Vector3.ZERO
	mass_kg = 100.
	cg_local = Vector3.ZERO
	_reset_controls()


## Três comandos normalizados em ±1, flaps em radianos. Preserva a escala,
## a referência neutra e a pose anterior se a nova montagem falhar.
func set_controls(aileron: float, elevator: float, rudder: float, flap_angle: float) -> bool:
	if not _rig: return true
	if not _rig.apply(Vector4(aileron,elevator,rudder,flap_angle)):
		error = _rig.error
		return false
	error = ""
	solver = _rig.solver
	return true


func _install(branch: Node3D, model: MeshAero, label: String, rig: Rig = null) -> void:
	if is_instance_valid(_mount): _mount.free()
	_reset_controls()
	if rig:
		_rig = rig
		controls = rig.controls.duplicate()
		flaps_max = rig.flaps_max
	_mount = branch
	add_child(branch)
	error = ""
	solver = model
	title = label
	setup_id = hash([model.geometry_id,model.face_count,model.bounds])
	if rig and not rig.controls.is_empty(): setup_id = hash([setup_id,rig.hinges()])
	bounds = model.bounds
	center = bounds.get_center()
	diameter = bounds.size[bounds.size.max_axis_index()]
