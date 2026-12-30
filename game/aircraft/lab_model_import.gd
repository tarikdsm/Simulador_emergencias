# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Um único arquivo em andamento. O trabalhador prepara recursos privados.
## Só accept() cria os nós e substitui a montagem na thread principal.
const Model := preload("res://aircraft/lab_model.gd")
const Cad := preload("res://aircraft/lab_model_cad.gd")
const Reader := preload("res://aircraft/lab_model_glb.gd")
const GLB := preload("res://aircraft/lab_model_glb_work.gd")
const LIMIT := 100*1024


class Job:
	extends Cad
	var path := ""
	var glb: GLB
	var line: Model.Lifting
	var unit := 1.
	var rotation := Basis.IDENTITY
	var pose := Transform3D.IDENTITY
	var origin := Vector3.ZERO
	var solver := Aero.new()
	var mesh: ArrayMesh
	var lock := Mutex.new()
	var stop := false
	var ratio := 0.
	var label := "Abrindo arquivo"
	var ready := false

	func _stage(value: float, text: String) -> bool:
		lock.lock()
		ratio = value
		label = text
		var proceed := not stop
		lock.unlock()
		return proceed

	func _reading(fraction: float) -> bool:
		return _stage(.50*fraction,"Lendo geometria")

	func prepare() -> void:
		if not _reading(0.): return
		if glb:
			if not glb.read(path,pose): error = glb.error
			elif glb.state: ready = _stage(1.,"Montando o modelo")
			else: _stage(.42,"Preparando as superfícies")
			return
		if not decode(path): return
		if not _stage(.50,"Preparando os triângulos"): return
		# O caminho síncrono usa Mesh.get_faces(). Fazer a mesma conversão
		# nativa, inclusive o arredondamento, sem manter uma segunda árvore
		# de colisão no recurso que será utilizado apenas para desenhar.
		var source := TriangleMesh.new()
		if not source.create_from_faces(_faces):
			error = "Não foi possível converter os triângulos."
			return
		var faces := pose*source.get_faces()
		source = null
		_configure(faces)

	func finish_glb() -> void:
		if not _stage(.56,"Preparando os triângulos"): return
		var faces := glb.collect()
		if faces.is_empty(): error = Model.NO_GEOMETRY
		else: _configure(faces)

	func _configure(faces: PackedVector3Array) -> void:
		if not _stage(.66,"Centralizando a malha"): return
		var box := AABB(faces[0],Vector3.ZERO)
		for p in faces: box = box.expand(p)
		origin = -box.get_center()
		faces = Transform3D(Basis.IDENTITY,origin)*faces
		if not _stage(.70,"Preparando a balança"): return
		if not solver.configure(faces):
			error = solver.error
			return
		if glb:
			if not glb.spec.is_empty():
				if not _stage(.94,"Preparando a ficha"): return
				line = Model.Lifting.new()
				if not Model.prepare_profile(line,glb.spec,unit,rotation,solver,faces):
					error = line.error
					return
		else:
			if not _stage(.94,"Preparando a superfície"): return
			mesh = prepare_mesh()
			_faces.clear()
			_normals.clear()
		ready = _stage(1.,"Montando o modelo")


var cancelled := false
var error := ""
var _job: Job
var _id := -1


static func is_large(path: String) -> bool:
	var glb := path.get_extension().to_lower()=="glb"
	var local := Reader.local_path(path) if glb else Cad.local_path(path)
	if local.is_empty(): return false
	var file := FileAccess.open(local,FileAccess.READ)
	if not file: return false
	var size := file.get_length()
	file.close()
	return size>LIMIT and size<=(Reader.MAX_FILE if glb else Cad.MAX_BYTES)


func busy() -> bool:
	return _job!=null


func completed() -> bool:
	if not busy(): return false
	if _id>=0:
		if not WorkerThreadPool.is_task_completed(_id): return false
		_wait()
	if cancelled or _job.ready or not _job.error.is_empty() or not _job.glb: return true
	var glb := _job.glb
	if not glb.pull():
		_job._stage(.42+.14*glb.fraction(),"Preparando as superfícies")
		return false
	if not glb.error.is_empty():
		_job.error = glb.error
		return true
	_id = WorkerThreadPool.add_task(_job.finish_glb,false,"Preparar balança GLB")
	if _id<0: _job.error = "Não foi possível iniciar a leitura."
	return _id<0


func start(path: String, meters_per_unit: float, rotation: Basis) -> bool:
	if busy(): return false
	cancelled = false
	error = Model.mount_error(meters_per_unit,rotation)
	if not error.is_empty(): return false
	var glb := path.get_extension().to_lower()=="glb"
	if (Reader.local_path(path) if glb else Cad.local_path(path)).is_empty():
		error = "Escolha um arquivo GLB local." if glb else "Escolha um arquivo OBJ ou STL local."
		return false
	_job = Job.new()
	_job.path = path
	if glb:
		_job.glb = GLB.new()
		_job.unit = meters_per_unit
		_job.rotation = rotation
	var scale := Basis.from_scale(Vector3.ONE*meters_per_unit)
	_job.pose = Transform3D(scale*rotation,Vector3.ZERO)
	_id = WorkerThreadPool.add_task(_job.prepare,false,"Importar malha CAD")
	if _id<0:
		error = "Não foi possível iniciar a leitura."
		_job = null
	return busy()


func progress() -> float:
	if not _job: return 0.
	_job.lock.lock()
	var value := _job.ratio
	_job.lock.unlock()
	return value


func status() -> String:
	if cancelled: return "Cancelando leitura"
	if not _job: return ""
	_job.lock.lock()
	var label := _job.label
	_job.lock.unlock()
	return label


func cancel() -> void:
	if not _job: return
	cancelled = true
	_job.lock.lock()
	_job.stop = true
	_job.lock.unlock()


func _wait() -> void:
	if _id>=0:
		WorkerThreadPool.wait_for_task_completion(_id)
		_id = -1


func drain() -> void:
	if not busy(): return
	cancel()
	_wait()
	_job = null


func accept(model: Model) -> bool:
	if not completed(): return false
	var job := _job
	_job = null
	if cancelled: return false
	if not job.ready or not is_instance_valid(model):
		error = job.error if not job.error.is_empty() else "Não foi possível montar o modelo."
		return false
	var branch: Node3D
	if job.glb:
		if job.glb.state:
			var reader := job.glb.reader
			var ok := model._assemble(reader.build(job.glb.state),job.path,job.unit,job.rotation,reader)
			if not ok: error = model.error
			return ok
		branch = job.glb.assemble()
	else:
		var item := job.build(job.mesh)
		item.transform = job.pose
		branch = Node3D.new()
		branch.add_child(item)
	branch.position = job.origin
	model._install(branch,job.solver,job.path.get_file().get_basename().left(40))
	model._apply_profile(job.line,job.glb.spec if job.glb else {},job.unit,job.rotation)
	return true
