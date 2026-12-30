# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Situa uma seção da grade no mesmo referencial da aeronave. A fase
## das fitas é somente uma indicação de sentido em um campo estático.
const Volume := preload("res://sim/flow_volume.gd")
const Slice := preload("res://sim/flow_slice.gd")
const Stage := preload("res://aircraft/tunnel_stage.gd")
const Trails := preload("res://aircraft/lab_trails.gd")
const Flow := preload("res://sim/flow_field.gd")
const SECTION := preload("res://aircraft/section.gdshader")
var stage: Stage
var volume: Volume
var section := MeshInstance3D.new()
var filaments := Node3D.new()
var surface := ShaderMaterial.new()
var _strips: Array[ShaderMaterial] = []
var _saved: Dictionary
var _phase := 0.
var _muted := false
var _origin := Vector3.ZERO


func enter(s: Stage, job: Volume, layer: Slice, tex: Texture2D) -> void:
	stage = s
	volume = job
	_saved = {"view":s.view,"target":s.target,"distance":s.distance,"yaw":s.yaw,
		"pitch":s.pitch,"adjusted":s._adjusted,"vector_mode":s.vector_mode,"grid":s.draw_grid,"trails":s.trails.active}
	stage.vector_mode = 3
	stage.trails.active = false
	stage.draw_grid = false
	stage.view = 0
	add_child(section)
	add_child(filaments)
	var quad := QuadMesh.new()
	quad.size = Vector2(Slice.W,Slice.H)*layer.step
	section.mesh = quad
	section.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.shader = SECTION
	surface.render_priority = -6
	section.material_override = surface
	var h: Vector3 = Slice.AXIS_H[layer.plane]
	var v: Vector3 = Slice.AXIS_V[layer.plane]
	section.basis = Basis(h,v,h.cross(v))
	var curves := Trails.Curves.new()
	curves.field.paths = job.lines.paths
	curves.field.kinds = job.lines.kinds
	curves.speed = maxf(.01,layer.field._speed)
	if DisplayServer.get_name()!="headless":
		for kind in [Flow.FREE,Flow.LEAK,Flow.WAKE]:
			var arrays := curves._pack(kind,layer.step*(20. if kind==Flow.LEAK else 26.))
			if arrays.is_empty(): continue
			var geometry := ArrayMesh.new()
			geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var paint := ShaderMaterial.new()
			paint.shader = Trails.RIBBON
			paint.set_shader_parameter("layer",kind)
			paint.set_shader_parameter("phase_speed",.88 if kind==Flow.FREE else 1.35)
			paint.set_shader_parameter("brightness",.81 if kind==Flow.FREE else 1.2)
			var node := MeshInstance3D.new()
			node.mesh = geometry
			node.material_override = paint
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			filaments.add_child(node)
			_strips.append(paint)
	_origin = layer.center
	change_layer(layer,tex)
	reset_camera()


func reset_camera() -> void:
	stage.target = _origin
	stage.distance = volume.source.step*135.
	match volume.source.plane:
		0:
			stage.yaw = -1.93
			stage.pitch = .47
		1:
			stage.yaw = -.43
			stage.pitch = .32
		2:
			stage.yaw = -.31
			stage.pitch = 1.17
	if volume.lines.disk_lines>0 and volume.source.plane==1:
		# Olhar pelo nariz. Pelo outro lado o capô esconde o centro.
		stage.yaw = -2.61
		stage.pitch = .28
	# Sob a fuselagem, olhar pela parte de baixo e do lado livre
	# da boca. Facilita distinguir o bocal do interior da cápsula.
	if volume.ports.size()==1 and not stage.bench.generic:
		var out := volume.ports[0].outlet
		match volume.source.plane:
			0:
				stage.yaw = -1.27 if out else -1.87
				stage.pitch = -.28
			1:
				stage.yaw = -.43 if out else -2.71
				stage.pitch = -.32
			2: stage.pitch = -1.17
	stage.orbit(Vector2.ZERO)


func zoom(delta: float) -> void:
	var h := volume.source.step
	stage.distance = clampf(stage.distance*exp(delta),h*19.,maxf(h*310.,stage.bench.diameter*2.1))
	stage.orbit(Vector2.ZERO)


func change_layer(layer: Slice, tex: Texture2D) -> void:
	section.position = layer.center
	surface.set_shader_parameter("field",tex)


func hide_plane() -> void:
	_muted = not _muted
	section.visible = not _muted


func update(dt: float, at: Vector2i) -> void:
	_phase += dt
	surface.set_shader_parameter("probe",(Vector2(at)+Vector2(.5,.5))/Vector2(Slice.W,Slice.H))
	for paint in _strips:
		paint.set_shader_parameter("elapsed_s",_phase)
		paint.set_shader_parameter("width_m",stage._pixel*2.15)


func leave() -> void:
	stage.view = _saved.view
	stage.target = _saved.target
	stage.distance = _saved.distance
	stage.pitch = _saved.pitch
	stage.yaw = _saved.yaw
	stage._adjusted = _saved.adjusted
	stage.vector_mode = _saved.vector_mode
	stage.draw_grid = _saved.grid
	stage.trails.active = _saved.trails
	stage._pose()
	visible = false
	queue_free()
