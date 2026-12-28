extends Node3D
## One stable world-space scatter grid follows the viewer while close to the ground.

const Region = preload("res://world/region.gd")
var batch := MultiMeshInstance3D.new()
var mat := ShaderMaterial.new()
var last_quality := -1
var env: Region


func build(region: Region, field: Texture2D = null, farm_sites: Texture2D = null) -> void:
	env = region
	if field == null:
		var img := Image.create_from_data(Region.SIDE,Region.SIDE,false,Image.FORMAT_RF,region.heights.to_byte_array())
		field = ImageTexture.create_from_image(img)
	mat.shader = preload("res://world/meadow.gdshader")
	mat.set_shader_parameter("countryside",preload("res://art/terrain/albedo.png"))
	mat.set_shader_parameter("elevation",field)
	if farm_sites:
		mat.set_shader_parameter("farm_sites",farm_sites)
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in 8:
		var angle := i*TAU/8.
		var normal := Vector3(cos(angle),0,sin(angle))
		var side := normal.cross(Vector3.UP)
		var base := normal*(.057+.047*(i%4))
		var apex := base + normal*.113 + Vector3.UP*(.32+.12*(i%5))
		vertices.append_array([base+side*.053,base-side*.053,apex])
		uv.append_array([Vector2.ZERO,Vector2.RIGHT,Vector2(.5,1.)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	batch.material_override = mat
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = mesh
	batch.multimesh.custom_aabb = AABB(Vector3(-18000.,-150.,-18000.),Vector3(36000.,2700.,36000.))
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)


func update_view(eye: Vector3, quality: int) -> void:
	if quality != last_quality:
		last_quality = quality
		var side: int = [112,208,288][quality]
		var scale: float = [.76,.63,.54][quality]
		batch.multimesh.instance_count = side * side
		var buffer := PackedFloat32Array()
		buffer.resize(12 * side * side)
		for i in range(0,buffer.size(),12):
			buffer[i] = 1.
			buffer[i+5] = 1.
			buffer[i+10] = 1.
		batch.multimesh.buffer = buffer
		mat.set_shader_parameter("side",side)
		mat.set_shader_parameter("step_size",scale)
		mat.set_shader_parameter("far_distance",float(side)*.48*scale)
	batch.visible = eye.y-env.ground(eye.x,eye.z) < 93.
