# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Plano de medição centrado na sonda. A linha de referência passa pelo
## ponto central. Os valores guardam o campo no instante da abertura.
const Tunnel := preload("res://sim/tunnel.gd")
const Field := preload("res://sim/flow_field.gd")
const Surface := preload("res://sim/lab_model_surface.gd")
const W := 97
const H := 49
const MID := Vector2i(48,24)
const AXIS_H := [Vector3.BACK,Vector3.RIGHT,Vector3.RIGHT]
const AXIS_V := [Vector3.UP,Vector3.UP,Vector3.FORWARD]
const LABEL_H := ["Z","X","X"]
const LABEL_V := ["Y","Y","−Z"]
const DEPTH := ["X","Z","Y"]
const NORMAL := [Vector3.RIGHT,Vector3.BACK,Vector3.UP]
const UNITS := ["m/s","m/s","Pa"]
var plane := 0
var center := Vector3.ZERO
var step := 0.
var rho := 0.
var density := PackedFloat32Array()
var field := Field.new()
var flow := PackedVector3Array()
var mask := PackedByteArray()
var progress := 0
var samples := 0
var limits := PackedVector2Array()
var _bounds := AABB()
var _rows := PackedVector3Array()
var _next_row := 0


func begin(b: Tunnel, point: Vector3, extent: float, orientation: int, skin: Surface = null) -> void:
	var source := Field.new()
	source.configure(b)
	if not b.generic: source.guide = skin
	begin_field(source,point,extent/(H-1.),orientation)


## Uma referência anterior pode ser consultada em outro plano sem
## mover a montagem. O passo é idêntico ao do ensaio em primeiro plano.
func begin_field(source: Field,point: Vector3,pitch: float,orientation: int) -> void:
	field = source
	plane = wrapi(orientation,0,3)
	center = point
	step = pitch
	rho = field._rho
	progress = 0
	_next_row = 0
	samples = 0
	_rows.resize(H)
	for j in H: _rows[j] = AXIS_V[plane] * (step*(MID.y-j))
	if field.guide: _bounds = field.guide._bounds.grow(.0002)
	mask.resize(W*H)
	flow.resize(W*H)
	density.resize(W*H if not field.pods.is_empty() else 0)
	limits = PackedVector2Array([Vector2(INF,-INF),Vector2(INF,-INF),Vector2(INF,-INF)])


func position(i: int, j: int) -> Vector3:
	return center + AXIS_H[plane] * (step*(i-MID.x)) + AXIS_V[plane] * (step*(MID.y-j))


func index(cell: Vector2i) -> int:
	return cell.x+W*cell.y


func density_at(k: int) -> float:
	return rho if density.is_empty() else density[k]


func quantity(k: int, metric: int) -> float:
	if metric==1: return flow[k].y
	if metric==2: return .5*density_at(k)*flow[k].length_squared()
	return flow[k].length()


func add_value(k: int, v: Vector3) -> void:
	mask[k] = 1
	flow[k] = v
	samples += 1
	var speed := v.length()
	var pressure := .5*density_at(k)*v.length_squared()
	var range_speed := limits[0]
	var range_y := limits[1]
	var range_pressure := limits[2]
	limits[0] = Vector2(minf(range_speed.x,speed),maxf(range_speed.y,speed))
	limits[1] = Vector2(minf(range_y.x,v.y),maxf(range_y.y,v.y))
	limits[2] = Vector2(minf(range_pressure.x,pressure),maxf(range_pressure.y,pressure))


func advance(columns: int, rows := H) -> bool:
	# Visibilidade avaliada na vertical, como no perfil Y da sonda.
	# Na planta cada ponto precisa da sua própria reta vertical.
	var pitch := step if field._generic else 0.
	for i in range(progress,mini(progress+columns,W)):
		var anchor := position(i,MID.y)
		var span := PackedVector2Array()
		if field.guide and plane!=2:
			span = field.guide.occlusion(anchor,Vector3.UP,field._hole,pitch)
		var limit := mini(H,_next_row+clampi(rows,1,H)) if plane==2 else H
		for j in range(_next_row,limit):
			var k := i+j*W
			var p := anchor + _rows[j]
			if field.guide and plane==2:
				span = field.guide.occlusion(p,Vector3.UP,field._hole,pitch) if _bounds.has_point(p) else PackedVector2Array()
			var relative := p.y-center.y
			var covered := not span.is_empty() and Surface.masked(span,relative)
			if covered and field._bore_radius>0.:
				var d := p-field.bore_arm
				if absf(d.y)<.24 and Vector2(d.x,d.z).length()<field._bore_radius: covered = false
			if not density.is_empty():
				covered = covered or field.inside_pod(p)
				density[k] = 0. if covered else field.density(p)
			mask[k] = 0 if covered else 1
			if covered:
				flow[k] = Vector3.ZERO
				continue
			add_value(k,field.velocity(p))
		# Só contar uma coluna concluída. Ao mudar de plano begin_field
		# descarta a linha pendente junto com a amostra anterior.
		if limit<H:
			_next_row = limit
			return false
		_next_row = 0
		progress += 1
	if progress==W and not samples: limits.fill(Vector2.ZERO)
	return progress==W


func bounds(metric: int) -> Vector2:
	return scale(limits[metric],metric)


static func scale(range_: Vector2, metric: int) -> Vector2:
	if metric==1:
		var cap := maxf(.1,maxf(absf(range_.x),absf(range_.y)))
		return Vector2(-cap,cap)
	if range_.y-range_.x<.01: return Vector2(0.,maxf(range_.y,.1))
	return range_
