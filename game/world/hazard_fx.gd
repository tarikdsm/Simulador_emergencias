# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Granizo e microexplosão. Todos os tempos são da simulação gravada.
## A apresentação só lê o estado. A física não consulta estes lotes.

const Trainer := preload("res://aircraft/trainer.gd")
const Region := preload("res://world/region.gd")
const Landscape := preload("res://world/landscape.gd")
const Flight := preload("res://sim/flight.gd")
const Hazards := preload("res://sim/hazards.gd")
const Structure := preload("res://sim/structure.gd")
const Warmup := preload("res://world/weather_warmup.gd")
const Marks := preload("res://world/hazard_marks.gd")
const CELL := preload("res://world/hazard_column.gdshader")
const STONES := preload("res://world/hail_ice.gdshader")
const DROPS := preload("res://world/hazard_rain.gdshader")
const OUTFLOW := preload("res://world/burst_outflow.gdshader")

var local_rain := 0.
var _plane: Trainer
var _landscape: Landscape
var _left := Marks.new()
var _right := Marks.new()
var _glass := Marks.new()
var _hail: MeshInstance3D
var _burst: MeshInstance3D
var _ice: MultiMeshInstance3D
var _chips: MultiMeshInstance3D
var _rain: MultiMeshInstance3D
var _spray: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var _recent := PackedVector4Array()


func bind(plane: Trainer, landscape: Landscape) -> void:
	visible = false
	if DisplayServer.get_name() == "headless": return
	_plane = plane
	_landscape = landscape
	_rng.seed = 101821
	_recent.resize(6)
	_left.bind(plane.parts.wing_l, false, true, get_parent())
	_right.bind(plane.parts.wing_r, false, false, get_parent())
	_glass.bind(plane.parts.Windows, true, true, get_parent())
	_burst = _column(false)
	_hail = _column(true)
	_spray = _batch(QuadMesh.new(), OUTFLOW, 840, -77)
	_fields(_spray.material_override)
	_spray.material_override.set_shader_parameter(&"radius", Hazards.BURST_RADIUS)
	_spray.material_override.set_shader_parameter(&"speed", Hazards.BURST_SPEED)
	_rain = _batch(QuadMesh.new(), DROPS, 13440, -35)
	var pellet := _stone()
	_ice = _batch(pellet, STONES, 4712, -26)
	_ice.material_override.set_shader_parameter(&"extents", Vector2(Hazards.HAIL_WIDTH,Hazards.HAIL_LENGTH))
	_chips = _batch(pellet, STONES, 6*23, -25, false)
	_chips.material_override.set_shader_parameter(&"shatter", true)


func _exit_tree() -> void:
	if is_instance_valid(_plane): _clear()


func _setup(node: GeometryInstance3D, shader: Shader, priority: int, warm: bool) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visible = false
	add_child(node)
	if warm: Warmup.once(node, mat, get_parent())


func _fields(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter(&"terrain", _landscape.terrain_material.get_shader_parameter(&"elevation"))
	mat.set_shader_parameter(&"field", _landscape.sky_material.get_shader_parameter(&"night_field"))


func _column(hail: bool) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.ignore_occlusion_culling = true
	node.custom_aabb = AABB(Vector3.ONE*-20., Vector3.ONE*40.)
	_setup(node, CELL, -81 if hail else -82, not hail)
	_fields(node.material_override)
	node.material_override.set_shader_parameter(&"hail", hail)
	return node


func _batch(mesh: Mesh, shader: Shader, count: int, priority: int, warm := true) -> MultiMeshInstance3D:
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = shader != DROPS
	field.mesh = mesh
	field.instance_count = count
	if field.use_custom_data:
		for i in count:
			field.set_instance_custom_data(i, Color(_rng.randf(),_rng.randf(),_rng.randf(),_rng.randf()))
	var reach := 1450. if shader == OUTFLOW else 28.
	field.custom_aabb = AABB(Vector3.ONE*-reach,Vector3.ONE*2.*reach)
	var node := MultiMeshInstance3D.new()
	node.multimesh = field
	_setup(node, shader, priority, warm)
	return node


# Icosaedro irregular e uma cauda no mesmo lote. O shader gira as faces
# em torno de eixos independentes e orienta a cauda pelo vento aparente.
func _stone() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	for i in 5:
		var a := float(i)*TAU/5.
		top.append(Vector3(.94*cos(a),.47,.88*sin(a))*_rng.randf_range(.91,1.04))
		a += PI/5.
		bottom.append(Vector3(.91*cos(a),-.44,.87*sin(a))*_rng.randf_range(.93,1.05))
	for i in 5:
		for face in [[Vector3.UP,top[i],top[i-1]], [Vector3.DOWN,bottom[i-1],bottom[i]],
				[top[i-1],top[i],bottom[i-1]], [bottom[i],bottom[i-1],top[i]]]:
			var a: Vector3 = face[0]
			var n: Vector3 = (face[2]-a).cross(face[1]-a).normalized()
			if n.dot(a) < 0.: n = -n
			for p in face:
				surface.set_normal(n)
				surface.set_uv(Vector2(-1.,-1.))
				surface.add_vertex(p)
	for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		surface.set_normal(Vector3.FORWARD)
		surface.set_uv(uv)
		surface.add_vertex(Vector3(uv.x,uv.y,0.))
	return surface.commit()


func _clear() -> void:
	local_rain = 0.
	visible = false
	_left.clear()
	_right.clear()
	_glass.clear()


func sync(f: Flight, env: Region, camera: Camera3D, inside: bool, front: bool, rate: float) -> void:
	var h := env.hazards
	local_rain = 0.
	if front or (h.hail_strength <= 0. and h.microburst_strength <= 0. and h.hail_hits == 0):
		if visible: _clear()
		return
	local_rain = h.hail*.59
	if h.microburst_strength > .0001:
		var d := f.position - h.microburst_center
		var shaft := h.microburst_strength * (1.-smoothstep(.35,1.27,Vector2(d.x,d.z).length()/Hazards.BURST_RADIUS))
		local_rain = maxf(local_rain, shaft*(1.-smoothstep(570.,1110.,d.y)))
	if not _plane: return
	if not visible: visible = true
	var night := env.daylight == 3
	var eye := camera.global_position
	var sun := _landscape.sun.basis.z
	var burst := h.microburst_strength > .0001
	var hail := h.hail_strength > .0001
	_burst.visible = burst
	_spray.visible = burst
	_hail.visible = hail
	if burst:
		_burst.material_override.set_shader_parameter(&"inside",inside)
		_cloud(_burst, h.microburst_center, h.microburst_age_s, h.microburst_strength, Vector3.FORWARD, sun, night, eye)
		_spray.global_position = h.microburst_center
		var mat: ShaderMaterial = _spray.material_override
		mat.set_shader_parameter(&"center", h.microburst_center)
		mat.set_shader_parameter(&"clock", h.microburst_age_s)
		mat.set_shader_parameter(&"strength", h.microburst_strength)
		mat.set_shader_parameter(&"night", night)
	if hail:
		_hail.material_override.set_shader_parameter(&"inside",inside)
		_cloud(_hail,h.hail_center,h.hail_age_s,h.hail_strength,h.hail_axis,sun,night,eye)
	# Esta chuva usa a velocidade do avião. Uma câmera distante vê a
	# precipitação volumétrica, sem os riscos do vento relativo na lente.
	_rain.visible = local_rain > .004 and env.weather != 2 and eye.distance_squared_to(f.position) < 30.*30.
	if _rain.visible:
		_rain.global_position = eye
		var mat: ShaderMaterial = _rain.material_override
		mat.set_shader_parameter(&"night", night)
		mat.set_shader_parameter(&"clock", f.time_s)
		mat.set_shader_parameter(&"rate", rate)
		mat.set_shader_parameter(&"wind", f.wind)
		mat.set_shader_parameter(&"direction", f.wind-f.velocity)
		mat.set_shader_parameter(&"intensity", local_rain)
	_falling(f, h, eye, sun, night, rate)
	_left.sync(h.hail_dents_l)
	_right.sync(h.hail_dents_r)
	_glass.sync(h.hail_glass, inside, night)


func _cloud(node: MeshInstance3D, center: Vector3, clock: float, strength: float,
		axis: Vector3, sun: Vector3, night: bool, eye: Vector3) -> void:
	node.global_position = eye
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter(&"center", center)
	mat.set_shader_parameter(&"clock", clock)
	mat.set_shader_parameter(&"strength", strength)
	mat.set_shader_parameter(&"forward", axis)
	mat.set_shader_parameter(&"light_dir", sun)
	mat.set_shader_parameter(&"night", night)
	mat.set_shader_parameter(&"quality", _landscape.last_quality)


func _falling(f: Flight, h: Hazards, eye: Vector3, sun: Vector3, night: bool, rate: float) -> void:
	var reach := eye - h.hail_center
	_ice.visible = h.hail_strength > .001 and absf(reach.dot(h.hail_axis)) < Hazards.HAIL_LENGTH+19. \
			and absf(reach.dot(h.hail_axis.cross(Vector3.UP))) < Hazards.HAIL_WIDTH+19.
	_chips.visible = h.hail_last_s >= 0. and f.time_s-h.hail_last_s <= .237
	if _ice.visible:
		_ice.global_position = eye
		var mat: ShaderMaterial = _ice.material_override
		mat.set_shader_parameter(&"strength", h.hail_strength)
		mat.set_shader_parameter(&"center", h.hail_center)
		mat.set_shader_parameter(&"forward", h.hail_axis)
		mat.set_shader_parameter(&"ice", h.hail_velocity)
	if _chips.visible:
		_chips.global_position = _plane.global_position
		var count := 0
		for hit in h.hail_recent:
			var t := f.time_s-hit.w
			if t < 0. or t > .237: continue
			var p := Vector3(hit.x,hit.y,hit.z)
			if absf(p.x) < .73:
				p += f.frame_offset(&"fuselage",p)
			else:
				var key := &"wing_l" if p.x < 0. else &"wing_r"
				p += Structure.offset(f.flex[key],p)
			_recent[count] = Vector4(p.x,p.y,p.z,t)
			count += 1
		var mat: ShaderMaterial = _chips.material_override
		mat.set_shader_parameter(&"recent", _recent)
		mat.set_shader_parameter(&"count", count)
		mat.set_shader_parameter(&"body", _plane.global_basis)
		mat.set_shader_parameter(&"origin", _plane.global_position)
		mat.set_shader_parameter(&"wind", f.wind-f.velocity)
		mat.set_shader_parameter(&"angular", f.omega)
	if not _ice.visible and not _chips.visible: return
	for node in [_ice, _chips]:
		if not node.visible: continue
		var mat: ShaderMaterial = node.material_override
		mat.set_shader_parameter(&"age", h.hail_age_s)
		mat.set_shader_parameter(&"flow", h.hail_velocity-f.velocity)
		mat.set_shader_parameter(&"light_dir", sun)
		mat.set_shader_parameter(&"rate", rate)
		mat.set_shader_parameter(&"night", night)
