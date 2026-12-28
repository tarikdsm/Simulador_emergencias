# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Sem vídeo confere circuitos e estados. Com GPU mede também a cor na tela
## dos mesmos pontos, dos dois sentidos e de perto e de longe.

const Scenery := preload("res://world/scenery.gd")
const Region := preload("res://world/region.gd")
const Lights := preload("res://world/night_lights.gd")
var checks := 0
var failures := 0
var env := Region.new()
var cam := Camera3D.new()


func _init() -> void:
	_run.call_deferred()


func check(ok: bool,why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",why)


func _run() -> void:
	var scenery := Scenery.new()
	root.add_child(scenery)
	root.add_child(cam)
	cam.far = 10000.
	cam.fov = 52.
	scenery.build(env)
	var lamps := scenery.lights
	var counts := [48,18,33,42,4,2]
	for kind in counts.size():
		check(lamps.kinds.count(kind)==counts[kind],"circuit %d, count %d"%[kind,lamps.kinds.count(kind)])
	check(lamps.kinds.count(Lights.HOME)>90,"farm glints")
	check(lamps.batch.multimesh.instance_count==lamps.points.size(),"one batch for all points")
	var apron := Vector3(106.,3.,144.)
	for sky in [0,3,4,5,3,5,0]:
		env.select_sky(sky)
		scenery.update_view(apron,1)
		var night: bool = sky == 5
		check(lamps.night==night and lamps.batch.is_visible_in_tree()==night,"on after sunset")
		for light in lamps.floods:
			check(light.is_visible_in_tree()==night and not light.shadow_enabled,"apron")
		for window in lamps.glass:
			check((window.emission_energy_multiplier>0.)==night,"terminal")
		if not night: continue
		env.clock = .72
		env.weather = 2
		scenery.update_view(Vector3(1.,150.,2170.),1)
		check(lamps._rain and not lamps._beacon,"storm and mast phase")
		check(not lamps.floods.any(func(p): return p.visible),"apron lights beyond range")
		env.weather = 0
		env.clock = 1.82
		scenery.update_view(apron,0)
		check(not lamps._rain and lamps._beacon,"clear and flashing")
	if DisplayServer.get_name()!="headless":
		env.select_sky(5)
		scenery.update_view(Vector3(0,75,1300),1)
		# Só o circuito é desenhado contra fundo preto. A cena completa
		# com relevo e cabine é revisada nas capturas de screens.gd.
		for child in scenery.get_children():
			if child!=lamps and child is Node3D: child.hide()
		root.world_3d.environment = Environment.new()
		root.world_3d.environment.background_mode = Environment.BG_COLOR
		root.world_3d.environment.background_color = Color.BLACK
		for sign_z in [1.,-1.]:
			var start := Vector3(0,.245,sign_z*604.)
			var row := Vector3(16.45,.38,sign_z*350.)
			var taxi := Vector3(50.65,.26,sign_z*375.)
			await _sample(start,Vector3(0.,32.,sign_z*831.),1)
			await _sample(start,Vector3(0.,32.,sign_z*337.),0)
			await _sample(taxi,Vector3(50.,32.,sign_z*712.),2)
			await _sample(row,Vector3(0.,110.,sign_z*1590.),3)
			await _sample(row,Vector3(0.,220.,sign_z*4400.),3)
	print("LIGHTS checks=",checks," failures=",failures," points=",lamps.points.size())
	quit(1 if failures else 0)


func _sample(p: Vector3,eye: Vector3,colour: int) -> void:
	cam.look_at_from_position(eye,p)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var fraction := cam.unproject_position(p)/root.get_visible_rect().size
	var screen := Vector2i(fraction*Vector2(frame.get_size()))
	var best := Vector3.ZERO
	for y in range(screen.y-2,screen.y+3):
		for x in range(screen.x-2,screen.x+3):
			var c := frame.get_pixel(x,y)
			best = best.max(Vector3(c.r,c.g,c.b))
	print("Lamp ",colour," at ",roundi(eye.distance_to(p))," m   ",best)
	if colour == 3:
		check(best[best.min_axis_index()]>.31,"long edge visible")
	else:
		check(best.max_axis_index()==colour and best[colour]>.48,"directional colour")
