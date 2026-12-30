# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Apresentação do PT-SDV. A transformação do CG pertence à simulação.

const Flight := preload("res://sim/flight.gd")
const MODEL := preload("res://art/plane/pt_sdv.glb")
const Avionics := preload("res://aircraft/avionics.gd")
const Damage := preload("res://aircraft/damage.gd")
const Finish := preload("res://aircraft/finish.gd")
const FOV := 61.5
const EYE := Vector3(-0.254, 0.572, -0.122)

var environment
var parts := {}
var rest := {}
var _wheel_speed := Vector3.ZERO
var _horizon := ShaderMaterial.new()
var _screen := StandardMaterial3D.new()
var _night := preload("res://aircraft/night.gd").new()
var _finish := Finish.new()
var _prop_disc := MeshInstance3D.new()
var _prop_shader := ShaderMaterial.new()
var _instruments: Avionics
var _damage := Damage.new()
var _lamps := {}
var _headlight := SpotLight3D.new()
var _crew := preload("res://aircraft/crew.gd").new()


func _ready() -> void:
	var model := MODEL.instantiate()
	add_child(model)
	for node in model.find_children("*", "Node3D", true, false):
		parts[node.name] = node
		rest[node.name] = node.transform
	_damage.install(parts,rest)
	_finish.apply(parts)
	_install_displays()
	_install_prop_disc()
	_install_lights()
	add_child(_crew)
	_crew.install(parts)
	_night.install(self, parts, _crew, _screen, _horizon, _prop_shader)
	reset()


func _install_lights() -> void:
	for id in [&"wing_l", &"wing_r", &"tail"]:
		var node: MeshInstance3D = parts[id]
		_lamps[id] = {}
		for i in node.mesh.get_surface_count():
			var original: StandardMaterial3D = node.mesh.surface_get_material(i)
			if not original.emission_enabled:
				continue
			var lamp := _finish.lamp(original)
			node.set_surface_override_material(i, lamp)
			_lamps[id][original.resource_name] = lamp
	parts.wing_l.add_child(_headlight)
	_headlight.position = Vector3(-3.61,.87,-.596) - rest.wing_l.origin
	_headlight.rotation.x = deg_to_rad(-7.5)
	_headlight.light_color = Color("ffefd2")
	_headlight.light_energy = 36.
	_headlight.spot_range = 46.
	_headlight.spot_angle = 12.
	_headlight.spot_attenuation = .83
	_headlight.visible = false


func _lights(f: Flight) -> void:
	var on: bool = f.volts > 0.
	var tick := fposmod(f.time_s, 1.19)
	var burst := tick < .05 or (tick > .15 and tick < .195)
	var strobe := 5.5 if burst else 0.
	var beacon := 5. * pow(maxf(0., cos(f.time_s * 5.21)), 11.)
	var night: bool = environment != null and "daylight" in environment and environment.daylight == 3
	_night.sync(f,night,strobe,beacon)
	for id in _lamps:
		var powered: bool = on and not f.detached[id]
		for lamp_name in _lamps[id]:
			var energy := 1.35
			match lamp_name:
				"Strobe":
					energy = strobe
				"Beacon":
					energy = beacon
				"Taxi":
					energy = 2.5 if id == &"wing_l" else .54
			if night:
				energy *= _night.power * (2.6 if lamp_name == "Taxi" else 1.7)
			_lamps[id][lamp_name].set_shader_parameter(&"glow", energy if powered else 0.)
	_headlight.visible = not night and on and not f.detached.wing_l and f.agl_m < 46.


func _install_displays() -> void:
	_horizon.shader = preload("res://aircraft/horizon.gdshader")
	_horizon.set_shader_parameter("card", preload("res://art/plane/attitude.png"))
	if DisplayServer.get_name() != "headless":
		var viewport := SubViewport.new()
		viewport.size = Avionics.SIZE
		viewport.disable_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(viewport)
		_instruments = Avionics.new()
		viewport.add_child(_instruments)
		_screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_screen.albedo_texture = viewport.get_texture()
		_screen.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var panel: MeshInstance3D = parts.panel
	for i in panel.mesh.get_surface_count():
		var original: Material = panel.mesh.surface_get_material(i)
		match original.resource_name:
			"Horizon":
				panel.set_surface_override_material(i, _horizon)
			"Avionics":
				if _instruments:
					panel.set_surface_override_material(i, _screen)


func _install_prop_disc() -> void:
	_prop_shader.shader = preload("res://aircraft/propeller.gdshader")
	var shape := QuadMesh.new()
	shape.size = Vector2.ONE * 1.93
	_prop_disc.mesh = shape
	_prop_disc.material_override = _prop_shader
	_prop_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.prop.add_child(_prop_disc)
	_prop_disc.visible = false


func eye() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-19.5)), EYE)


func reset() -> void:
	_damage.reset(parts)
	_wheel_speed = Vector3.ZERO
	if _instruments:
		_instruments.reset()
	_prop_disc.visible = false
	_headlight.visible = false
	_night.reset()
	if not parts.is_empty():
		parts.blades.visible = true
		parts.blades.transparency = 0.
		parts.Windows.visible = true
	for id in parts:
		parts[id].transform = rest[id]
		if String(id).begins_with("break_"):
			parts[id].visible = false
	if not parts.is_empty():
		_damage.bind(parts,rest)
	_crew.reset()


func _panel(f: Flight, dt: float, cockpit: bool) -> void:
	if _instruments:
		_instruments.sync(f, dt, cockpit)
	_horizon.set_shader_parameter("bank", deg_to_rad(f.bank_deg))
	_horizon.set_shader_parameter("pitch", f.pitch_deg)
	parts.bank_index.rotation.z = deg_to_rad(f.bank_deg)
	parts.indicated.rotation.z = deg_to_rad(24. - 1.78 * clampf(f.ias_kt, 0., 180.))
	parts.altitude.rotation.z = -TAU * fposmod(f.alt_ft / 1000., 1.)
	parts.thousands.rotation.z = -TAU * fposmod(f.alt_ft / 10000., 1.)
	parts.vertical.rotation.z = deg_to_rad(90. - .08 * clampf(f.vsi_fpm, -2000., 2000.))
	parts.compass.rotation.z = deg_to_rad(f.heading_deg)
	var rate: float = -rad_to_deg((f.basis * f.omega).y)
	parts.turn.rotation.z = deg_to_rad(clampf(-rate * 7.0, -38., 38.))
	var slip := clampf(f.slip_deg / 12., -1., 1.)
	parts.slip.position = rest.slip.origin + Vector3(.019 * slip, .002 * slip * slip, 0.)
	parts.tach.rotation.z = deg_to_rad(133. - .09 * clampf(f.rpm, 0., 3000.))
	var powered: bool = f.volts > 0.
	parts.fuel_quantity.rotation.z = deg_to_rad(126. - 252. * clampf(f.fuel_l / 200., 0., 1.) * float(powered))
	parts.bus.rotation.z = deg_to_rad(126. - 252. * clampf(f.volts / 32., 0., 1.))
	parts.flow.rotation.z = deg_to_rad(126. - 252. * clampf(f.fuel_flow_lph / 60., 0., 1.) * float(powered))
	parts.throttle.position.z = rest.throttle.origin.z + .073 * (1. - f.throttle)
	parts.mixture.position.z = rest.mixture.origin.z + .061 * (1. - f.mixture)
	parts.flaps.position.y = rest.flaps.origin.y - .00231 * f.flaps
	parts.ignition.rotation.z = -1.12 if f.ignition else 1.45
	parts.fuel_selector.rotation.y = 0. if f.fuel else PI * .5
	for station in ["l","r"]:
		var yoke: Node3D = parts["yoke_" + station]
		yoke.rotation.z = deg_to_rad(-73. * f.aileron)
		yoke.position.z = rest[yoke.name].origin.z + f.elevator * .055
		for side in ["l","r"]:
			var pedal: Node3D = parts["pedal_" + station + "_" + side]
			var brake: float = f.brake_l if side == "l" else f.brake_r
			pedal.position.z = rest[pedal.name].origin.z + (.044 if side == "l" else -.044) * f.rudder
			pedal.rotation.x = -.26 * brake
	parts.switch_pump.rotation.x = -.38 if f.pump else .38
	parts.switch_heat.rotation.x = -.38 if f.pitot_heat else .38
	for id in [&"switch_bat", &"switch_alt", &"switch_avionics", &"switch_nav", &"switch_taxi"]:
		parts[id].rotation.x = -.38


func sync(f: Flight, dt: float, cockpit: bool, lag := 0., tempo := 1., crossing = null) -> void:
	_finish.sync(f,cockpit)
	_panel(f, dt, cockpit)
	_lights(f)
	var axes := Vector4(f.flaps,f.aileron,f.elevator,f.rudder)
	var tail: Vector4 = f.fragments.tail.controls if f.fragments.has(&"tail") else axes
	parts.elevator.rotation.x = deg_to_rad(-23.0 * tail.z)
	parts.rudder.basis = Basis(Vector3(0, 1, .132).normalized(), deg_to_rad(22.0 * tail.w))
	for s in [-1, 1]:
		var side := "l" if s < 0 else "r"
		var id := "wing_" + side
		var controls: Vector4 = f.fragments[id].controls if f.fragments.has(id) else axes
		var flap: Node3D = parts["flap_" + side]
		flap.basis = Basis(Vector3(1, s*.029, -s*.016).normalized(), deg_to_rad(controls.x))
		flap.position = rest[flap.name].origin + Vector3(0, -.026, .08) * (controls.x/30.)
		var aileron: Node3D = parts["aileron_" + side]
		aileron.basis = Basis(Vector3(1, s*.029, -s*.042).normalized(),
			deg_to_rad(-s * controls.y * (20. if s*controls.y > 0. else 15.)))
	for i in 3:
		var side: String = ["l","r","n"][i]
		var bogie: Node3D = parts["bogie_" + side]
		var spring: Node3D = parts["spring_" + side]
		var wheel: Node3D = parts["wheel_" + side]
		var axle: Vector4 = f.flex["gear_" + side][0]
		var travel := Vector3(axle.x, axle.y, axle.z)
		bogie.position = rest[bogie.name].origin + travel
		# The fixed end stays on its original socket. The other end follows
		# the axle in all three directions, including lateral collapse.
		spring.basis = Basis(Vector3.RIGHT, Vector3.UP + travel / rest[bogie.name].origin.y, Vector3.BACK)
		if i == 2:
			var rudder: float = f.fragments.gear_n.controls.w if f.fragments.has(&"gear_n") else f.rudder
			bogie.rotation.y = deg_to_rad(-10. * rudder)
		if f.detached["gear_" + side]:
			continue
		if f.on_ground and travel.y > -.025:
			_wheel_speed[i] = f.velocity.dot(-f.basis.z) / (.165 if i == 2 else .203)
		else:
			_wheel_speed[i] = move_toward(_wheel_speed[i], 0., dt * 13.)
		wheel.rotate_x(_wheel_speed[i] * dt)
	if f.detached.prop:
		_prop_disc.visible = false
		parts.blades.visible = true
		parts.blades.transparency = 0.
	else:
		_spin(f, cockpit, lag, tempo)
	_damage.sync(f, parts, rest, crossing)
	_crew.sync(f, dt, cockpit, parts.panel.transform)


func _spin(f: Flight, cockpit: bool, lag: float, tempo: float) -> void:
	# The exposure also slows down when the camera follows the impact.
	parts.prop.rotation.z = f.prop_angle + lag*TAU*f.rpm/60.
	var exposed := tempo*f.rpm
	var blur := smoothstep(220., 550., exposed)
	parts.blades.visible = blur < 1.
	parts.blades.transparency = blur
	_prop_disc.visible = blur > 0.
	_prop_shader.set_shader_parameter("opacity", blur * (.36 if cockpit else 1.))
	_prop_shader.set_shader_parameter("speed", smoothstep(400., 1650., exposed))
