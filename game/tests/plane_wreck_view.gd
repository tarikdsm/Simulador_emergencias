# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/plane_preview.gd"
## Inspeção em luz solar das duas metades de cada junção e medição do
## custo. A montagem de prova afasta as metades sem girar seus pivôs.

const Samples := preload("res://bench/samples.gd")
const Fixture := preload("res://tests/plane_wreck.gd")
const STEPS := 64
const ROLL := {"contact":22, "roll":67, "rest":330, "rest_back":330}
const HITS := {
	&"fuselage": Vector3(-.53,-.066,.16),
	&"wing_l": Vector3(-2.99,.805,-.58),
	&"engine": Vector3(-.423,-.052,-1.88),
	&"tail": Vector3(-1.33,.23,4.94),
	&"gear_l": Vector3(-1.26,-1.131,.48),
	&"gear_n": Vector3(.04,-1.123,-1.27),
	&"prop": Vector3(0.,-.914,-2.30),
}
const SOIL := {
	&"fuselage": Vector4(-.446,-.385,.12,.95),
	&"wing_l": Vector4(-3.365,.812,-.386,-.86),
	&"engine": Vector4(-.298,-.301,-1.72,.86),
	&"tail": Vector4(-1.343,.22,5.14,-.87),
	&"gear_l": Vector4(-1.274,-1.22,.38,.89),
	&"gear_n": Vector4(-.015,-1.23,-1.27,.66),
	&"prop": Vector4(0.,-.897,-2.3,-.81),
}
const OFFSETS := {
	&"wing_l": Vector3(-3.,-.038,0.),
	&"engine": Vector3(.12,-.38,-3.30),
	&"tail": Vector3(-.4,-.41,2.5),
	&"gear_l": Vector3(-1.68,0.,2.15),
	&"gear_n": Vector3(3.2,0.,-3.2),
	&"prop": Vector3(-1.31,.12,-4.62),
}
const VIEWS := {
	"whole": [Vector3(-6.3,3.68,-8.9),Vector3(-1.08,.04,.1),32.],
	"scar": [Vector3(-6.3,3.68,-8.9),Vector3(-1.08,.04,.1),32.],
	"mud": [Vector3(-6.3,3.68,-8.9),Vector3(-1.08,.04,.1),32.],
	"loose": [Vector3(-8.6,6.23,-13.43),Vector3(-1.48,-.19,-.22),42.],
	"side": [Vector3(-4.42,.43,-.56),Vector3(-.2,-.155,-.035),29.],
	"hood": [Vector3(-2.43,-.11,-3.83),Vector3(.01,-.101,-1.84),26.],
	"edge": [Vector3(-3.75,1.85,-2.83),Vector3(-3.1,.896,-.195),27.],
	"wall": [Vector3(-.77,.29,-3.03),Vector3(0.,-.096,-1.19),31.],
	"motor": [Vector3(.927,-.084,-2.8),Vector3(.12,-.469,-4.48),34.],
	"shaft": [Vector3(.763,-.016,-6.77),Vector3(.119,-.416,-5.51),32.],
	"boom": [Vector3(-.642,.265,4.18),Vector3(.025,.07,2.964),31.],
	"tail": [Vector3(-.96,-.115,4.26),Vector3(-.403,-.334,5.46),31.],
	"rib": [Vector3(-1.67,.963,-.34),Vector3(-3.42,.753,.069),31.],
	"roof": [Vector3(-2.36,1.33,.403),Vector3(-.423,.708,.034),31.],
	"gear": [Vector3(-1.51,-.114,1.556),Vector3(-2.27,-.601,2.394),36.],
	"hub": [Vector3(-1.802,.502,-5.817),Vector3(-1.311,.126,-6.941),28.],
	"contact": [Vector3(-8.,3.14,-9.16),Vector3(-1.,.0,.08),32.],
	"roll": [Vector3(-7.4,4.3,-8.6),Vector3(.0,.0,.25),36.],
	"rest": [Vector3(-6.4,2.35,-5.72),Vector3(.0,.0,.0),34.],
	"rest_back": [Vector3(6.4,2.39,6.4),Vector3(.0,.0,.0),35.],
}
var _dirt := {}


func _sync() -> void:
	plane.sync(f,0.,false)
	# Facilita medir também uma revisão que ainda não tinha histórico de solo.
	if not _dirt.is_empty() and not "soil" in f and plane._damage.has_method("soil"):
		plane._damage.call("soil",_dirt,plane.parts,plane.rest)


func _rollover(label: String) -> void:
	var sortie := Fixture.rollover()
	f = sortie.f
	plane.environment = f.env
	var pilot := Fixture.Pilot.new()
	pilot.reset(f)
	for i in ROLL[label]:
		sortie.step(Fixture.DT,pilot.command)
	plane.global_transform = Transform3D(f.basis,f.position)
	_dirt = {}
	floor_node.position.y = f.env.ground(f.position.x,f.position.z)
	floor_node.material_override.set("albedo_color",Color("636649"))
	print("Capotamento ",label," | t=",f.time_s," | ",f.fragments.keys()," | ",f.get("soil"))


func _stand(label: String) -> void:
	f.reset(Vector3.ZERO)
	f.rpm = 0.
	f.time_s = .543
	plane.global_transform = Transform3D(Basis.IDENTITY,f.position)
	_dirt = {} if label in ["whole","scar"] else SOIL
	var torn := label not in ["whole","scar","mud","side","edge","hood"]
	if label != "whole":
		for id in HITS:
			var level := 1. if torn and id != &"fuselage" else .875
			f.strike(id,f.position + HITS[id],level,&"dirt")
	for id in f.fragments:
		var piece: Dictionary = f.fragments[id]
		piece.basis = Basis.IDENTITY
		piece.position = f.position + plane.rest[id].origin + OFFSETS[id] + piece.offset
	if "soil" in f:
		var state: Dictionary = f.get("soil")
		for id in _dirt:
			state[id] = _dirt[id]


func _place(label: String) -> void:
	plane.reset()
	if label in ROLL:
		_rollover(label)
	else:
		_stand(label)
	_sync()
	var view: Array = VIEWS[label]
	var at: Vector3 = view[1]
	var eye: Vector3 = view[0]
	sun.rotation_degrees = Vector3(-40.,152. if eye.z < at.z else -39.,0.)
	if label in ["roof","rib","side"]:
		sun.rotation_degrees = Vector3(-33.,-83. if eye.x < at.x else 86.,0.)
	camera.fov = view[2]
	camera.global_position = plane.position + eye
	camera.look_at(plane.position + at)


func _measure() -> void:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport,true)
	var phases := {}
	var times := {}
	var order := ["whole","scar","mud","loose"]
	for label in order:
		phases[label] = Samples.new()
		times[label] = PackedFloat64Array()
		_place(label)
		for i in 16:
			await process_frame
	var reverse := order.duplicate()
	reverse.reverse()
	for label in order + reverse:
		_place(label)
		for i in 10:
			await process_frame
		var last := Time.get_ticks_usec()
		for i in STEPS:
			var start := Time.get_ticks_usec()
			_sync()
			times[label].append((Time.get_ticks_usec()-start)*.001)
			await process_frame
			var now := Time.get_ticks_usec()
			phases[label].sample_viewport(viewport,(now-last)*.001,i/60.)
			last = now
	for label in phases:
		var m: Samples = phases[label]
		print("avaria %s %s | %d quadros | sync %.3f/%.3f CPU %.3f/%.3f GPU %.3f/%.3f ms | %.0f chamadas %.0f primitivas" %
				[label,root.size,m.frames.size(),Samples.stats(times[label]).p50,Samples.stats(times[label]).p95,
				Samples.stats(m.cpu).get("p50",-1.),Samples.stats(m.cpu).get("p95",-1.),
				Samples.stats(m.gpu).get("p50",-1.),Samples.stats(m.gpu).get("p95",-1.),
				Samples.stats(m.calls).p50,Samples.stats(m.primitives).p50])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args or DisplayServer.get_name() == "headless":
		printerr("Use -- --test em uma janela com renderização.")
		quit(2)
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _setup()
	if "--perf" in args:
		await _measure()
	for label in VIEWS:
		if args.size()>1 and label not in args:
			continue
		_place(label)
		for i in 6:
			await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path(OUTPUT.path_join("wreck_"+label+".png"))
		if root.get_texture().get_image().save_png(path) != OK:
			push_error("Falha ao salvar " + path)
			quit(1)
			return
		print("Vista ",label)
	quit()
