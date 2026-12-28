# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/plane_preview.gd"
## Medição no próprio driver e registros da deformação. Rode em janela com
## -- --test [--perf] [--probe] [nome_de_vista ...] após importar o projeto.

const Fixture := preload("res://tests/plane_frame.gd")
const Frame := preload("res://aircraft/frame.gd")
const Samples := preload("res://bench/samples.gd")
const STEPS := 72
const VIEWS := {
	"body": [Vector3(-10.,.87,1.30),Vector3(0.,.12,1.49),30.],
	"front": [Vector3(-6.,2.6,-7.35),Vector3(0.,.02,.74),32.],
	"engine": [Vector3(-3.28,.54,-4.25),Vector3(.01,-.09,-1.59),27.],
	"windows": [Vector3(-3.86,.13,.52),Vector3(.01,.12,.41),31.],
	"tail": [Vector3(-3.18,2.37,8.14),Vector3(.28,.27,4.9),33.],
	"joint": [Vector3(-2.08,.48,3.73),Vector3(.15,.00,3.),22.],
	"cockpit": [Vector3.ZERO,Vector3.ZERO,Trainer.FOV],
	"air": [Vector3(-6.,2.65,9.23),Vector3(0.,.29,2.84),34.],
	"away": [Vector3(-11.,4.,4.),Vector3(.01,.12,1.76),29.],
	"tree": [Vector3(-6.,2.9,-5.),Vector3(0.,0.,-.6),33.],
}
const PROBES := {
	&"engine": [Vector3(-.337,-.18,-1.867),Vector3(.23,.19,-1.328),Vector3(0.,.0,-2.285)],
	&"fuselage": [Vector3(-.498,.21,-.98),Vector3(.502,-.29,.68),Vector3(-.316,.18,2.421)],
	&"Windows": [Vector3(-.501,.36,-.52),Vector3(.513,.52,.41),Vector3(.461,.343,1.63)],
	&"tail": [Vector3(-1.646,.21,4.86),Vector3(1.523,.23,4.995),Vector3(.027,1.12,4.89),
			Vector3(-.168,.28,3.27),Vector3(.01,1.46,5.332),Vector3(.012,.223,5.996)],
	&"rudder": [Vector3(.021,1.21,5.631),Vector3(-.02,.48,5.792)],
	&"elevator": [Vector3(-1.581,.235,5.49),Vector3(1.34,.208,5.672)],
}
# Verde se o programa de vértices concordar com o ponto da simulação.
# Vermelho indica erro de posição. Azul indica erro nas normais. O teste
# roda no driver ativo, sem reimplementar flex_frame em GDScript.
const DIAGNOSTIC := """
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://aircraft/structure.gdshaderinc"
#include "res://aircraft/frame.gdshaderinc"
#include "res://aircraft/impact.gdshaderinc"
uniform vec3 point;
uniform vec3 normal_in;
uniform vec3 expected;
uniform vec3 expected_n;
uniform bool seam;
varying vec3 diagnostic;
void vertex() {
	vec3 p = point;
	vec3 n = normal_in;
	local = p - strike.xyz;
	flex_frame(p, n);
	if (seam) {
		crumple(p, n);
	}
	diagnostic = vec3(float(distance(p,expected) > .00005), 1.,
			float(!seam && distance(n,expected_n) > .003));
	POSITION = vec4(VERTEX.xy, .5, 1.);
}
void fragment() {
	ALBEDO = diagnostic;
}
"""

var failures := PackedStringArray()
var samples := 0
var _view: SubViewport
var _target: MeshInstance3D
var _material := ShaderMaterial.new()


func _local_offset(id: StringName, t: Transform3D, p: Vector3) -> Vector3:
	return t.basis.transposed() * f.frame_offset(id,t*p)


func _slope(id: StringName, t: Transform3D, p: Vector3, axis: Vector3) -> Vector3:
	var d := axis * .0005
	return axis + (_local_offset(id,t,p+d) - _local_offset(id,t,p-d)) * 1000.


func _probe(key: StringName, cg: Vector3, rim := false) -> void:
	var id := key
	if key == &"Windows":
		id = &"fuselage"
	elif key in [&"rudder",&"elevator"]:
		id = &"tail"
	var node: MeshInstance3D = plane.parts[key]
	var t: Transform3D = plane.rest[id]
	var p := cg - t.origin
	if id != key:
		t = t * node.transform
		p = cg - t.origin
	var normal := Vector3(.36,.81,-.47).normalized()
	var jacobian := Basis(_slope(id,t,p,Vector3.RIGHT), _slope(id,t,p,Vector3.UP),
			_slope(id,t,p,Vector3.BACK))
	var expected_n := (jacobian.inverse().transposed() * normal).normalized()
	_material.set_shader_parameter(&"point",p)
	_material.set_shader_parameter(&"normal_in",normal)
	_material.set_shader_parameter(&"expected",p + _local_offset(id,t,p))
	_material.set_shader_parameter(&"expected_n",expected_n)
	_material.set_shader_parameter(&"seam",rim)
	for param in [&"mount",&"hinge",&"strike",&"dent",&"seams"] + Frame.SAMPLES:
		var value: Variant = node.get_instance_shader_parameter(param)
		if value == null:
			value = Vector4.ZERO
			if param == &"hinge":
				value = Vector3.ZERO
			elif param == &"seams":
				value = Vector2.ZERO
		_target.set_instance_shader_parameter(param,value)
	await RenderingServer.frame_post_draw
	var color := _view.get_texture().get_image().get_pixel(3,3)
	if color.g < .68 or color.r > .15 or color.b > .15:
		failures.append("%s em %s falhou na GPU, RGB %s" % [key,cg,color])
	samples += 1


func _probe_gpu() -> void:
	_view = SubViewport.new()
	_target = MeshInstance3D.new()
	_view.own_world_3d = true
	_view.size = Vector2i(8,8)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var observer := Camera3D.new()
	observer.position = Vector3.BACK
	_view.add_child(observer)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.
	_target.mesh = quad
	_material.shader = Shader.new()
	_material.shader.code = DIAGNOSTIC
	_target.material_override = _material
	_view.add_child(_target)
	for i in 6:
		await RenderingServer.frame_post_draw
	for key in PROBES:
		for point in PROBES[key]:
			await _probe(key,point)
	for direction in [-1.,1.]:
		f.rudder = direction
		f.elevator = direction
		plane.sync(f,0.,false)
		for key in [&"rudder",&"elevator"]:
			for point in PROBES[key]:
				await _probe(key,point)
	# Forçar um choque na própria emenda. A deformação local de chapa deve
	# desaparecer ali, deixando apenas a parcela comum da seção estrutural.
	for p in [Vector3(-.47,.193,-1.112),Vector3(-.285,.174,2.94)]:
		for key in [&"fuselage", &"engine" if p.z < 0. else &"tail"]:
			f.strike(key,plane.global_transform*p,.38,&"tree")
			plane.sync(f,0.,false)
			await _probe(key,p,true)
	_view.queue_free()
	print("Sondas GPU | %d amostras | %d divergências" % [samples,failures.size()])


func _impact() -> void:
	# Tronco de referência com o mesmo diâmetro e altura do colisor.
	var marker := MeshInstance3D.new()
	var stem := CylinderMesh.new()
	stem.height = 16.
	stem.top_radius = .14
	stem.bottom_radius = .14
	marker.mesh = stem
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("725e47")
	marker.material_override = bark
	marker.position = Fixture.TREE + Vector3.UP * 8.
	root.add_child(marker)
	f = Fixture.collide()
	for i in 18:
		f.step(Fixture.DT,{})
		plane.global_transform = Transform3D(f.basis,f.position)
		plane.sync(f,Fixture.DT,false)
	print("Impacto a t=%.3fs | CG=%s | motor=%s | hélice=%s" %
			[f.time_s,f.position,plane.parts.engine.global_position,plane.parts.prop.global_position])


func _place(label: String) -> void:
	var v: Array = VIEWS[label]
	var cabin := label == "cockpit"
	plane.reset()
	if label in ["air","cockpit"]:
		f.reset(Vector3.UP * 85.,78.)
	else:
		f.reset(Vector3.ZERO)
	f.rpm = 0.
	f.time_s = 1.12
	plane.global_transform = Transform3D(f.basis,f.position)
	Fixture.deform(f)
	for id in Fixture.MARKS:
		Fixture.dent(f,id,.78 if id == &"engine" else .62)
	if label == "away":
		for id in [&"tail",&"engine"]:
			Fixture.dent(f,id,.47)
		for i in 134:
			for id in f.fragments:
				Flight.Fragment.advance(f.fragments[id],1./120.,self)
	plane.sync(f,1./60.,cabin)
	if label == "tree":
		plane.reset()
		_impact()
	sun.rotation_degrees = Vector3(-47.9, 147.8 if v[0].z < 0. else -42.2, 0.)
	camera.fov = v[2]
	if cabin:
		camera.global_transform = plane.global_transform * plane.eye()
	else:
		camera.global_position = plane.position + v[0]
		camera.look_at(plane.position + v[1])


func _measure() -> void:
	# Mesmo avião, material, expectativa de sincronização e avaria local.
	# ABBA altera apenas a curva alimentada pela estrutura no shader.
	_place("front")
	var loaded := f.frame_flex
	var clean := loaded.duplicate(true)
	for row in clean.values():
		row.fill(Vector4.ZERO)
	var entries := [clean,loaded]
	var phases := [Samples.new(), Samples.new()]
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport,true)
	for k in 2:
		f.frame_flex = entries[k]
		plane.sync(f,0.,false)
		for i in 24:
			await process_frame
	for k in [0,1,1,0]:
		f.frame_flex = entries[k]
		plane.sync(f,0.,false)
		for i in 8:
			await process_frame
		var last := Time.get_ticks_usec()
		for i in STEPS:
			plane.sync(f,0.,false)
			await process_frame
			var now := Time.get_ticks_usec()
			phases[k].sample_viewport(viewport,(now-last)*.001,i/60.)
			last = now
	for k in 2:
		var m: Samples = phases[k]
		print("Curva=%d | %s | %d quadros | CPU %.3f / %.3f GPU %.3f / %.3f ms | %.0f chamadas %.0f primitivas" %
				[k,root.size,m.frames.size(),Samples.stats(m.cpu).get("p50",-1.),
				Samples.stats(m.cpu).get("p95",-1.),Samples.stats(m.gpu).get("p50",-1.),
				Samples.stats(m.gpu).get("p95",-1.),Samples.stats(m.calls).p50,Samples.stats(m.primitives).p50])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args or DisplayServer.get_name() == "headless":
		printerr("Use -- --test em uma janela com renderização.")
		quit(2)
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _setup()
	if "--probe" in args:
		Fixture.deform(f)
		plane.sync(f,0.,false)
		await _probe_gpu()
	if "--perf" in args:
		await _measure()
	for label in VIEWS:
		if args.size()>1 and label not in args:
			continue
		_place(label)
		for i in 5:
			await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path(OUTPUT.path_join("frame_"+label+".png"))
		if root.get_texture().get_image().save_png(path) != OK:
			failures.append("Não pôde salvar "+path)
		print("Vista ",label)
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)
