# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## The only collider here is the stone in the flight model. These four
## render batches can be evaluated at any past instant without respawning
## particles or integrating their state at the display rate.

const Flight := preload("res://sim/flight.gd")
const Meteor := preload("res://sim/meteor.gd")
const Warmup := preload("res://world/weather_warmup.gd")
const ROCK := preload("res://world/meteor_rock.gdshader")
const TRAIL := preload("res://world/meteor_trail.gdshader")
const TORN := preload("res://world/meteor_chips.gdshader")
const HAZE := preload("res://world/meteor_mist.gdshader")
var stone: MeshInstance3D
var tail: MeshInstance3D
var sheets: MultiMeshInstance3D
var dust: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var _origin := Vector3.INF


func _ready() -> void:
	visible = false
	if DisplayServer.get_name()=="headless": return
	_rng.seed = 19890113
	stone = _single(_meteorite(),ROCK)
	tail = _single(_quad(),TRAIL)
	sheets = _spray(_curl(),TORN,134)
	dust = _spray(_quad(),HAZE,33)


func _set_up(node: GeometryInstance3D,shader: Shader) -> void:
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if shader == ROCK:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var mat := ShaderMaterial.new()
	mat.shader = shader
	node.material_override = mat
	add_child(node)
	# Use a sibling in the always-visible main scene, outside our hidden subtree.
	Warmup.once(node,mat,get_parent())


func _single(mesh: Mesh,shader: Shader) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	_set_up(node,shader)
	return node


func _spray(mesh: Mesh,shader: Shader,count: int) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = count
	for i in count:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
		batch.set_instance_custom_data(i,Color(_rng.randf(),_rng.randf(),_rng.randf(),_rng.randf()))
	batch.custom_aabb = AABB(Vector3.ONE*-115.,Vector3.ONE*230.)
	node.multimesh = batch
	_set_up(node,shader)
	return node


static func _quad() -> QuadMesh:
	var rect := QuadMesh.new()
	rect.size = Vector2.ONE
	return rect


static func _triangle(mesh: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,rounded := false) -> void:
	var n := (c-a).cross(b-a).normalized()
	if rounded and n.dot(a)<0.:
		var swap := c
		c = b
		b = swap
		n = -n
	for p: Vector3 in [a,b,c]:
		mesh.set_normal(n.lerp(p.normalized(),.18).normalized() if rounded else n)
		mesh.add_vertex(p)


func _meteorite() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := PackedVector3Array()
	const COUNT := 16
	for row in 10:
		var ring := PackedVector3Array()
		for i in COUNT:
			var phi := (row+_rng.randf_range(-.17,.17))*PI/9.
			var theta := (i+_rng.randf_range(-.15,.15))*TAU/COUNT
			var radius := _rng.randf_range(.88,1.072)+.075*cos(theta*3.+row*.58)
			var point := Vector3(cos(theta)*sin(phi)*1.12,cos(phi),sin(theta)*sin(phi)*.87)*radius
			if row==0: point = Vector3.UP
			if row==9: point = Vector3.DOWN*.89
			ring.append(point)
		if row>0:
			for i in COUNT:
				if row!=1: _triangle(mesh,last[i-1],last[i],ring[i],true)
				if row!=9: _triangle(mesh,last[i-1],ring[i],ring[i-1],true)
		last = ring
	return mesh.commit()


static func _curl() -> ArrayMesh:
	# Torn ribbon with a twisted edge and two folds. Viewed from either skin.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-.51,.04,-.13)
	var b := Vector3(-.35,-.37,.08)
	for pair in [[Vector3(-.14,.27,.01),Vector3(-.05,-.24,.18)],
			[Vector3(.21,.32,.09),Vector3(.23,-.23,-.03)],
			[Vector3(.44,.05,-.07),Vector3(.51,-.13,-.29)]]:
		_triangle(mesh,a,b,pair[1])
		_triangle(mesh,a,pair[1],pair[0])
		a = pair[0]
		b = pair[1]
	return mesh.commit()


func _scatter(m: Meteor) -> void:
	_origin = m.contact
	var inverse := m.contact_basis.transposed()
	for node in [sheets,dust]:
		node.global_transform = Transform3D(m.contact_basis,m.contact)
		var mat: ShaderMaterial = node.material_override
		mat.set_shader_parameter(&"wind",inverse*m.wind)
		mat.set_shader_parameter(&"wing",inverse*m.wing_velocity)
		mat.set_shader_parameter(&"relative",inverse*(m.strike_velocity-m.wing_velocity))
		mat.set_shader_parameter(&"down",inverse*Vector3.DOWN)
		mat.set_shader_parameter(&"bore",maxf(m.radius,m.diameter*.5))
		mat.set_shader_parameter(&"power",clampf(sqrt(m.spent_j/7450.),.15,1.18))


func sync(m: Meteor, f: Flight, camera: Camera3D, front: bool, rate: float, lag: float) -> void:
	if not stone: return
	if front or m.phase==Meteor.READY:
		if visible: visible = false
		_origin = Vector3.INF
		return
	# The stone and the wing are swept at the beginning of a physics tick.
	# Correct for the sub-tick delay of the interpolated camera in live flight.
	var dt := 1./120. - lag
	var age := f.time_s-m.collision_s - lag
	var rock := m.phase!=Meteor.LANDED and camera.global_position.distance_squared_to(m.position)<150.*150.
	var flakes := m.collision_s>=0. and age<1.35 and age>=-.0001
	if not rock and not flakes:
		if visible: visible = false
		return
	visible = true
	stone.visible = rock
	tail.visible = rock
	if rock:
		var t := f.time_s-m.started_s-lag
		var axis := Vector3(.461,.419,.782).normalized()
		var at := m.position + m.velocity*dt
		stone.global_transform = Transform3D(Basis(axis,13.1*t).scaled(Vector3.ONE*m.radius),at)
		var streak := (f.velocity-m.velocity)*.022*rate
		var along := streak.normalized()
		var side := along.cross(camera.global_position-at).normalized()
		if side.length_squared()<.5 or streak.length_squared()<.0001:
			tail.visible = false
		else:
			var face := side.cross(along)
			tail.global_transform = Transform3D(Basis(side*m.radius*2.5,streak,face),at+streak*.5)
	sheets.visible = flakes
	dust.visible = flakes and age<.36
	if flakes:
		if _origin!=m.contact: _scatter(m)
		sheets.material_override.set_shader_parameter(&"age",age)
		if dust.visible: dust.material_override.set_shader_parameter(&"age",age)
