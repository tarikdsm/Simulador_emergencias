# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Linhas no volume já equilibrado, com interpolação trilinear da
## velocidade e integração pelo ponto médio. Geometria em metros.
const Box := preload("res://sim/flux_projection.gd")
const Field := preload("res://sim/flow_field.gd")
var paths: Array[PackedVector4Array] = []
var kinds := PackedInt32Array()
var disk_lines := 0
var _cells: Box
var _start: Vector3
var _step: float
var _upper: Vector3
var _surface: Field.Surface
var _pods: Array[Field.Pod] = []
var _hole: Vector4


func prepare(box: Box, origin: Vector3, field: Field) -> void:
	paths.clear()
	kinds.clear()
	disk_lines = 0
	_cells = box
	_surface = field.guide
	_pods = field.pods
	_hole = field._hole
	_start = origin
	_upper = Vector3(box.n-Vector3i.ONE)
	_step = box.dx[box.dx.min_axis_index()]*.70
	var wind := field._wind
	if wind.length_squared()<.0001:
		wind = field.velocity(origin+_upper*box.dx*.5)
	var axis := wind.abs().max_axis_index()
	var across := (axis+1)%3
	var up := (axis+2)%3
	# Grade a montante. Ao recuar a partir do furo, ambas as metades
	# são concatenadas com o mesmo sentido do escoamento.
	for i in 7:
		for j in 6:
			var pos := Vector3.ZERO
			pos[axis] = .001 if wind[axis]>=0. else _upper[axis]-.001
			pos[across] = _upper[across]*(i+.5)/7.
			pos[up] = _upper[up]*(j+.5)/6.
			var path := _march(_start+pos*box.dx,1.)
			if path.size()>4:
				paths.append(path)
				kinds.append(Field.FREE)
	if field._bore_radius>0. and field._bore_speed>.001:
		for i in 9:
			var r := field._bore_radius*(.58 if i else 0.)
			var point := field.bore_arm+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/8.)*r
			_through(point,Field.LEAK)
	if field.propeller:
		# Traçar sobre a grade já projetada, e só nas partes do disco
		# que pertencem a esta caixa. O campo determina o sentido.
		var radius := field.propeller.radius
		for i in 12:
			var point := Field.Wake.HUB+Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/12.)*(.74*radius)
			if _through(point,Field.WAKE): disk_lines += 1
	for pod in _pods:
		if not pod.active: continue
		_port_lines(pod,true)
		_port_lines(pod,false)
	_pods = []
	_surface = null
	_cells = null


func _through(point: Vector3,kind: int) -> bool:
	var first := _march(point,-1.)
	if first.size()<3: return false
	var last := _march(point,1.)
	if last.size()<3: return false
	first.reverse()
	first.resize(first.size()-1)
	first.append_array(last)
	paths.append(first)
	kinds.append(kind)
	return true


func _port_lines(pod: Field.Pod,outlet: bool) -> void:
	var normal := pod.axis
	var ray := Vector3.UP.cross(normal).normalized()
	if ray.is_zero_approx(): ray = Vector3.RIGHT
	var radius := pod.radius if outlet else pod.inlet_radius
	var sign_ := 1. if outlet else -1.
	var center := (pod.outlet if outlet else pod.inlet)+normal*(sign_*_step*1.25)
	for i in 9:
		var offset := Vector3.ZERO if not i else ray.rotated(normal,TAU*i/8.)*(.55*radius)
		var path := _march(center+offset,sign_)
		if path.size()<4: continue
		if not outlet: path.reverse()
		paths.append(path)
		kinds.append(Field.WAKE if outlet and pod.lit else Field.FREE)


func _at(point: Vector3) -> Vector3:
	var p := (point-_start)/_cells.dx
	if p.x<0. or p.x>_upper.x or p.y<0. or p.y>_upper.y or p.z<0. or p.z>_upper.z:
		return Vector3.ZERO
	var base := Vector3i(p.min(_upper-Vector3.ONE))
	var f := p-Vector3(base)
	var first := _cells.index(base.x,base.y,base.z)
	var nearest := first+roundi(f.x)+_cells.sy*roundi(f.y)+_cells.sz*roundi(f.z)
	if _cells.cell[nearest]!=1: return Vector3.ZERO
	var v := Vector3.ZERO
	var weight := 0.
	for dz in 2:
		for dy in 2:
			var yz := (f.z if dz else 1.-f.z)*(f.y if dy else 1.-f.y)
			var start := first+dy*_cells.sy+dz*_cells.sz
			for dx in 2:
				var id := start+dx
				if _cells.cell[id]!=1: continue
				var part := yz*(f.x if dx else 1.-f.x)
				v += _cells.velocity(id)*part
				weight += part
	return v/maxf(.00001,weight)


func _march(point: Vector3, direction: float) -> PackedVector4Array:
	var out := PackedVector4Array()
	var h := _step*direction
	for pod in _pods:
		if pod.inside(point): return out
	for i in 240:
		var velocity := _at(point)
		if velocity.length_squared()<.0001: break
		out.append(Vector4(point.x,point.y,point.z,velocity.length()))
		var middle := _at(point+velocity.normalized()*(.5*h))
		if middle.length_squared()<.0001: break
		var next := point+middle.normalized()*h
		if _surface and not _surface._first(point,next,_hole).is_empty(): break
		for pod in _pods:
			if pod.crosses(point,next): return out
		point = next
	return out
