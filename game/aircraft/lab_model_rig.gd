# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Dobradiças rígidas optativas. Só os números e canais validados chegam
## à montagem. A balança fica independente dos nós e do painel.
const Aero := preload("res://sim/mesh_aero.gd")
const CHANNELS := ["aileron","elevator","rudder","flaps"]
const MAX_HINGES := 16
const MAX_TRIANGLES := Aero.MAX_PANELS


class Hinge:
	var copy: MeshInstance3D
	var rest: Transform3D
	var next: Transform3D
	var faces: PackedVector3Array
	var before: PackedVector3Array
	var start: int
	var axis: Vector3
	var travel: Vector2
	var channel: int


var bindings := {}
var controls := PackedStringArray()
var flaps_max := 0.
var solver: Aero
var error := ""
var _parts: Array[Hinge] = []
var _tail := PackedVector3Array()
var _center := Transform3D.IDENTITY
var _command := Vector4.ZERO
var _active := Vector4.ZERO
var _envelope := AABB()


## O sinal do curso é definido pelo eixo local, pela regra da mão direita.
static func parse(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size()!=3 or not raw.get("channel") is String: return {}
	var channel := CHANNELS.find(raw.channel)
	if channel<0: return {}
	var axis: Variant = raw.get("axis")
	var travel: Variant = raw.get("travel_deg")
	if not axis is Array or axis.size()!=3 or not travel is Array or travel.size()!=2: return {}
	for k in axis+travel:
		if not (k is int or k is float) or not is_finite(k) or absf(k)>1.e6: return {}
	if travel[1]<.01 or travel[1]>90. or travel[0] < -90.: return {}
	if (channel==3 and travel[0]!=0.) or (channel!=3 and travel[0]>-.01): return {}
	var direction := Vector3(axis[0],axis[1],axis[2])
	if direction.length_squared()<1.e-12: return {}
	return {"channel":channel,"axis":direction.normalized(),
		"travel":Vector2(deg_to_rad(travel[0]),deg_to_rad(travel[1]))}


func add(node: Node, copy: MeshInstance3D, offset: int, faces: PackedVector3Array) -> bool:
	if not bindings.has(node): return true
	var spec: Dictionary = bindings[node]
	var hinge := Hinge.new()
	hinge.copy = copy
	hinge.rest = copy.transform
	hinge.faces = faces
	hinge.start = offset
	hinge.channel = spec.channel
	hinge.travel = spec.travel
	hinge.axis = (hinge.rest.basis*spec.axis).normalized()
	if not hinge.axis.is_finite() or hinge.axis.is_zero_approx():
		error = "Eixo da articulação sem direção após a montagem."
		return false
	var channel: String = CHANNELS[hinge.channel]
	if not channel in controls: controls.append(channel)
	if hinge.channel==3: flaps_max = maxf(flaps_max,hinge.travel.y)
	_active[hinge.channel] = 1.
	_parts.append(hinge)
	return true


func prepare(faces: PackedVector3Array, center: Transform3D, base: Aero) -> bool:
	if _parts.size()!=bindings.size():
		error = "Não foi possível localizar as superfícies articuladas."
		return false
	bindings.clear()
	_center = center
	solver = base
	var begin := 0
	var moving := 0
	for part in _parts:
		var pivot := center*part.rest.origin
		if (pivot-base.bounds.get_center()).slide(part.axis).length()>base.bounds.size.length():
			error = "Aproxime o eixo de rotação da geometria da peça."
			return false
		part.before = faces.slice(begin,part.start)
		begin = part.start + part.faces.size()
		moving += part.faces.size()
	_tail = faces.slice(begin)
	# Só corpos com uma parte fixa sofrem com o deslocamento dos raios
	# sobre o restante do veículo quando uma superfície gira.
	if moving<faces.size():
		_envelope = base.bounds
		for part in _parts: _envelope = _swept_box(_envelope,part)
		base.projection_bounds = _envelope
	return true


## Cada cópia usa os eixos finais do modelo e a origem da caixa neutra.
## O ponto da dobradiça não muda durante o giro. Cursos em radianos.
func hinges() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for part in _parts:
		result.append({"channel":CHANNELS[part.channel],"axis":part.axis,
			"point":_center*part.rest.origin,"travel":part.travel})
	return result


## Cada coordenada do vértice descreve uma senóide. No intervalo de
## até 180°, um extremo interno só ocorre se a derivada mudar de sinal.
func _swept_box(box: AABB, part: Hinge) -> AABB:
	var pivot := _center*part.rest.origin
	var a := Basis(part.axis,part.travel.x)*part.rest.basis
	var b := Basis(part.axis,part.travel.y)*part.rest.basis
	var visited := {}
	for point in part.faces:
		if visited.has(point): continue
		visited[point] = true
		var start := a*point
		var end := b*point
		var low := start.min(end)
		var high := start.max(end)
		var u := part.axis.cross(start)
		var v := part.axis.cross(end)
		for k in 3:
			if u[k]*v[k]>=0.: continue
			var offset := part.axis[k]*part.axis.dot(start)
			var radius := Vector2(start[k]-offset,u[k]).length()
			if u[k]>0.: high[k] = offset+radius
			else: low[k] = offset-radius
		box = box.expand(pivot+low).expand(pivot+high)
	return box


func apply(command: Vector4) -> bool:
	error = ""
	if not command.is_finite():
		error = "Comandos fora do intervalo."
		return false
	command = (command*_active).clamp(Vector4(-1.,-1.,-1.,0.),Vector4(1.,1.,1.,flaps_max))
	if command==_command: return true
	var current := PackedVector3Array()
	for part in _parts:
		var fraction := command[part.channel]
		var angle := minf(fraction,part.travel.y) if part.channel==3 else (
			absf(fraction)*(part.travel.x if fraction<0. else part.travel.y))
		part.next = part.rest
		part.next.basis = Basis(part.axis,angle)*part.rest.basis
		current.append_array(part.before)
		current.append_array(_center * (part.next * part.faces))
	current.append_array(_tail)
	var next := Aero.new()
	if not next.configure(current,solver.area):
		error = next.error
		return false
	next.projection_bounds = _envelope
	for part in _parts: part.copy.transform = part.next
	_command = command
	solver = next
	return true
