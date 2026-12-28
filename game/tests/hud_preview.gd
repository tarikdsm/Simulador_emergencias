# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Capturas em .cache/hud. Não grava as preferências do jogador.

const Region = preload("res://world/region.gd")
const Landscape = preload("res://world/landscape.gd")
const Scenery = preload("res://world/scenery.gd")
const Trainer = preload("res://aircraft/trainer.gd")
const View = preload("res://play/view.gd")
const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Settings = preload("res://play/settings.gd")
const Hud = preload("res://ui/hud.gd")
var region := Region.new()
var sortie := Sortie.new(region)
var pilot := Pilot.new()
var prefs := Settings.new()
var terrain := Landscape.new()
var scenery := Scenery.new()
var plane := Trainer.new()
var camera := View.new()
var hud := Hud.new()
var output := ProjectSettings.globalize_path("res://../.cache/hud")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	root.add_child(terrain)
	terrain.build(region)
	root.add_child(scenery)
	scenery.build(region)
	root.add_child(plane)
	plane.environment = region
	root.add_child(camera)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.set_elevation(terrain.terrain_material.get_shader_parameter("elevation"))
	_set_flight(1)
	await _shot("solo")
	await _shot("mapa_solo", &"map")
	await _shot("ajuda", &"help")
	_set_flight(4)
	await _shot("ar")
	pilot.prefer_pad = true
	await _shot("mapa_ar", &"map")
	await _shot("ajuda_pad", &"help")
	pilot.system_index = 2
	await _shot("sistemas", &"systems")
	_set_flight(0)
	await _shot("panes", &"faults")
	sortie.f.reset(Vector3(0, 3250, 0), 188.)
	sortie.f.throttle = 1.
	sortie.f.power = 1.
	await _shot("digitos")
	_set_flight(5)
	await _shot("chuva")
	await _shot("mapa_chuva", &"map")
	_set_flight(3)
	await _shot("cabine", &"", true)
	await _shot("sistemas_cabine", &"systems", true)
	_set_flight(3)
	sortie.trigger(&"engine")
	pilot.command.throttle = 1.
	for i in 180:
		sortie.step(1. / 120., pilot.command)
	await _shot("motor_parado")
	_set_flight(0)
	sortie.f.reset(Vector3(16000, 2100, 16000), 98., 318.)
	await _shot("mapa_borda", &"map")
	quit()


func _set_flight(id: int) -> void:
	sortie.begin(id)
	pilot.reset(sortie.f)
	terrain.set_weather(region.weather)
	plane.reset()


func _shot(label: String, overlay := &"", cockpit := false) -> void:
	var f := sortie.f
	plane.global_transform = Transform3D(f.basis, f.position)
	plane.sync(f, 1. / 60., cockpit)
	camera.reset(cockpit)
	camera.follow(f, plane, region, 0.)
	terrain.update_view(camera.position, 1)
	scenery.update_view(camera.position, 1)
	hud.refresh(sortie, pilot, prefs, cockpit, overlay, 3, "")
	for frame in 4:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(output.path_join(label + ".png"))
	assert(err == OK)
	print(label, " ", image.get_size())
