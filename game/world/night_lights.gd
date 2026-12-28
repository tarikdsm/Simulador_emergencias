# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Um único lote para os pontos visíveis a distância. Os quatro refletores
## só iluminam objetos no pátio, onde há superfícies perto das lâmpadas.

const Region := preload("res://world/region.gd")
const Farms := preload("res://world/homesteads.gd")
enum { EDGE, THRESHOLD, TAXI, APPROACH, APRON, BEACON, HOME }

var points := PackedVector3Array()
var kinds := PackedByteArray()
var batch := MultiMeshInstance3D.new()
var lens := ShaderMaterial.new()
var floods: Array[SpotLight3D] = []
var glass: Array[StandardMaterial3D] = []
var houses: ShaderMaterial
var night := false
var _beacon := false
var _rain := false


func point(where: Vector3, kind: int) -> void:
	points.append(where)
	kinds.append(kind)


func build(farms: Farms, terminal: StandardMaterial3D, windows: StandardMaterial3D) -> void:
	visible = false
	houses = farms.kit.material
	glass.assign([terminal,windows])
	for plot in farms.plots:
		if plot.order%7 == 0: continue
		var x := 2.41 if plot.width > 12.2 else plot.width*.295
		for side in [-1.,1.]:
			var facade := Vector3(x*side,1.63,plot.depth*.5+.22)
			var pane := plot.centre+plot.frame*facade
			# Nem todas as lâmpadas acendem. A mesma escolha serve para replays.
			if fposmod(pane.x*.43195+pane.z*.76319,1.) < .5: continue
			point(pane,HOME)
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_custom_data = true
	data.mesh = QuadMesh.new()
	data.instance_count = points.size()
	for i in points.size():
		data.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]))
		data.set_instance_custom_data(i,Color(float(kinds[i]),0.,0.,1.))
		if kinds[i] == APRON: _flood(points[i])
	lens.shader = preload("res://world/night_lights.gdshader")
	batch.material_override = lens
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh = data
	batch.custom_aabb = AABB(Vector3(-16500,-512,-16500),Vector3(33000,4096,33000))
	add_child(batch)
	if DisplayServer.get_name() != "headless":
		# A primeira renderização em voo diurno prepara o material sem clarão.
		visible = true
		batch.visible = false
		preload("res://world/weather_warmup.gd").once(batch,lens)


func _flood(p: Vector3) -> void:
	var light := SpotLight3D.new()
	light.position = p
	light.basis = Basis.looking_at(Vector3(-1.,-.74,0.))
	light.spot_angle = 58.
	light.spot_range = 52.
	light.spot_attenuation = .97
	light.spot_angle_attenuation = 1.8
	light.light_color = Color("ffdfb0")
	light.light_energy = 61.
	light.light_specular = .22
	light.distance_fade_enabled = true
	light.distance_fade_begin = 440.
	light.distance_fade_length = 210.
	light.shadow_enabled = false
	light.visible = false
	add_child(light)
	floods.append(light)


func sync(env: Region, eye: Vector3) -> void:
	if night != (env.daylight == 3):
		night = env.daylight == 3
		visible = night
		batch.visible = night
		if houses: houses.set_shader_parameter(&"night",float(night))
		for panes in glass: panes.emission_energy_multiplier = .39 if night else 0.
	if not night: return
	if _beacon != (fmod(env.clock,1.7)<.52):
		_beacon = not _beacon
		lens.set_shader_parameter(&"flash", float(_beacon))
	if _rain != (env.weather == 2):
		_rain = not _rain
		lens.set_shader_parameter(&"rain", float(_rain))
	var limit := 660.
	for lamp in floods:
		lamp.visible = eye.distance_squared_to(lamp.position) < limit*limit
