extends Node3D
## 16 m height samples, shared grids with skirts absorb the seams between detail levels.

const TILE := 2048
const SIDE := 16
const Region = preload("res://world/region.gd")
const Flight = preload("res://sim/flight.gd")
const GROUND_SHADER = preload("res://world/terrain.gdshader")
const WATER_SHADER = preload("res://world/water.gdshader")
const Weather = preload("res://world/weather.gd")

var environment := Environment.new()
var sun := DirectionalLight3D.new()
var terrain_material := ShaderMaterial.new()
var lake_material := ShaderMaterial.new()
var tiles: Array[MeshInstance3D] = []
var grids: Array[ArrayMesh] = []
var last_pos := Vector3.INF
var last_quality := -1
var sky_material := ShaderMaterial.new()
var last_weather := -1
var climate := Weather.new()
var _wake_visible := false


func build(region: Region) -> void:
	var world := WorldEnvironment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky_material.shader = preload("res://world/sky.gdshader")
	environment.sky.sky_material = sky_material
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 5.1
	environment.tonemap_exposure = 0.85
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.08
	environment.fog_height = 50.0
	environment.fog_height_density = 0.00049
	environment.fog_sun_scatter = 0.12
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.01
	environment.adjustment_contrast = 1.085
	world.environment = environment
	add_child(world)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 350.0
	sun.directional_shadow_split_1 = 0.044
	sun.directional_shadow_split_2 = 0.17
	sun.directional_shadow_split_3 = 0.43
	sun.shadow_bias = .035
	sun.shadow_normal_bias = .7
	add_child(sun)
	var raw := Image.create_from_data(Region.SIDE, Region.SIDE, false, Image.FORMAT_RF, region.heights.to_byte_array())
	var texture := ImageTexture.create_from_image(raw)
	terrain_material.shader = GROUND_SHADER
	terrain_material.set_shader_parameter("elevation", texture)
	terrain_material.set_shader_parameter("asphalt", preload("res://art/terrain/asphalt_02.jpg"))
	terrain_material.set_shader_parameter("countryside", preload("res://art/terrain/albedo.png"))
	terrain_material.set_shader_parameter("biomes", preload("res://art/terrain/biome.png"))
	var offsets := FileAccess.get_file_as_bytes("res://art/terrain/parcels.bin")
	var parcels := Image.create_from_data(513, 513, false, Image.FORMAT_RGH, offsets)
	terrain_material.set_shader_parameter("parcels", ImageTexture.create_from_image(parcels))
	terrain_material.set_shader_parameter("undergrowth", preload("res://art/forest/undergrowth.png"))
	terrain_material.set_shader_parameter("grass", preload("res://art/terrain/aerial_grass_rock.jpg"))
	terrain_material.set_shader_parameter("pasture", preload("res://art/terrain/grass_path_2.jpg"))
	terrain_material.set_shader_parameter("crags", preload("res://art/terrain/rocky_terrain_02.jpg"))
	for d in [128, 64, 32, 16]:
		grids.append(_grid(d))
	for row in SIDE:
		for col in SIDE:
			var tile := MeshInstance3D.new()
			tile.material_override = terrain_material
			tile.position = Vector3(col * TILE - Region.HALF, 0.0, row * TILE - Region.HALF)
			tile.custom_aabb = AABB(Vector3(0,-450,0), Vector3(TILE,2750,TILE))
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(tile)
			tiles.append(tile)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * Region.HALF * 2
	water.mesh = plane
	water.position.y = Region.WATER
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lake_material.shader = WATER_SHADER
	lake_material.set_shader_parameter("elevation", texture)
	lake_material.set_shader_parameter("ripples", preload("res://art/terrain/waves.png"))
	water.material_override = lake_material
	add_child(water)
	add_child(climate)
	climate.prepare(region, environment, sun, sky_material)
	set_weather(region.weather)
	update_view(Vector3.ZERO, 1)


func sync_water(f: Flight) -> void:
	# A replay can jump backward across first contact. Build the wake directly
	# from the current state, never by accumulating a delta per frame.
	lake_material.set_shader_parameter(&"clock", f.time_s)
	if f.in_water and f.time_s-f.ditch_time < 32.:
		var entry: Vector3 = f.ditch_entry
		var pos: Vector3 = f.position
		var vel: Vector3 = f.ditch_speed
		var speed := Vector2(vel.x,vel.z).length()
		lake_material.set_shader_parameter(&"trail", Vector4(entry.x,entry.z,pos.x,pos.z))
		lake_material.set_shader_parameter(&"touch", Vector3(f.time_s-f.ditch_time, speed, absf(vel.y)))
		_wake_visible = true
	elif _wake_visible:
		lake_material.set_shader_parameter(&"touch", Vector3(-1.,0.,0.))
		_wake_visible = false


func set_weather(mode: int, daylight := 0) -> void:
	climate.select(mode, daylight)
	if mode == last_weather: return
	last_weather = mode
	var storm := mode == 2
	terrain_material.set_shader_parameter("wet", 1.0 if storm else 0.0)
	lake_material.set_shader_parameter("storm", 1.0 if storm else 0.0)


func update_view(eye: Vector3, quality: int) -> void:
	climate.sync(eye, quality)
	if last_quality == quality and eye.distance_squared_to(last_pos) < 110.0 * 110.0:
		return
	if last_quality != quality:
		if quality <= 0:
			sun.directional_shadow_max_distance = 165.0
		elif quality == 1:
			sun.directional_shadow_max_distance = 430.0
		else:
			sun.directional_shadow_max_distance = 700.0
		environment.ssao_enabled = quality >= 1
		environment.ssao_radius = 0.6
		environment.ssao_intensity = 1.0
		environment.ssr_enabled = quality == 2
	last_pos = eye
	last_quality = quality
	var factor: float = [0.72, 1.0, 1.48][quality]
	for tile in tiles:
		# Render the nearest instance of every periodic cell. The vertex
		# shader fetches heights at its original survey coordinates.
		var offset := tile.position - eye + Vector3(1024,0,1024)
		if absf(offset.x) > Region.HALF:
			tile.position.x += wrapf(offset.x,-Region.HALF,Region.HALF)-offset.x
		if absf(offset.z) > Region.HALF:
			tile.position.z += wrapf(offset.z,-Region.HALF,Region.HALF)-offset.z
		var d := (eye - tile.position - Vector3(1024, 0, 1024)).abs()
		var dist := Vector2(maxf(0, d.x - 1024.0), maxf(0, d.z - 1024.0)).length() / factor
		var lod := 0 if dist < 1900 else (1 if dist < 4700 else (2 if dist < 8300 else 3))
		if tile.mesh != grids[lod]:
			tile.mesh = grids[lod]


func _grid(segments: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var size := float(TILE) / segments
	var stride := segments + 1
	for z in stride:
		for x in stride:
			vertices.append(Vector3(x * size, 0, z * size))
			if z < segments and x < segments:
				var i := z * stride + x
				indices.append_array(PackedInt32Array([i, i+1, i+stride, i+1, i+stride+1, i+stride]))
	for side in 4:
		var first := vertices.size()
		for a in stride:
			var v := Vector3(a * size, 0, 0)
			if side == 1: v = Vector3(TILE, 0, a * size)
			if side == 2: v = Vector3(TILE-a*size, 0, TILE)
			if side == 3: v = Vector3(0, 0, TILE-a*size)
			vertices.append(v)
			vertices.append(v - Vector3.UP * size * 2.1)
			if a < segments:
				var i := first + 2 * a
				indices.append_array(PackedInt32Array([i, i+1, i+2, i+2, i+1, i+3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
