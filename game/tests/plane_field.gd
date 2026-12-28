# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Capturas da aeronave na pista e em órbita, com a iluminação real da região.

const Region := preload("res://world/region.gd")
const Landscape := preload("res://world/landscape.gd")
const Scenery := preload("res://world/scenery.gd")
const Forest := preload("res://world/forest.gd")
const Flight := preload("res://sim/flight.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const View := preload("res://play/view.gd")
const OUTPUT := "res://../tools/aircraft/preview/"

var env := Region.new()
var terrain := Landscape.new()
var scenery := Scenery.new()
var trees := Forest.new()
var f := Flight.new(env)
var a := Trainer.new()
var camera := View.new()
var dir := ProjectSettings.globalize_path(OUTPUT)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	root.msaa_3d = Viewport.MSAA_2X
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	for n in [terrain, scenery, trees, a, camera]:
		root.add_child(n)
	terrain.build(env)
	scenery.build(env)
	trees.build(env)
	a.environment = env
	for id in ["runway","final","glide","air","showcase","ground","test1","test2","test3"]:
		if not OS.get_cmdline_user_args().is_empty() and not id in OS.get_cmdline_user_args():
			continue
		var cabin: bool = id not in ["air", "showcase", "ground"]
		match id:
			"runway","ground":
				f.reset(Vector3(0.,0.,515.))
			"glide":
				f.reset(Vector3(0.,110.,1850.),67.,0.,595.,10)
			"air","showcase":
				f.reset(Vector3(-910.,410.,-2220.),94.,129.)
				f.basis *= Basis(Vector3.BACK,.192)
			_:
				f.reset(Vector3(0.,env.ground(0.,4400.)+400.,4400.),70.)
		a.global_transform = Transform3D(f.basis,f.position)
		a.reset()
		a.sync(f,1./60.,cabin)
		camera.reset(cabin)
		camera.follow(f,a,env,0.)
		if id == "showcase":
			camera.showcase(a,0.,false)
		elif id == "ground":
			camera.position = f.position + Vector3(-8.,2.2,10.)
			camera.look_at(f.position + Vector3(0.,.03,1.5))
			camera.fov = 34.
		if id.begins_with("test"):
			var options := {
				"test1":[.547,-.018,-15.],
				"test2":[.566,-.097,-20.],
				"test3":[.574,-.16,-23.]
			}
			var o: Array = options[id]
			camera.global_transform = a.global_transform * Transform3D(Basis(Vector3.RIGHT,deg_to_rad(o[2])),Vector3(-.228,o[0],o[1]))
		terrain.update_view(camera.position,1)
		for tick in 12:
			scenery.update_view(camera.position,1)
			trees.update_view(camera.position,1)
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var err := image.save_png(dir.path_join(id+".png"))
		var threshold := camera.unproject_position(Vector3(0.,0.,600.))
		print(id," ",err," pitch ",f.pitch_deg," threshold ",threshold)
	quit()
