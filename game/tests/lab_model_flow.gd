# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Compara os segmentos do campo com a malha visual original, antes de
## qualquer agrupamento de painéis. O oráculo recebe sua própria geometria.
const Flow := preload("res://sim/flow_field.gd")
const Bench := preload("res://sim/tunnel.gd")
const Model := preload("res://aircraft/lab_model.gd")
const Guide := preload("res://sim/lab_model_surface.gd")
const Aero := preload("res://sim/mesh_aero.gd")
const ANGLES := [Vector2.ZERO,Vector2(90,0),Vector2(0,90),Vector2(0,-90),Vector2(-37,25)]
var lines := 0
var crossings := 0
var segments := 0
var _check: Callable


func _init(check: Callable) -> void:
	_check = check


func solids() -> void:
	var plate := PackedVector3Array([Vector3(-1,-1,0),Vector3(1,-1,0),Vector3(1,1,0),
		Vector3(-1,-1,0),Vector3(1,1,0),Vector3(-1,1,0)])
	_guides(plate)
	for depth in [0.,.02,2.]:
		var faces := plate
		if depth>0.:
			var box := BoxMesh.new()
			box.size = Vector3(2.,2.,depth)
			faces = box.get_faces()
		var solver := Aero.new()
		_check.call(solver.configure(faces),"placa de teste")
		_measure("Placa %.2f m" % depth,solver,faces,false)


func _guides(plate: PackedVector3Array) -> void:
	var fixed := Guide.new()
	var panel := Guide.new()
	var lower := Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3.DOWN*.1)
	var upper := Transform3D(lower.basis,Vector3.UP*.1)
	var skins: PackedVector3Array = lower*plate
	skins.append_array(upper*plate)
	_check.call(fixed.configure(skins) and panel.configure(plate),"preparo das peles fixa e móvel")
	var p := Vector3.DOWN*.3
	var q := Vector3.UP*.3
	var hole := Vector4(0,0,0,.15)
	_check.call(fixed.advance(p,q,Vector3.UP).y<-.1,"primeira chapa fechada")
	_check.call(fixed.advance(p,q,Vector3.UP,hole)==q,"passagem pela abertura nas duas chapas")
	var edge := Vector3.RIGHT*.16
	_check.call(fixed.advance(p+edge,q+edge,Vector3.UP,hole).y<-.1,"borda da primeira chapa")
	_check.call(fixed.advance(p,q+Vector3.RIGHT*.26,Vector3.UP,hole).y<.1,"borda da segunda chapa")
	var moved := fixed.snapshot()
	var pose := Transform3D(Basis(Vector3.UP,.7).scaled(Vector3(1.3,.8,.7)),Vector3(3.,1.,2.))
	_check.call(moved.attach(panel,pose),"painel articulado")
	p = pose * (Vector3.FORWARD*.4)
	q = pose * (Vector3.BACK*.4)
	var axis := p.direction_to(q)
	var result: Vector3 = moved.advance(p,q,axis)
	_check.call(fixed.advance(p,q,axis)==q and result!=q,"poses isoladas por tarefa")
	var tri := TriangleMesh.new()
	_check.call(tri.create_from_faces(pose*plate) and not tri.intersect_segment(p,q).is_empty(),"trajeto inicial obstruído")
	_check.call(result!=p and tri.intersect_segment(p,result).is_empty(),"desvio na peça inclinada")
	_check.call(not moved.attach(panel,pose.scaled(Vector3.ZERO)),"transformação singular")


func model(item: Model, canopy := false) -> void:
	var faces := PackedVector3Array()
	_collect(item,Transform3D.IDENTITY,faces)
	_measure(item.title,item.solver.probe_copy(),faces,canopy)


static func _collect(node: Node3D, pose: Transform3D, faces: PackedVector3Array) -> void:
	pose *= node.transform
	if node is MeshInstance3D: faces.append_array(pose*node.mesh.get_faces())
	for child in node.get_children(): _collect(child,pose,faces)


func _measure(label: String, solver: Aero, faces: PackedVector3Array, canopy: bool) -> void:
	var geometry := TriangleMesh.new()
	_check.call(geometry.create_from_faces(faces),"malha de referência · "+label)
	var b := Bench.new()
	b.mount(solver,90.,Vector3.ZERO,solver.bounds.size[solver.bounds.size.max_axis_index()])
	b.altitude = 0.
	b.speed = 7.
	var angles := ANGLES.duplicate()
	if canopy and "--flow-sweep" in OS.get_cmdline_user_args():
		for az in [0.,22.5,45.]:
			for el in range(-90,91,10): angles.append(Vector2(az,el))
	for j in angles.size():
		var a: Vector2 = angles[j]
		b.azimuth = deg_to_rad(a.x)
		b.incidence = deg_to_rad(a.y)
		b.evaluate()
		var f := Flow.new()
		for dense in [false,true]:
			f.rebuild(b,dense)
			_check.call(f.paths.size()==(85 if dense else 33),"quantidade de linhas · "+label)
			_inspect(f,geometry,label,a)
		if canopy and j<2:
			# As origens normais em vento horizontal ficam entre as cordas.
			# Apontar uma segunda série diretamente para o tecido.
			f = Flow.new()
			f.configure(b)
			for i in range(-7,8):
				for y in [2.0,2.6,3.2,3.8]:
					f._trace(b.side_dir*.48*i+Vector3.UP*y-b.wind_dir*5.8,65,.20,Flow.FREE)
			_check.call(f.paths.size()==60,"traços direcionados ao tecido")
			_inspect(f,geometry,label,a)


func _inspect(field: Flow, mesh: TriangleMesh, label: String, angles: Vector2) -> void:
	var before := crossings
	for line in field.paths:
		lines += 1
		var a := Vector3(line[0].x,line[0].y,line[0].z)
		for i in range(1,line.size()):
			var b := Vector3(line[i].x,line[i].y,line[i].z)
			segments += 1
			if not mesh.intersect_segment(a,b).is_empty(): crossings += 1
			a = b
	_check.call(crossings==before,"linha atravessa o modelo · %s %s" % [label,angles])


## O ensaio completo usa o treinador importado. Capturar a pele íntegra
## antes de abrir o vão, pois a malha rasgada recebe a pose final no shader.
func aircraft(root: Window) -> void:
	var plane: Node3D = load("res://aircraft/trainer.gd").new()
	var skin: RefCounted = load("res://aircraft/lab_skin.gd").new()
	var b := Bench.new()
	root.add_child(plane)
	plane.sync(b.f,1./120.,false)
	skin.extract(plane)
	var fixed := PackedVector3Array()
	var inverse := plane.global_transform.affine_inverse()
	for key in skin.SHELL:
		var part: MeshInstance3D = plane.parts[key]
		fixed.append_array((inverse*part.global_transform)*part.mesh.get_faces())
	# Cada linha extra usa origem horizontal, fluxo vertical e diâmetro.
	var extra := [Vector3(0,0,0),Vector3(10,15,0),Vector3(90,-10,.03),Vector3(0,90,.50),
		Vector3(45,45,.10),Vector3(10,-75,.04),Vector3(-5,2,.25)]
	var count := 0
	var total := 0
	var leaks := 0
	var through := 0
	var blocked := 0
	for index in 6+extra.size():
		b.preset(mini(index,5))
		if index>=6:
			var settings: Vector3 = extra[index-6]
			b.aileron = 1. if index%2==0 else -1.
			b.elevator = -b.aileron
			b.rudder = b.aileron
			b.flap_angle = deg_to_rad(30.)
			b.azimuth = deg_to_rad(settings.x)
			b.incidence = deg_to_rad(settings.y)
			# O diâmetro mínimo é 0,03 m. A conversão de um Vector3 para
			# escala dupla pode deixá-lo logo abaixo desse limite.
			b.set_hole(snappedf(settings.z,.001))
			_check.call(absf(b.bore_diameter-settings.z)<1.e-6,"diâmetro solicitado · caso %d" % index)
		plane.sync(b.f,1./120.,false)
		var guide: Guide = skin.assemble(skin.poses(plane))
		var geometry := TriangleMesh.new()
		var faces := fixed.duplicate()
		for key in skin.MOVABLE:
			var part: MeshInstance3D = plane.parts[key]
			faces.append_array((inverse*part.global_transform)*part.mesh.get_faces())
		_check.call(geometry.create_from_faces(faces),"pele de referência do treinador")
		var starts := blocked
		for dense in [false,true]:
			var field := Flow.new()
			field.configure(b)
			field.guide = guide
			field.generate(dense)
			var hole: Vector4 = b.f.perforation
			for j in field.paths.size():
				var path := field.paths[j]
				var low := INF
				var high := -INF
				count += 1
				for k in range(1,path.size()):
					var p := Vector3(path[k-1].x,path[k-1].y,path[k-1].z)
					var q := Vector3(path[k].x,path[k].y,path[k].z)
					total += 1
					var hit := geometry.intersect_segment(p,q)
					for layer in 8:
						if hit.is_empty(): break
						var at: Vector3 = hit.position
						var radius := Vector2(at.x-hole.x,at.z-hole.z).length()
						if radius>=hole.w or absf(at.y-hole.y)>.24:
							blocked += 1
							break
						low = minf(low,at.y)
						high = maxf(high,at.y)
						if at.distance_squared_to(q)<1.e-8: break
						hit = geometry.intersect_segment(at+at.direction_to(q)*.0001,q)
						if layer==7 and not hit.is_empty(): blocked += 1
				if field.kinds[j]==Flow.LEAK:
					leaks += 1
					if high-low>.05: through += 1
		_check.call(blocked==starts,"contato fora da abertura do PT-SDV · caso %d" % index)
	_check.call(leaks>0 and leaks==through,"o jato atravessa as duas chapas")
	print("PT_SKIN lines=%d segments=%d crossings=%d through=%d/%d" % [count,total,blocked,through,leaks])
	plane.free()


func report() -> void:
	print("MODEL_FLOW lines=%d segments=%d crossings=%d" % [lines,segments,crossings])
