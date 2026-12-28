# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Render com iluminação do jogo, em pista plana de teste. Argumentos após -- filtram vistas.

const Trainer := preload("res://aircraft/trainer.gd")
const Flight := preload("res://sim/flight.gd")
const OUTPUT := "res://../tools/aircraft/preview/"
var plane := Trainer.new()
var camera := Camera3D.new()
var floor_node := MeshInstance3D.new()
var sun := DirectionalLight3D.new()
var f: Flight


func ground(_x: float, _z: float) -> float:
	return 0.0


func wind(_p: Vector3) -> Vector3:
	return Vector3.ZERO


func surface(_x: float, _z: float) -> StringName:
	return &"paved"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(dir)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	world.environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var s := ShaderMaterial.new()
	s.shader = preload("res://world/sky.gdshader")
	s.set_shader_parameter("panorama", preload("res://art/sky/kloofendal_48d_partly_cloudy_puresky.hdr"))
	env.sky.sky_material = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.1
	env.tonemap_exposure = 1.11
	env.background_energy_multiplier = 1.42
	env.ambient_light_energy = 0.31
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.045
	env.adjustment_saturation = 1.12
	env.ssao_enabled = true
	env.ssao_radius = .6
	env.ssao_intensity = 1.
	root.add_child(world)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 430.0
	sun.directional_shadow_split_1 = 0.044
	sun.directional_shadow_split_2 = 0.17
	sun.directional_shadow_split_3 = 0.43
	sun.shadow_bias = .035
	sun.shadow_normal_bias = .7
	sun.rotation_degrees = Vector3(-47.9, 42.2, 0)
	sun.light_color = Color("ffe5c7")
	sun.light_energy = 1.5
	sun.light_angular_distance = .55
	root.add_child(sun)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * 8000.
	floor_node.mesh = flat
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color("737775")
	tarmac.roughness = .88
	floor_node.material_override = tarmac
	root.add_child(floor_node)
	camera.near = .035
	camera.far = 9000.
	root.add_child(camera)
	camera.current = true
	root.add_child(plane)
	plane.environment = self
	f = Flight.new(self)
	plane.position = f.position
	for i in 8:
		await RenderingServer.frame_post_draw
	var views := {
		"fore": [Vector3(-7,3.3,-10),Vector3(0,.1,.6),31.],
		"profile": [Vector3(-13,.95,1.3),Vector3(0,0,1.68),24.],
		"aft": [Vector3(6,3.8,11),Vector3(0,.1,2.22),31.],
		"chase": [Vector3(0,2.5,10),Vector3(0,0,0),44.],
		"nose": [Vector3(3.,.54,-5.4),Vector3(0.,-.23,-1.27),32.],
		"top": [Vector3(-2.2,11.,3.7),Vector3(0,.05,1.75),42.],
		"seat": [Vector3.ZERO,Vector3.ZERO,Trainer.FOV],
		"panel": [Vector3(-.04,.248,.085),Vector3(0.,.026,-.70),46.],
		"lower": [Vector3(-.146,.418,.04),Vector3(-.032,-.061,-.598),61.],
		"bank": [Vector3.ZERO,Vector3.ZERO,Trainer.FOV],
		"doors": [Vector3(-2.53,.132,-1.24),Vector3(0.,.07,.019),32.],
		"dent": [Vector3(-6.,3.7,-6.9),Vector3(-1.66,.07,.0),34.],
		"break": [Vector3(-8.,5.1,-10.3),Vector3(0.,.0,.5),39.],
		"debris": [Vector3(-10.,8.,-11.),Vector3(0.,0.,1.),46.],
		"flex": [Vector3(-3.21,1.1,-10.2),Vector3(0,.0,.55),38.],
	}
	var args := OS.get_cmdline_user_args()
	for label in views:
		if not args.is_empty() and label not in args:
			continue
		var v: Array = views[label]
		var pilot: bool = label in ["seat","panel","lower","bank"]
		sun.rotation_degrees.y = 42.2 if v[0].x>=0 else -42.2
		sun.rotation_degrees.y += 90. if v[0].z<0 else 0.
		camera.fov = v[2]
		if pilot:
			f.reset(Vector3(0,260,0),91.,23.)
			if label == "bank":
				f.reset(Vector3(431,378,1560),79.,347.,674.,20)
				f.bank_deg = 32.
				f.pitch_deg = -7.
				f.elevator = .37
				f.aileron = -.48
				f.rudder = .21
				f.engine_running = false
				f.rpm = 694.
			plane.position = f.position
		elif label == "chase":
			f.reset(Vector3(0,260,0),76.,0.,700.,20)
			plane.position = f.position
		else:
			f.reset(Vector3.ZERO)
			f.rpm = 0.
			plane.position = f.position
		if label in ["dent","break","debris"]:
			var level := .84 if label == "dent" else 1.
			for strike in [[&"wing_l", Vector3(-3.26,.86,-.411)],
					[&"tail", Vector3(-.66,.23,4.876)],
					[&"engine", Vector3(-.401,-.02,-1.916)],
					[&"gear_l", Vector3(-1.26,-1.131,.48)],
					[&"prop", Vector3(0.,-.914,-2.3)]]:
				f.strike(strike[0], f.position + strike[1], level, &"dirt")
			f.strike(&"fuselage", f.position + Vector3(-.47,-.14,.084), .65, &"dirt")
		if label == "flex":
			# Magnified displacements for inspecting the geometry of the joints.
			f.flex.wing_l = PackedVector4Array([Vector4.ZERO,Vector4(0,.02,.02,.03),
				Vector4(.06,.24,.09,.063),Vector4(.15,.68,.16,.104),Vector4(.24,1.14,.25,.19)])
			f.flex.wing_r = PackedVector4Array([Vector4.ZERO,Vector4(0,-.02,.02,-.03),
				Vector4(-.06,-.15,.09,-.063),Vector4(-.15,-.48,.16,-.104),Vector4(-.24,-.80,.25,-.19)])
			f.flex.gear_l[0] = Vector4(-.25,.22,.31,0.)
			f.flaps = 23.
			f.aileron = .7
		plane.reset()
		plane.sync(f,1./60.,pilot)
		if label in ["break","debris"]:
			for i in (27 if label == "break" else 300):
				plane.sync(f,1./60.,pilot)
		if label in ["seat", "bank"]:
			camera.global_transform = plane.global_transform * plane.eye()
		else:
			camera.global_position = plane.position + v[0]
			camera.look_at(plane.position + v[1])
		for i in 4:
			await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if pilot:
			var lcd := plane._instruments.get_viewport().get_texture().get_image()
			lcd.save_png(dir.path_join("lcd.png"))
		assert(frame.save_png(dir.path_join(label+".png")) == OK)
		print(label," ",frame.get_size())
	quit()
