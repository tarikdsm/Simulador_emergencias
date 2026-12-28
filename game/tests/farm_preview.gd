# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Retratos da zona rural. Use --bench para repetir o percurso em 1920 × 1080.

const Region := preload("res://world/region.gd")
const Landscape := preload("res://world/landscape.gd")
const Forest := preload("res://world/forest.gd")
const Scenery := preload("res://world/scenery.gd")
const Meadow := preload("res://world/meadow.gd")
const Farms := preload("res://world/homesteads.gd")
const Plot := preload("res://world/farm_plot.gd")
const Samples := preload("res://bench/samples.gd")
const OUT := "res://../tools/farm/preview/"
const FIELDS := {
	"farm": [Vector3(648,98,960), Vector3(766,12,581)],
	"path": [Vector3(7,46,1320),Vector3(0,4,731)],
	"valley": [Vector3(79,330,2200),Vector3(700,28,610)],
}
var env := Region.new()
var terrain := Landscape.new()
var camera := Camera3D.new()
var forest := Forest.new()
var world := Node3D.new()
var props := Node3D.new()
var grass: Meadow
var args := OS.get_cmdline_user_args()
var output := ProjectSettings.globalize_path(OUT)
var points := FileAccess.get_file_as_bytes("res://art/terrain/farms.bin").to_vector4_array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	root.add_child(world)
	root.msaa_3d = Viewport.MSAA_2X
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	for item in [terrain,props,forest,camera]:
		world.add_child(item)
	camera.far = 23500.
	camera.near = .17
	camera.current = true
	camera.fov = 59.
	terrain.build(env)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var start := Time.get_ticks_usec()
	if "--real" in args:
		var scene := Scenery.new()
		world.add_child(scene)
		scene.build(env,terrain.terrain_material.get_shader_parameter(&"elevation"),forest)
		grass = scene.grass
	else:
		grass = Meadow.new()
		world.add_child(grass)
		var sites := Farms.new()
		var mask := sites.build(props,env,forest)
		grass.build(env,terrain.terrain_material.get_shader_parameter(&"elevation"),mask)
		if mask:
			print(sites.totals, " R8 ",mask.get_size())
	print("SITE build ms ",(Time.get_ticks_usec()-start)*.001," batches ",props.get_child_count())
	forest.build(env)
	var views := FIELDS.duplicate()
	var trunks := Farms.new()._existing_trunks(points)
	for id in [15,20,27,28,29,30,70,74,75,92,93,94,113,136]:
		var data := points[id]
		var p := Vector3(data.x,env.ground(data.x,data.y),data.y)
		views["plot%d" % id] = [p+Vector3(-31.,34.,38.),p+Vector3.UP*1.9]
		views["low%d" % id] = [p+Vector3(-15.,5.,15.),p+Vector3.UP*2.]
		views["high%d" % id] = [p+Vector3(7.,90.,27.),p]
		var plot := Plot.new(env,data,id,trunks.get(id,Vector2.INF))
		var eye := plot.world(15.,22.)
		eye.y = maxf(eye.y+5.8,plot.centre.y+6.5)
		views["door%d" % id]=[eye,plot.centre+Vector3.UP*1.76]
		views["roof%d" % id]=[plot.centre+plot.frame*Vector3(-29.,21.,40.),plot.centre+Vector3.UP*1.21]
	if "--bench" in args:
		await _bench(views)
		quit()
		return
	for id in views:
		if "--all" not in args and id not in args:
			continue
		var v: Array = views[id]
		_look(v[0],v[1])
		for frame in 13:
			await process_frame
		await RenderingServer.frame_post_draw
		var file := output.path_join(String(id)+".png")
		var error := root.get_texture().get_image().save_png(file)
		print("VIEW ", id," ",error," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit()


func _look(eye: Vector3, target: Vector3) -> void:
	camera.look_at_from_position(eye,target)
	terrain.update_view(eye,1)
	forest.update_view(eye,1)
	grass.update_view(eye,1)


func _bench(views: Dictionary) -> void:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp,true)
	var report := {}
	for key in ["farm","path","valley","plot27","low28"]:
		var pair: Array = views[key]
		var sampler := Samples.new()
		_look(pair[0],pair[1])
		for i in 60:
			await process_frame
		var start := Time.get_ticks_usec()
		var prior := start
		for i in 220:
			var sway := sin(TAU * i/220.)
			var camera_position: Vector3 = pair[0] + Vector3.RIGHT * sway * 4.
			_look(camera_position,pair[1])
			await process_frame
			var now := Time.get_ticks_usec()
			sampler.sample_viewport(vp, (now-prior)*.001, (now-start)*.000001)
			prior = now
		var row := sampler.summary(true)
		report[key] = row
		print("BENCH ",key," | CPU %.3f GPU %.3f frame %.3f draws %d tris %d VRAM %.1f" % [
			row.render_cpu_ms.p50, row.render_gpu_ms.p50, row.frame_ms.p50,
			row.draw_calls.p50, row.primitives.p50,row.peak_video_mib])
	var file := FileAccess.open(output.path_join("bench.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
