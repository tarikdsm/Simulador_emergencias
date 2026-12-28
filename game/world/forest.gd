extends Node3D
## All trees are indexed for collision. Rendering uses one distant surface per
## coarse cell and materializes detailed species only around the current camera.

const DETAIL_SHADER := preload("res://world/forest_detail.gdshader")
const DISTANT_SHADER := preload("res://world/forest_distant.gdshader")
const SHADE_SHADER := preload("res://world/forest_shade.gdshader")
const FOLIAGE := preload("res://art/forest/foliage.png")
const DISTANT := preload("res://art/forest/distant.png")
const DISTANT_NORMALS := preload("res://art/forest/distant_normals.png")
const CELL := 128.0
const FAR_CELL := 768.0
const UPDATE_DISTANCE := 22.0
# Large review jumps can alternate between two disjoint regions. Retain
# about one extra view at most, with no new cache entries in normal flight.
const REVIEW_LAYERS := [0, 164, 308]
const REVIEW_JUMP := 2.0 * CELL
const RETIRE_PER_FRAME := 8
const RANGES := [Vector3(78, 370, 4300), Vector3(145, 650, 6800), Vector3(215, 920, 9800)]
const TRUNK_RATIO := [0.018, 0.013, 0.020, 0.019]
const SPREAD := [1.20, 1.17, 1.45, 1.40]
const LIGHTNESS := [0.61, 0.38, 0.44, 0.33]


class Batch:
	var data := PackedFloat32Array()
	var lo := Vector3.INF
	var hi := -Vector3.INF

	func add(base: Vector3, record: PackedFloat32Array) -> void:
		data.append_array(record)
		lo = lo.min(base)
		hi = hi.max(base)


class Tile:
	var species: Dictionary[int, Batch] = {}
	var lo := Vector3.INF
	var hi := -Vector3.INF

	func add(base: Vector3, kind: int, record: PackedFloat32Array) -> void:
		if not species.has(kind):
			species[kind] = Batch.new()
		species[kind].add(base, record)
		lo = lo.min(base)
		hi = hi.max(base)


var tree_count := 0
var ground_shade := true
var reviewing := false
var sun: DirectionalLight3D
var _light_axis := Vector3.ZERO
var _tiles: Dictionary[Vector2i, Tile] = {}
var _live: Dictionary[Vector3i, Node3D] = {}
var _recent: Dictionary[Vector3i, Node3D] = {}
var _groups: Array[MultiMeshInstance3D] = []
var _shade_groups: Array[MultiMeshInstance3D] = []
var _meshes: Array[ArrayMesh] = []
var _materials: Array[ShaderMaterial] = []
var _distant := ShaderMaterial.new()
var _shade := ShaderMaterial.new()
var _last_eye := Vector3.INF
var _quality := -1
var _extras := PackedVector4Array()


## Optional. Call before build() to include farm trees in the same LOD and collision grids.
func add_farm_tree(x: float, z: float, height: float = 19.0, variant: float = 0.25) -> void:
	_extras.append(Vector4(x, z, height, variant))


func build(environment) -> void:
	_load_meshes()
	var trees := FileAccess.get_file_as_bytes("res://art/terrain/trees.bin").to_vector4_array()
	trees.append_array(_extras)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41175
	var far_batches: Dictionary[Vector2i, Batch] = {}
	for tree in trees:
		var x := tree.x
		var z := tree.y
		var height := tree.z
		var variant := tree.w
		var base := Vector3(x, environment.ground(x, z), z)
		var kind := 0 if variant < .18 else (1 if variant < .36 else (2 if variant < .74 else 3))
		var width: float = height * rng.randf_range(.82, 1.18) * SPREAD[kind]
		var yaw := rng.randf_range(-PI, PI)
		var c := cos(yaw) * width
		var s := sin(yaw) * width
		# RenderingServer's row-major 3x4 transform followed by four custom floats.
		var record := PackedFloat32Array([
			c, 0.0, s, x, 0.0, height, 0.0, base.y, -s, 0.0, c, z,
			kind, rng.randf_range(.72, 1.25) * LIGHTNESS[kind], rng.randf_range(.86, 1.14), rng.randf()
		])
		var coarse_key := Vector2i(floori(x / FAR_CELL), floori(z / FAR_CELL))
		if not far_batches.has(coarse_key):
			far_batches[coarse_key] = Batch.new()
		far_batches[coarse_key].add(base, record)
		var fine_key := Vector2i(floori(x / CELL), floori(z / CELL))
		if not _tiles.has(fine_key):
			_tiles[fine_key] = Tile.new()
		_tiles[fine_key].add(base, kind, record)
		environment.obstacles.add_tree(base, height, width * TRUNK_RATIO[kind])
	tree_count = trees.size()
	var card := QuadMesh.new()
	card.material = _distant
	for batch in far_batches.values():
		var group := _group(card, batch, false)
		# Keep distant batches in place. The shader cuts individual trees at
		# staggered ranges, so a whole sector never disappears along one line.
		group.visibility_range_end = RANGES[1].z * 1.14 + FAR_CELL
		_groups.append(group)
		add_child(group)
		# Share the instance buffer, but cull the ground shading independently.
		if ground_shade:
			var shade := MultiMeshInstance3D.new()
			shade.multimesh = group.multimesh
			shade.material_override = _shade
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shade.visibility_range_end = 3600.0 + FAR_CELL
			_shade_groups.append(shade)
			add_child(shade)


func _load_meshes() -> void:
	_distant.shader = DISTANT_SHADER
	_distant.set_shader_parameter("atlas", DISTANT)
	_distant.set_shader_parameter("normals", DISTANT_NORMALS)
	_shade.shader = SHADE_SHADER
	_shade.set_shader_parameter("atlas", DISTANT)
	# Ground contact belongs below the atmospheric layer (priority -96).
	_shade.render_priority = -110
	for lod in 2:
		var material := ShaderMaterial.new()
		material.shader = DETAIL_SHADER
		material.set_shader_parameter("foliage", FOLIAGE)
		material.set_shader_parameter("detailed", lod == 0)
		_materials.append(material)
	var file := FileAccess.open("res://art/forest/branches.bin", FileAccess.READ)
	var header := file.get_buffer(4).get_string_from_ascii()
	assert(header == "SVF1")
	for i in 8:
		var vertex_count := file.get_32()
		var index_count := file.get_32()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(12 * vertex_count).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(12 * vertex_count).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(8 * vertex_count).to_vector2_array()
		var brightness := file.get_buffer(4 * vertex_count).to_float32_array()
		var colors := PackedColorArray()
		for shade in brightness:
			colors.append(Color(shade, shade, shade))
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(4 * index_count).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _materials[i % 2])
		_meshes.append(mesh)


func _group(mesh: Mesh, batch: Batch, shadows: bool) -> MultiMeshInstance3D:
	var group := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = batch.data.size() >> 4
	mm.custom_aabb = AABB(batch.lo, batch.hi - batch.lo).grow(34.0)
	mm.buffer = batch.data
	group.multimesh = mm
	if not shadows:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return group


func _trim_recent(limit: int) -> void:
	# Dictionary iteration preserves insertion order. Evict oldest layers first.
	var oldest := _recent.keys()
	for i in oldest.size() - limit:
		var key: Vector3i = oldest[i]
		_recent[key].queue_free()
		_recent.erase(key)


func update_view(eye: Vector3, quality: int = 1) -> void:
	if ground_shade and sun and _light_axis != sun.basis.z:
		_light_axis = sun.basis.z
		# A low sun displaces the soft canopy footprint. Bound its length so
		# steep valleys and distant terrain cannot receive a detached shadow.
		var to_light := Vector2(_light_axis.x, _light_axis.z)
		var offset := (to_light * (.56 / maxf(.24, _light_axis.y))).limit_length(1.0)
		_shade.set_shader_parameter("offset", offset)
		_shade.set_shader_parameter("strength", clampf(sun.light_energy / 1.5, .38, 1.0))
	var limit: int = REVIEW_LAYERS[quality] if reviewing else 0
	# Spread cleanup over several frames when leaving review or reducing
	# quality. This runs even while the camera is stationary.
	if _recent.size() > limit:
		_trim_recent(maxi(limit, _recent.size() - RETIRE_PER_FRAME))
	var distance_moved_sq := eye.distance_squared_to(_last_eye)
	if quality == _quality and distance_moved_sq < UPDATE_DISTANCE * UPDATE_DISTANCE:
		return
	var keep_previous := limit > 0 and quality == _quality and distance_moved_sq >= REVIEW_JUMP * REVIEW_JUMP
	_last_eye = eye
	var ranges: Vector3 = RANGES[quality]
	if quality != _quality:
		_quality = quality
		for material in _materials:
			material.set_shader_parameter("ranges", Vector2(ranges.x, ranges.y))
		_distant.set_shader_parameter("begin_distance", ranges.y)
		_distant.set_shader_parameter("end_distance", ranges.z)
		# A wider mip footprint suppresses bright subpixel leaves. A slightly
		# lower cut keeps narrow branches visible at the same projected size.
		var low := quality == 0
		_distant.set_shader_parameter("canopy", Vector4(.55, .36, .64, .96) if low else Vector4(1.12, .30, .60, .90))
		_distant.set_shader_parameter("far_color", Vector4(.37, 0., -.29, .84) if low else Vector4(.43, .04, -.37, .79))
		# The contact patch still reaches the trunk when the directional
		# shadow falls down a steep slope. Both passes reuse the same batch.
		var fade := Vector2(1800., 3600.) if low else Vector2(2300., 4300.)
		_shade.set_shader_parameter("fade_distance", fade)
		_shade.set_shader_parameter("contact_profile", Vector3(.27, .21, .40) if low else Vector3(.64, .31, .48))
		_shade.set_shader_parameter("shadow_limit", [165.0, 430.0, 700.0][quality])
		for group in _shade_groups:
			group.visibility_range_end = fade.y + FAR_CELL
		for group in _groups:
			group.visibility_range_end = ranges.z * 1.14 + FAR_CELL

	# Keep enough overlap for camera motion and per-instance variation between
	# updates. Altitude culls detailed tiles during a high pass over the valley.
	var limits := Vector2(ranges.x, ranges.y) * 1.14 + Vector2.ONE * (UPDATE_DISTANCE + 10.0)
	var wanted: Dictionary[Vector3i, Tile] = {}
	for z in range(floori((eye.z - limits.y) / CELL), floori((eye.z + limits.y) / CELL) + 1):
		for x in range(floori((eye.x - limits.y) / CELL), floori((eye.x + limits.y) / CELL) + 1):
			var tile: Tile = _tiles.get(Vector2i(x, z))
			if tile == null:
				continue
			var distance_sq := eye.distance_squared_to(eye.clamp(tile.lo, tile.hi))
			if distance_sq < limits.y * limits.y:
				wanted[Vector3i(x, z, 1)] = tile
			if distance_sq < limits.x * limits.x:
				wanted[Vector3i(x, z, 0)] = tile
	for key in _live.keys():
		if not wanted.has(key):
			if keep_previous:
				_recent[key] = _live[key]
				_recent[key].visible = false
			else:
				_live[key].queue_free()
			_live.erase(key)
	for key in wanted:
		if _live.has(key):
			continue
		if not _recent.is_empty() and _recent.has(key):
			_live[key] = _recent[key]
			_recent.erase(key)
			_live[key].visible = true
			continue
		var layer := Node3D.new()
		var tile := wanted[key]
		for kind in tile.species:
			layer.add_child(_group(_meshes[kind * 2 + key.z], tile.species[kind], key.z == 1))
		add_child(layer)
		_live[key] = layer
	if keep_previous and _recent.size() > limit:
		_trim_recent(limit)
