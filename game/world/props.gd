extends RefCounted
## Bake many static props into a handful of calls per sector.
## All dimensions are full size, pivots at the centre, +Z is the local facade.

const BOX := 0
const COLUMN := 1
const CONE := 2
const LIGHT := 3
const GLASS := 4
const ROOF := 5
const WALL := 6
const WINDOW := 7
var windows: StandardMaterial3D
var anchor := Transform3D.IDENTITY
var _groups: Dictionary = {}


func place(base: Vector3, yaw := 0.0) -> void:
	anchor = Transform3D(Basis(Vector3.UP, yaw), base)


func part(pos: Vector3, dimensions: Vector3, color: Color, rotation := Vector3.ZERO, shape := BOX) -> void:
	var xf := anchor * Transform3D(Basis.from_euler(rotation).scaled_local(dimensions), pos)
	if not _groups.has(shape):
		_groups[shape] = [[], []]
	var arrays: Array = _groups[shape]
	arrays[0].append(xf)
	arrays[1].append(color)


func post(x: float, z: float, r: float, h: float, tint: Color, base := 0.0) -> void:
	part(Vector3(x, base + h*.5,z), Vector3(2*r,h,2*r),tint, Vector3.ZERO, COLUMN)


func beam(a: Vector3, b: Vector3, width: float, height: float, color: Color) -> void:
	var delta := b-a
	var uv := Vector3.UP if absf(delta.normalized().y) < .999 else Vector3.FORWARD
	var frame := Basis.looking_at(delta,uv)
	part((a+b)*.5, Vector3(width,height,delta.length()),color,frame.get_euler())


func roof(width: float, depth: float, height: float, overhang: float, rise: float, color: Color) -> void:
	var pitch := atan2(rise, width * .5)
	for s in [-1.0,1.0]:
		var dx: float = width/2+overhang
		part(Vector3(s*dx*.5, height+rise-tan(pitch)*dx*.5,0),Vector3(dx/cos(pitch)+.07,.14,depth+overhang*2),
				color, Vector3(0,0,-pitch*s),ROOF)
	# Triangular gables, produced with a shear instead of hundreds of extra planks.
	for sign_z in [-1.0, 1.0]:
		var span := width * .5
		var slope := Vector3(span, rise, 0)
		var opposite := Vector3(-span, rise, 0)
		var xf := Transform3D(Basis(slope,opposite,Vector3(0,0,.14)), Vector3(0,height,sign_z * (depth - .18) * .5))
		if not _groups.has(BOX): _groups[BOX] = [[],[]]
		_groups[BOX][0].append(anchor * xf)
		_groups[BOX][1].append(color.lightened(.12))


func _primitive(kind: int) -> Mesh:
	if kind == COLUMN or kind == CONE:
		var cylinder := CylinderMesh.new()
		cylinder.radial_segments = 12
		cylinder.rings = 1
		cylinder.height = 1.0
		cylinder.bottom_radius = .5
		cylinder.top_radius = .5 if kind == COLUMN else .008
		return cylinder
	return BoxMesh.new()


func flush(parent: Node3D, distance := 0.0, cast := true) -> void:
	for key in _groups:
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.mesh = _primitive(key)
		var data: Array = _groups[key]
		m.instance_count = data[0].size()
		for i in m.instance_count:
			m.set_instance_transform(i, data[0][i])
			m.set_instance_color(i, data[1][i])
		var batch := MultiMeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = .86
		if key == LIGHT:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(2.0,2.0,2.0)
		if key == GLASS or key == WINDOW:
			mat.metallic = .58
			mat.roughness = .2
			if key == WINDOW:
				mat.emission_enabled = true
				mat.emission = Color("ffd4a2")
				mat.emission_energy_multiplier = 0.
				windows = mat
		if key == WALL or key == ROOF:
			var facade := ShaderMaterial.new()
			facade.shader = preload("res://world/siding.gdshader")
			facade.set_shader_parameter("roof", key == ROOF)
			batch.material_override = facade
		else:
			batch.material_override = mat
		batch.multimesh = m
		if not cast or key == LIGHT:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = distance
		parent.add_child(batch)
	_groups.clear()
