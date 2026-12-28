# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Iluminação e atmosfera. O relógio da região é somente leitura.
const Region = preload("res://world/region.gd")
const Warmup = preload("res://world/weather_warmup.gd")
enum SkyMode { DAY, SUNSET, MIST, STORM, MOON, MOON_STORM }
const MOON_AZIMUTH := 340.
const MOON_ELEVATION := 8.2
const MOON_STORM_ENERGY := .106
const PANORAMAS := [
	preload("res://art/sky/kloofendal_48d_partly_cloudy_puresky.hdr"),
	preload("res://art/sky/qwantani_sunset_puresky.hdr"),
	preload("res://art/sky/kloppenheim_06_puresky.hdr"),
	preload("res://art/sky/kloofendal_overcast_puresky.hdr"),
]

var profile := -1
var _region: Region
var _environment: Environment
var _sun: DirectionalLight3D
var _sky: ShaderMaterial
var _air := MeshInstance3D.new()
var _material := ShaderMaterial.new()
var _light_pulse := 0.


func prepare(region: Region, env: Environment, sun: DirectionalLight3D, sky: ShaderMaterial) -> void:
	_region = region
	_environment = env
	_sun = sun
	_sky = sky
	if DisplayServer.get_name() != "headless":
		_prepare_air()
	add_child(_air)
	_air.visible = false
	if _air.mesh: Warmup.once(_air, _material)


func _prepare_air() -> void:
	# Um único volume pequeno e repetível, criado antes da decolagem.
	var field := FastNoiseLite.new()
	field.seed = 3465
	field.frequency = .061
	field.fractal_octaves = 5
	field.fractal_gain = .57
	var side := 64
	var volume := ImageTexture3D.new()
	var slices := field.get_seamless_image_3d(side, side, side, false, .16)
	var error := volume.create(slices[0].get_format(), side, side, side, false, slices)
	assert(error == OK)
	_material.shader = preload("res://world/weather_air.gdshader")
	_material.set_shader_parameter(&"density_field", volume)
	_sky.set_shader_parameter(&"night_field", volume)
	_material.render_priority = -96
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.material = _material
	_air.mesh = quad
	_air.custom_aabb = AABB(Vector3.ONE * -20., Vector3.ONE * 40.)
	_air.ignore_occlusion_culling = true
	_air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_air.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func select(mode: int, daylight: int) -> void:
	var moonlit := daylight == 3
	var target: int
	if moonlit:
		target = SkyMode.MOON_STORM if mode == 2 else SkyMode.MOON
	else:
		target = SkyMode.STORM if mode == 2 else clampi(daylight, 0, 2)
	if profile == target: return
	profile = target
	_sky.set_shader_parameter(&"panorama", null if moonlit else PANORAMAS[profile])
	_sky.set_shader_parameter(&"moonlit", moonlit)
	_sky.set_shader_parameter(&"overcast", profile == SkyMode.MOON_STORM)
	_environment.sky_rotation = Vector3.ZERO
	_environment.fog_height = 50.
	_environment.fog_height_density = .00049
	_environment.fog_sky_affect = .08
	_environment.fog_sun_scatter = .12
	_environment.adjustment_saturation = 1.01
	_environment.adjustment_contrast = 1.085
	_sun.light_angular_distance = .55
	_light_pulse = 0.
	match profile:
		SkyMode.DAY:
			_environment.sky_rotation = Vector3(0., deg_to_rad(8), 0.)
			_tone(1.42, .31, Vector3.ONE, 1.)
			_sun.rotation_degrees = Vector3(-47.9, 42.2, 0)
			_sun.light_color = Color("ffe5c7")
			_sun.light_energy = 1.5
			_fog(Color("b8cfe0"), .000074, .60)
		SkyMode.SUNSET:
			_tone(.55, .48, Vector3(1.23, .88, .78), 1.1, .235)
			_low_sun(Vector2(216., 6.02), Vector2(331., 10.), Color("ffb265"), 2.12)
			_fog(Color("ddada0"), .000095, .50)
			_environment.fog_height_density = .0015
			_environment.fog_sun_scatter = .24
		SkyMode.MIST:
			_tone(.76, .48, Vector3(.94, 1.02, 1.1), 1.03, .60)
			_low_sun(Vector2(220.3, 4.61), Vector2(35., 12.), Color("ffd3a1"), 1.15)
			_fog(Color("c9d6df"), .000108, .65)
			_environment.fog_sun_scatter = .21
			_environment.adjustment_saturation = .95
		SkyMode.STORM:
			_tone(.37, .78, Vector3(.81, .94, 1.1), 1.7)
			_low_sun(Vector2(209.5, 23.), Vector2(43., 23.), Color("c7ddff"), .37)
			_fog(Color("8599ac"), .000285, .55)
			_environment.adjustment_saturation = .88
			_environment.adjustment_contrast = 1.05
			_environment.fog_sun_scatter = .025
		SkyMode.MOON, SkyMode.MOON_STORM:
			_moonlight(mode == 2)
	_air.visible = mode == 2 or profile == SkyMode.MIST
	if _air.visible:
		_material.set_shader_parameter(&"storm", mode == 2)
		_material.set_shader_parameter(&"moonlit", moonlit)
		_material.set_shader_parameter(&"to_sun", _sun.basis.z)


func _moonlight(overcast: bool) -> void:
	_tone(1., 1.18 if overcast else 1., Vector3.ONE, 1.)
	_sun.rotation_degrees = Vector3(-MOON_ELEVATION, 180. - MOON_AZIMUTH, 0.)
	_sun.light_color = Color("abc9f8")
	_sun.light_energy = MOON_STORM_ENERGY if overcast else .345
	_sky.set_shader_parameter(&"moon_direction", _sun.basis.z)
	_fog(Color("6487b4"), .00034 if overcast else .000096, .13 if overcast else .166)
	_environment.fog_height = 122.
	_environment.fog_height_density = .00084
	_environment.fog_sky_affect = .025
	_environment.fog_sun_scatter = .012
	_environment.adjustment_contrast = .985
	_environment.adjustment_saturation = .83


func _tone(background: float, ambient: float, tint: Vector3, contrast: float, exposure := 1.) -> void:
	_environment.background_energy_multiplier = background
	_environment.ambient_light_energy = ambient
	_sky.set_shader_parameter(&"align_sun", Vector2.ZERO)
	_sky.set_shader_parameter(&"horizon", 0.)
	_sky.set_shader_parameter(&"sky_tint", tint)
	_sky.set_shader_parameter(&"contrast", contrast)
	_sky.set_shader_parameter(&"exposure", exposure)


func _fog(tint: Color, density: float, energy: float) -> void:
	_environment.fog_light_color = tint
	_environment.fog_density = density
	_environment.fog_light_energy = energy


func _low_sun(source_deg: Vector2, target_deg: Vector2, tint: Color, energy: float) -> void:
	# As coordenadas da textura crescem para leste e para baixo.
	var correction := (source_deg - target_deg) / Vector2(360., -180.)
	_sky.set_shader_parameter(&"align_sun", correction)
	_sky.set_shader_parameter(&"horizon", 1. - source_deg.y / target_deg.y)
	_sun.rotation_degrees = Vector3(-target_deg.y, 180. - target_deg.x, 0.)
	_sun.light_color = tint
	_sun.light_energy = energy


static func pulse(t: float) -> float:
	var phase := fposmod(t, 47.)
	var d := minf(absf(phase - 8.1), minf(absf(phase - 27.8), absf(phase - 39.4)))
	return 1. - smoothstep(.01, .24, d)


func sync(eye: Vector3, quality: int) -> void:
	if not _air.visible: return
	_air.position = eye
	var t := _region.clock
	_material.set_shader_parameter(&"clock", t)
	_material.set_shader_parameter(&"quality", quality)
	var flash := pulse(t) if profile != SkyMode.MIST else 0.
	_material.set_shader_parameter(&"flash", flash)
	if flash != _light_pulse:
		_light_pulse = flash
		if profile == SkyMode.MOON_STORM:
			_sun.light_energy = MOON_STORM_ENERGY + .10 * flash
		else:
			_sun.light_energy = .37 + .21 * flash
