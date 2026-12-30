# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Um trabalho de cada vez. O cálculo recebe uma fotografia imutável da
## balança e devolve buffers simples. Só a thread principal toca a cena.
const Flow := preload("res://sim/flow_field.gd")
const Tunnel := preload("res://sim/tunnel.gd")
const LabSkin := preload("res://aircraft/lab_skin.gd")
const RIBBON := preload("res://aircraft/lab_trails.gdshader")


class Curves:
	const LANES := 3
	var _mutex := Mutex.new()
	var _prepared := false
	var _pending := LANES
	var field := Flow.new()
	var arrays: Array = []
	var dense := false
	var scale := 1.
	var speed := 0.
	var signature := PackedFloat32Array()
	var skin: LabSkin
	var states: Array[Transform3D] = []

	# Um único grupo funciona também em máquinas com um trabalhador.
	# O primeiro prepara a superfície. O último reúne as linhas na ordem
	# de origem, preservando as fases das faixas e a transparência.
	func build(index: int) -> void:
		_mutex.lock()
		if not _prepared:
			if skin: field.guide = skin.assemble(states)
			field.prepare_lines(dense)
			_prepared = true
		_mutex.unlock()
		field.integrate_lane(index,LANES)
		_mutex.lock()
		_pending -= 1
		var last := _pending == 0
		_mutex.unlock()
		if last:
			field.finish_lines()
			for kind in 3: arrays.append(_pack(kind))

	func _pack(kind: int, local_pitch := 0.) -> Array:
		var vertices := PackedVector3Array()
		var tangent := PackedVector3Array()
		var colors := PackedColorArray()
		var uv := PackedVector2Array()
		var indices := PackedInt32Array()
		for i in field.paths.size():
			if field.kinds[i]!=kind: continue
			var line := field.paths[i]
			var phase := fmod(i*.618,1.)
			var last := Vector3(line[0].x,line[0].y,line[0].z)
			var spacing := (.58 if kind==Flow.LEAK else (2.65 if kind==Flow.WAKE else 3.1)*scale)
			if local_pitch>0.: spacing = local_pitch
			for j in line.size():
				var v := line[j]
				var p := Vector3(v.x,v.y,v.z)
				var after := line[mini(j+1,line.size()-1)]
				var direction := last.direction_to(Vector3(after.x,after.y,after.z))
				var alpha := minf(1.,minf(j+1,line.size()-j)/3.)
				var ratio := clampf(v.w/maxf(.01,speed),.2,2.)
				phase += p.distance_to(last) / (spacing * clampf(ratio,.30,1.6))
				last = p
				var idx := vertices.size()
				var color := Color(.5*ratio,0.,0.,alpha)
				vertices.append(p)
				vertices.append(p)
				tangent.append(direction)
				tangent.append(direction)
				colors.append(color)
				colors.append(color)
				uv.append(Vector2(phase,-1.))
				uv.append(Vector2(phase,1.))
				if j>0:
					indices.append(idx-2)
					indices.append(idx-1)
					indices.append(idx)
					indices.append(idx-1)
					indices.append(idx+1)
					indices.append(idx)
		var result := []
		if vertices.size()>0:
			result.resize(Mesh.ARRAY_MAX)
			result[Mesh.ARRAY_VERTEX] = vertices
			result[Mesh.ARRAY_NORMAL] = tangent
			result[Mesh.ARRAY_COLOR] = colors
			result[Mesh.ARRAY_TEX_UV] = uv
			result[Mesh.ARRAY_INDEX] = indices
		return result


var field: Flow
var dense := false
var active := true
var show_jet := true
var trainer: LabSkin.Trainer
var _skin := LabSkin.new()
var _strips: Array[MeshInstance3D] = []
var _paints: Array[ShaderMaterial] = []
var _job: Curves
var _task := -1
var _signature := PackedFloat32Array()
var _clock := 0.
var _model: RefCounted
var _updates := 0


func _ready() -> void:
	if trainer: _skin.extract(trainer)
	for i in 3:
		var paint := ShaderMaterial.new()
		paint.shader = RIBBON
		paint.set_shader_parameter("layer",i)
		_paints.append(paint)
		var strip := MeshInstance3D.new()
		strip.material_override = paint
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_strips.append(strip)
		add_child(strip)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1


## Só a geometria e os comandos copiados continuam com o grupo.
## A cena pode sair antes do fim do cálculo, sem publicar as linhas.
func release_group(pending: Dictionary[int,RefCounted]) -> void:
	if _task < 0: return
	pending[_task] = _job
	_task = -1
	_job = null


func _clear_visible() -> void:
	_signature.clear()
	field = null
	for layer in _strips: layer.mesh = null


func invalidate() -> void:
	_clear_visible()
	_model = null
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	_job = null


func _key(t: Tunnel) -> PackedFloat32Array:
	# Agrupar variações pequenas da rotação e do vento para evitar recalcular
	# trajetórias estacionárias. Mover a câmera nunca faz parte da chave.
	var signature := PackedFloat32Array([t.drive,t.aileron,t.rudder,t.flap_angle,t.elevator,t.incidence,t.azimuth,t.f.rotor.diameter,
		t.bore_diameter,t.bore_center.x,t.bore_center.z,t.rho,t.height,t.jet_span,int(dense),
		roundf(4.*t.wind.length()),roundf(.025*t.thrust),roundf(.02*t.moment.y),
		roundf(4.*t.induced),roundf(100.*t.f.hole_flow_m3s)])
	if t.drive==Tunnel.PISTON:
		signature.append(roundf(t.f._aero.blade_torque*.1))
		signature.append(signf(t.f._aero.blade_torque))
		signature.append(signf(t.induced))
	for jet in t.jets:
		signature.append(jet.area_m2)
		signature.append(jet.axis.y)
		signature.append(jet.axis.x)
		signature.append(jet.arm.x)
		signature.append(jet.arm.y)
		signature.append(jet.arm.z)
		signature.append(roundf(.1*jet.exit_ms))
	return signature


## Somente a geometria pronta para a montagem e os comandos atuais.
func current_skin(t: Tunnel) -> Flow.Surface:
	return field.guide if field and _model == t.generic and _signature == _key(t) else null


func _apply() -> void:
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_task = -1
	field = _job.field
	_signature = _job.signature
	for i in 3:
		var strip := _strips[i]
		if _job.arrays[i].is_empty():
			strip.mesh = null
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_job.arrays[i])
		strip.mesh = mesh
		_paints[i].set_shader_parameter("brightness",.64 if i==0 and _job.dense else .92)
	_job = null
	_updates += 1


func sync(t: Tunnel, dt: float, close_up: bool, pixel: float) -> void:
	# Ao trocar a montagem, ocultar as linhas antigas sem bloquear o desenho.
	# O grupo anterior pode terminar, mas só publicamos o modelo em uso.
	if _task>=0 and WorkerThreadPool.is_group_task_completed(_task):
		if _model == t.generic: _apply()
		else: invalidate()
	if _model != t.generic:
		if field: _clear_visible()
		if _task < 0: _model = null
	_clock += dt
	if not active: return
	if _task<0:
		var key := _key(t)
		if _signature!=key or _model != t.generic:
			_model = t.generic
			_job = Curves.new()
			_job.signature = key
			_job.scale = t.diameter/11.
			_job.speed = t.wind.length()
			_job.dense = dense
			_job.field.configure(t)
			if trainer and not t.generic:
				_job.skin = _skin
				_job.states = _skin.poses(trainer)
			_task = WorkerThreadPool.add_group_task(_job.build,Curves.LANES,Curves.LANES,false,"Trajetórias do túnel")
	for i in 3:
		var paint := _paints[i]
		_strips[i].visible = i!=Flow.WAKE or (show_jet and not close_up)
		paint.set_shader_parameter("elapsed_s",_clock)
		var width := pixel * (2.45 if i == Flow.LEAK else 1.85)
		paint.set_shader_parameter("width_m",width)
		paint.set_shader_parameter("phase_speed",clampf(t.wind.length()*.027,.28,2.7) if i==0 else 1.64)
		paint.set_shader_parameter("brightness",.29 if close_up and i==0 else (.64 if i==0 and dense else .92))
