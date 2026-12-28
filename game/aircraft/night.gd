# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Iluminação noturna exclusiva do PT-SDV. Não muda o ambiente do mundo.

const Flight := preload("res://sim/flight.gd")
const CABIN := 1 << 16
const CONSOLE := 1 << 17
const TAXI_PITCH := -8.7
const LANDING_PITCH := -4.5
# Position in metres, colour, radius, energy, specular and illuminated layers.
const FIXTURES := [
	[Vector3(-.27,.225,-.422), Color("ff995b"), .72, .115, .072, CABIN],
	[Vector3(.246,.225,-.422), Color("ff995b"), .72, .115, .072, CABIN],
	[Vector3(.008,-.014,-.283), Color("ff7541"), .95, .084, .072, CABIN],
	[Vector3(-.086,-.006,-.410), Color("ffd09c"), .34, .17, .32, CONSOLE],
]
const PRINT := {
	&"InstrumentPrint": Color("ffd59c"),
	&"MagneticCompass": Color("ffba78"),
	&"Pointers": Color("ffebc4"),
	&"Lubber": Color("ffa632"),
	&"Lettering": Color("ffca92"),
}

var enabled := false
var power := 0.
var _horizon: ShaderMaterial
var _propeller: ShaderMaterial
var _screen: StandardMaterial3D
var _cards := {}
var _cabin: Array[OmniLight3D] = []
var _landing: SpotLight3D
var _taxi: SpotLight3D
var _port: SignalLamp
var _starboard: SignalLamp
var _beacon: SignalLamp
var _rear: SignalLamp
var _reflector: SignalLamp


class SignalLamp:
	var node := MeshInstance3D.new()
	var scatter := ShaderMaterial.new()
	var pool: OmniLight3D
	var rest: Vector3
	var _colour := Vector3(-1.,-1.,-1.)

	func _init(plane: Node3D, p: Vector3, diameter: float, radius: float,
			heading := 0., directional := 0.) -> void:
		rest = p
		node.position = p
		node.rotation.y = heading
		node.mesh = QuadMesh.new()
		node.extra_cull_margin = diameter
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		scatter.shader = preload("res://aircraft/corona.gdshader")
		scatter.set_shader_parameter(&"diameter", diameter)
		scatter.set_shader_parameter(&"directionality", directional)
		node.material_override = scatter
		node.visible = false
		plane.add_child(node)
		if radius > 0.:
			pool = OmniLight3D.new()
			pool.omni_range = radius
			pool.omni_attenuation = 1.33
			pool.light_specular = .19
			pool.light_volumetric_fog_energy = 0.
			node.add_child(pool)

	func emit(active: bool, brightness: Vector3, energy: float) -> void:
		node.visible = active
		if not active or brightness == _colour:
			return
		_colour = brightness
		scatter.set_shader_parameter(&"intensity",brightness)
		if pool:
			var tint := brightness / maxf(.00001, brightness[brightness.max_axis_index()])
			pool.light_color = Color(tint.x, tint.y, tint.z).linear_to_srgb()
			pool.light_energy = energy


func install(plane: Node3D, parts: Dictionary, crew: Node3D, screen: StandardMaterial3D,
		horizon: ShaderMaterial, propeller: ShaderMaterial) -> void:
	_horizon = horizon
	_propeller = propeller
	_screen = screen
	for mesh: MeshInstance3D in crew.find_children("*","MeshInstance3D",true,false):
		mesh.layers |= CABIN
	var panel: MeshInstance3D = parts.panel
	for mesh: MeshInstance3D in [panel, parts.upholstery] + panel.find_children("*","MeshInstance3D",true,false):
		mesh.layers |= CABIN
		_bind(mesh)
	parts.fuel_selector.layers |= CABIN
	for id in [&"throttle",&"mixture",&"flaps",&"ignition",&"fuel_selector"]:
		parts[id].layers |= CONSOLE
	for fixture in FIXTURES:
		var light := OmniLight3D.new()
		light.position = fixture[0]
		light.light_color = fixture[1]
		light.omni_range = fixture[2]
		light.light_specular = fixture[4]
		light.light_cull_mask = fixture[5]
		light.omni_attenuation = 1.15
		light.light_volumetric_fog_energy = 0.
		light.visible = false
		plane.add_child(light)
		_cabin.append(light)
	_taxi = _beam(plane, -3.529, 24., 65., TAXI_PITCH, -12., 2.48)
	_landing = _beam(plane, -3.691, 12., 146., LANDING_PITCH, -5.3, 1.86)
	_port = SignalLamp.new(plane, Vector3(-5.526,.935,-.204),.53,2.8)
	_starboard = SignalLamp.new(plane, Vector3(5.526,.935,-.204),.53,2.8)
	_beacon = SignalLamp.new(plane, Vector3(0.,1.464,5.33),.72,2.04)
	_rear = SignalLamp.new(plane, Vector3(0.,.233,5.997),.38,.64,0.,.82)
	_reflector = SignalLamp.new(plane, Vector3(-3.61,.879,-.599),1.32,0.,PI,1.)


func _bind(mesh: MeshInstance3D) -> void:
	# Keep imported materials immutable. The magnetic compass already
	# has a private copy, whose UV offset follows heading each frame.
	for i in mesh.mesh.get_surface_count():
		var original: StandardMaterial3D = mesh.mesh.surface_get_material(i)
		if original.resource_name not in PRINT:
			continue
		var key := StringName(original.resource_name)
		if key not in _cards:
			var local: StandardMaterial3D = mesh.get_surface_override_material(i)
			if not local:
				local = original.duplicate()
			_cards[key] = [local, original]
		mesh.set_surface_override_material(i, _cards[key][0])


func _beam(plane: Node3D, x: float, half_angle: float, reach: float, pitch: float,
		yaw: float, falloff: float) -> SpotLight3D:
	var spot := SpotLight3D.new()
	spot.light_color = Color("fff0d3")
	spot.spot_range = reach
	spot.spot_angle = half_angle
	spot.spot_angle_attenuation = falloff
	spot.spot_attenuation = .92
	spot.light_specular = .15
	spot.position = Vector3(x,.879,-.591)
	spot.rotation_degrees = Vector3(pitch,yaw,0.)
	spot.visible = false
	plane.add_child(spot)
	return spot


func reset() -> void:
	if enabled:
		enabled = false
		_adjust(0.)
		_landing.visible = false
		_taxi.visible = false
		for lamp in [_port,_starboard,_beacon,_rear,_reflector]:
			lamp.node.visible = false


func _adjust(level: float) -> void:
	power = level
	for key in _cards:
		var local: StandardMaterial3D = _cards[key][0]
		var source: StandardMaterial3D = _cards[key][1]
		local.emission = PRINT[key] if enabled else source.emission
		var scale := .63 if key == &"Pointers" else .40
		if key == &"Lettering":
			scale = .20
		local.emission_energy_multiplier = level * scale if enabled else source.emission_energy_multiplier
	var sheet := Vector3(.019,.026,.043) + Vector3(.302,.232,.19) * level
	_horizon.set_shader_parameter(&"illumination", sheet if enabled else Vector3.ONE * .72)
	_propeller.set_shader_parameter(&"ambient", .032 if enabled else 1.)
	var backlight := .46 * level
	_screen.albedo_color = Color(backlight,backlight,backlight).linear_to_srgb() if enabled else Color.WHITE
	for i in _cabin.size():
		_cabin[i].light_energy = level * FIXTURES[i][3]
		_cabin[i].visible = level > 0.
	_landing.light_energy = 198. * level
	_taxi.light_energy = 58. * level


func _shift(p: Vector3, bend: Vector4) -> Vector3:
	# Match the spar and local twist used by structure.gdshaderinc.
	var arm := Vector2(p.y - .778 - .029 * (absf(p.x) - .46), p.z - .08)
	var turn := arm.rotated(bend.w) - arm
	return p + Vector3(bend.x, bend.y + turn.x, bend.z + turn.y)


func sync(f: Flight, night: bool, strobe: float, beacon: float) -> void:
	if not night:
		reset()
		return
	var level := pow(clampf(f.volts / 28.,0.,1.),2.15)
	if not enabled or level != power:
		enabled = true
		_adjust(level)
	var on: bool = level > 0. and not f.detached.wing_l
	_landing.visible = on and f.agl_m < _landing.spot_range
	_taxi.visible = on and f.agl_m < _taxi.spot_range
	if on:
		_port.node.position = _shift(_port.rest, f.flex.wing_l[4])
		var spar: Vector4 = f.flex.wing_l[2].lerp(f.flex.wing_l[3],.488)
		_reflector.node.position = _shift(_reflector.rest,spar)
		_landing.position = _reflector.node.position + Vector3.LEFT * .081
		_taxi.position = _reflector.node.position + Vector3.RIGHT * .081
		_landing.rotation.x = deg_to_rad(LANDING_PITCH) + spar.w
		_taxi.rotation.x = deg_to_rad(TAXI_PITCH) + spar.w
	_starboard.node.position = _shift(_starboard.rest, f.flex.wing_r[4])
	var flash := Vector3(.84,.91,1.) * strobe
	var intensity := (.091 + strobe * .24) * level
	_port.emit(on, (Vector3(1.2,.014,.006) + flash) * level, intensity)
	_starboard.emit(level > 0. and not f.detached.wing_r,
			(Vector3(.006,.84,.233) + flash) * level, intensity)
	_reflector.emit(on, Vector3(2.55,2.19,1.56) * level, 0.)
	var tail: bool = level > 0. and not f.detached.tail
	if tail:
		_beacon.node.position = _beacon.rest + f.frame_offset(&"tail", _beacon.rest)
		_rear.node.position = _rear.rest + f.frame_offset(&"tail", _rear.rest)
	_beacon.emit(tail and beacon > .003, Vector3(.91,.019,.006) * (beacon * level), .115 * beacon * level)
	_rear.emit(tail, Vector3(.73,.69,.56) * level, .048 * level)
