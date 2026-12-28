# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/plane_preview.gd"
## Vistas da abertura produzida pelo impacto com a asa esquerda.

const Samples := preload("res://bench/samples.gd")
const VIEWS := {
	"top": [Vector3(-.33,1.24,.61),Vector3.ZERO,40.],
	"bottom": [Vector3(.48,-1.14,.65),Vector3.ZERO,41.],
	"small": [Vector3(-.163,.59,.274),Vector3.ZERO,40.],
	"straight": [Vector3(0.,1.46,.014),Vector3.ZERO,35.],
	"inner": [Vector3(.038,.31,.119),Vector3(-.012,-.006,-.152),63.],
	"edge": [Vector3(-.76,.45,.48),Vector3.ZERO,39.],
	"outside": [Vector3(-3.29,2.093,-2.99),Vector3(2.22,-.31,.23),33.],
	"seat": [Vector3.ZERO,Vector3.ZERO,Trainer.FOV],
	"inboard": [Vector3(-.26,1.05,.56),Vector3.ZERO,41.],
	"outboard": [Vector3(.35,.98,-.66),Vector3.ZERO,42.],
	"early": [Vector3(-.33,1.24,.61),Vector3.ZERO,40.],
	"flex": [Vector3(-.65,1.24,.68),Vector3.ZERO,40.],
	"free": [Vector3(-.65,1.24,.68),Vector3.ZERO,40.],
}
var _default := Flight.METEOR_CENTER
var failures := 0


func _place(label: String) -> void:
	var view: Array = VIEWS[label]
	var hit := _default
	if label == "inboard":
		hit += Flight.METEOR_TOLERANCE * Vector3(1.,0.,-1.)
	elif label == "outboard":
		hit += Flight.METEOR_TOLERANCE * Vector3(-1.,0.,1.)
	plane.reset()
	f.reset(Vector3.UP*128.,88.)
	plane.global_transform = Transform3D(f.basis,f.position)
	f.meteor_hit(hit,Vector3(0.,-90.,45.),5.,.0702)
	if label == "small":
		f.perforation.w = .10
	f.time_s += .012 if label == "early" else .62
	if label in ["flex","free"]:
		f.flex.wing_l = PackedVector4Array([Vector4.ZERO,Vector4(0,.02,.02,.03),
			Vector4(.06,.24,.09,.063),Vector4(.15,.68,.16,.104),Vector4(.24,1.14,.25,.19)])
	if label == "free":
		f.strike(&"wing_l",plane.global_transform*Vector3(-1.23,.786,.22),1.,&"tree")
		for i in 42:
			Flight.Fragment.advance(f.fragments.wing_l,1./120.,self)
	var cockpit := label=="seat"
	plane.sync(f,1./60.,cockpit)
	sun.rotation_degrees = Vector3(-54.,-50.,0.)
	camera.fov = view[2]
	var center := hit + Flight.Structure.offset(f.flex.wing_l,hit)
	var world: Vector3 = plane.parts.wing_l.global_transform * (center-plane.rest.wing_l.origin)
	if cockpit:
		camera.global_transform = plane.global_transform * plane.eye()
		camera.look_at(world)
	else:
		camera.global_position = world + view[0]
		camera.look_at(world + view[1])
	print(label," ",f.perforation)


func _counts() -> Vector3i:
	return Vector3i(int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)),
			int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)),
			int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)))


func _profile() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var portal := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(portal,true)
	plane.reset()
	f.reset(Vector3.UP*128.,88.)
	plane.global_transform = Transform3D(f.basis,f.position)
	camera.global_position = plane.position + Vector3(-7.41,3.,-2.88)
	camera.look_at(plane.position + Vector3(-1.9,.61,.34))
	camera.fov = 33.
	plane.sync(f,0.,false)
	for i in 45:
		await process_frame
	var counts := _counts()
	var intact := Flight.new(self)
	intact.reset(Vector3.UP*128.,88.)
	f.meteor_hit(_default,Vector3(0.,-90.,45.),5.,.0702)
	var start := Time.get_ticks_usec()
	plane.sync(f,0.,false)
	var cost := Time.get_ticks_usec()-start
	var spike := Samples.new()
	var last := start
	for i in 36:
		f.time_s = i/75.
		plane.sync(f,0.,false)
		await process_frame
		var now := Time.get_ticks_usec()
		spike.sample_viewport(portal,(now-last)*.001,f.time_s)
		last = now
	print("Primeiro impacto %d µs | compilações draw/surface/especialização %s | quadro máx %.3f ms" %
			[cost,_counts()-counts,Samples.stats(spike.frames).max])
	var phases := [Samples.new(),Samples.new()]
	for k in [0,1,1,0]:
		var state := f if k else intact
		state.time_s = .75
		plane.reset()
		plane.sync(state,0.,false)
		for i in 8:
			await process_frame
		last = Time.get_ticks_usec()
		for i in 72:
			plane.sync(state,0.,false)
			await process_frame
			var now := Time.get_ticks_usec()
			phases[k].sample_viewport(portal,(now-last)*.001,i/60.)
			last = now
	for k in 2:
		var m: Samples = phases[k]
		print("Furo=%d | %s | %d quadros | CPU %.3f / %.3f GPU %.3f / %.3f ms | %.0f chamadas %.0f primitivas" %
				[k,root.size,m.frames.size(),Samples.stats(m.cpu).get("p50",-1.),
				Samples.stats(m.cpu).get("p95",-1.),Samples.stats(m.gpu).get("p50",-1.),
				Samples.stats(m.gpu).get("p95",-1.),Samples.stats(m.calls).p50,Samples.stats(m.primitives).p50])


func _probe_screen() -> void:
	# Máscara de fundo para medir diretamente a passagem pela malha ativa.
	# As duas vistas ortográficas devem medir a mesma passagem livre.
	plane.reset()
	f.reset(Vector3.UP*128.,88.)
	plane.global_transform = Transform3D(f.basis,f.position)
	var backdrop := Environment.new()
	backdrop.background_mode = Environment.BG_COLOR
	backdrop.background_color = Color.GREEN
	backdrop.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	backdrop.ambient_light_color = Color.WHITE
	backdrop.ambient_light_energy = .7
	camera.environment = backdrop
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.cull_mask = 1 << 7
	plane.parts.wing_l.set_layer_mask_value(8,true)
	var worst := 0.
	var count := 0
	var flexed := {}
	for axis in [Vector3.ZERO, Vector3(1.,0.,1.),Vector3(1.,0.,-1.),
			Vector3(-1.,0.,1.),Vector3(-1.,0.,-1.),Vector3.UP,Vector3.DOWN]:
		var bent: bool = axis.y != 0.
		var hit: Vector3 = _default if bent else _default + Flight.METEOR_TOLERANCE*axis
		for radius in [.10,Flight.Perforation.radius_limit(hit)]:
			if bent:
				_place("flex" if axis.y>0. else "free")
			f.perforation = Vector4(hit.x,hit.y,hit.z,radius)
			f.perforation_s = 0.
			f.time_s = 1.
			plane.sync(f,0.,false)
			var pose: Transform3D = plane.parts.wing_l.global_transform
			var point: Vector3 = hit + Flight.Structure.offset(f.flex.wing_l,hit)
			var centre: Vector3 = pose * (point-plane.rest.wing_l.origin)
			var normal := Vector3.UP
			if bent:
				# A direção entre as duas chapas não coincide com a normal
				# ao extradorso depois de cisalhar a asa. Olhar pelo eixo
				# material do rasgo e comparar antes e depois de soltar.
				var top := hit + Vector3.UP*.075
				var bottom := hit - Vector3.UP*.075
				normal = (top + Flight.Structure.offset(f.flex.wing_l,top) -
						bottom - Flight.Structure.offset(f.flex.wing_l,bottom)).normalized()
			for side: float in [1.,-1.]:
				camera.size = radius*3.
				camera.global_position = centre + pose.basis * normal * side * 1.2
				camera.look_at(centre,-pose.basis.z)
				for i in 4:
					await RenderingServer.frame_post_draw
				var frame := root.get_texture().get_image()
				var half := Vector2i(frame.get_size()/2)
				var step := maxi(1,frame.get_height()/256)
				var limit := roundi(frame.get_height()*.422)
				var pixels := 0
				var sum := Vector2.ZERO
				for y in range(-limit,limit,step):
					for x in range(-limit,limit,step):
						var color := frame.get_pixel(half.x+x,half.y+y)
						if color.g > .78 and color.r < .16 and color.b < .16:
							pixels += 1
							sum += Vector2(x,y)
				var metres := camera.size/frame.get_height()
				var center_error := sum.length()*metres/maxi(pixels,1)
				var diameter := sqrt(pixels/PI)*metres*step*2.
				var delta := absf(diameter/(radius*2.) - 1.)
				if not bent:
					worst = maxf(worst,delta)
				count += 1
				print("Sonda %s face %d | alvo %.1f mm passagem %.1f mm centro %.1f mm" %
						[axis,side,radius*2000.,diameter*1000.,center_error*1000.])
				var key := Vector2(radius,side)
				if not bent and (delta > .03 or center_error > radius*.025):
					failures += 1
				elif axis.y > 0.:
					flexed[key] = diameter
					if delta > .085:
						failures += 1
				elif axis.y < 0. and absf(diameter-flexed[key]) > .001:
					failures += 1
	print("Sondas de área %d | diferença máxima em repouso %.2f%% | erros %d" % [count,worst*100.,failures])
	plane.parts.wing_l.set_layer_mask_value(8,false)
	camera.cull_mask = 1
	camera.environment = null
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args or DisplayServer.get_name() == "headless":
		quit(2)
		return
	await _setup()
	if "--perf" in args:
		await _profile()
	if "--probe" in args:
		await _probe_screen()
	for label in VIEWS:
		if args.size()>1 and label not in args:
			continue
		_place(label)
		for i in 6:
			await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path(OUTPUT.path_join("hole_"+label+".png"))
		if root.get_texture().get_image().save_png(path) != OK:
			quit(1)
			return
	quit(1 if failures else 0)
