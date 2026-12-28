# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Verifica passagem real no recorte nominal, materiais, flexão, animação,
## reinício e retenção da geometria após ruptura e busca na repetição.

const Trainer := preload("res://aircraft/trainer.gd")
const Flight := preload("res://sim/flight.gd")
const Bench := preload("res://tests/sim_env.gd")
const Cut := preload("res://aircraft/wing_cut.gd")
const DT := 1./120.
const CENTRE := Flight.METEOR_CENTER
var plane := Trainer.new()
var f := Flight.new(Bench.new())
var wing: MeshInstance3D
var original: Mesh
var intact_right: Mesh
var finishes: Array[Material] = []
var errors := PackedStringArray()
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors.append(message)


func _init_state() -> void:
	plane.reset()
	f.reset(Vector3.UP*128.,88.)
	plane.global_transform = Transform3D(f.basis,f.position)
	plane.sync(f,DT,false)
	_check(wing.mesh == original, "Asa esquerda íntegra")
	_check(not wing.top_level, "Pivô da asa restaurado")
	_check(plane.parts.wing_r.mesh == intact_right, "Asa direita preservada")
	_check(not plane.parts.break_wing_l.visible, "Raiz coberta")
	for i in finishes.size():
		_check(wing.get_active_material(i) == finishes[i], "Material restaurado %d" % i)


func _hit(p: Vector3) -> void:
	var result := f.meteor_hit(p,Vector3(0.,-90.,45.),5.,.0702)
	_check(not result.is_empty() and result.radius > 0., "Entrada admitida %s" % p)
	var mass := f.mass
	var shape := f.flex.wing_l.duplicate()
	plane.sync(f,DT,false)
	_check(mass == f.mass and shape == f.flex.wing_l, "Renderização sem impulso")
	_check(wing.mesh != original, "Recorte ativo")
	_check(not wing.top_level and not f.detached.wing_l,"A asa continua presa")
	_check(wing.get_instance_shader_parameter(&"strike").w == 0.,"Sem amassado duplicado")
	_check(plane.parts.wing_r.mesh == intact_right, "Asa direita após impacto")
	for i in finishes.size():
		_check(wing.get_active_material(i) == finishes[i], "Material que segue a asa %d" % i)
	var material: ShaderMaterial = wing.get_active_material(finishes.size())
	_check(material.get_shader_parameter(&"hole") == f.perforation, "Centro e raio do simulador")
	_check(is_zero_approx(material.get_shader_parameter(&"age")), "Tempo no choque")


func _ray(faces: PackedVector3Array, axis: Vector3) -> int:
	var count := 0
	var top := axis + Vector3.UP*.245
	var bottom := axis - Vector3.UP*.245
	for i in range(0,faces.size(),3):
		if Geometry3D.segment_intersects_triangle(top,bottom,faces[i],faces[i+1],faces[i+2]) != null:
			count += 1
	return count


func _geometry() -> void:
	var hub: Vector3 = CENTRE-plane.rest.wing_l.origin
	var mesh: Mesh = wing.mesh
	var faces := mesh.get_faces()
	_check(Flight.METEOR_RADIUS == Cut.TEMPLATE.w, "Diâmetro de referência")
	_check(Vector3(Cut.TEMPLATE.x,Cut.TEMPLATE.y,Cut.TEMPLATE.z).is_equal_approx(CENTRE), "Centro de referência")
	_check(mesh.get_surface_count() == original.get_surface_count()+1, "Uma superfície nova")
	_check(_ray(original.get_faces(),hub) >= 2,"Duas chapas antes do choque")
	_check(_ray(faces,hub)==0,"Abertura no centro")
	var old: PackedInt32Array = original.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var new: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	_check((old.size()-new.size()) == 256*3,"Recorte limitado ao vão")
	for i in range(1,original.get_surface_count()):
		var a := original.surface_get_arrays(i)
		var b := mesh.surface_get_arrays(i)
		_check(a[Mesh.ARRAY_VERTEX] == b[Mesh.ARRAY_VERTEX] and a[Mesh.ARRAY_INDEX] == b[Mesh.ARRAY_INDEX],
				"Detalhe original %d" % i)
	var patch := mesh.surface_get_arrays(mesh.get_surface_count()-1)
	var vertices: PackedVector3Array = patch[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = patch[Mesh.ARRAY_NORMAL]
	var units: PackedVector2Array = patch[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = patch[Mesh.ARRAY_INDEX]
	var finite := true
	var fasteners := 0
	var sides := Vector2i.ZERO
	var source: PackedVector3Array = original.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		finite = finite and vertices[i].is_finite() and normals[i].is_normalized()
		if units[i].y == 0. and source.has(vertices[i]):
			fasteners += 1
		if units[i].x == .5:
			if units[i].y == 1.:
				sides.x += 1
			elif units[i].y == -1.:
				sides.y += 1
	_check(finite,"Posições e normais finitas")
	_check(fasteners == 80, "Contorno original nas duas faces (%d pontos)" % fasteners)
	_check(sides.x == Cut.STEPS and sides.y == Cut.STEPS,"Dois bordos independentes")
	for i in 48:
		var angle := TAU*(i+.277)/48.
		var ray := Vector3(cos(angle),0.,sin(angle))
		_check(_ray(faces,hub+ray*.153) == 0,"Passagem interna %d" % i)
		_check(_ray(faces,hub+ray*.317) >= 2,"Revestimento fechado além do rasgo %d" % i)
	print("Recorte nominal | %d vértices | %d triângulos de acabamento" % [vertices.size(),indices.size()/3])


func _motion() -> void:
	var torn := wing.mesh
	var material: ShaderMaterial = wing.get_active_material(finishes.size())
	for age in [.018,.08,2.,.25,.009]:
		f.time_s = f.perforation_s + age
		plane.sync(f,0.,false)
		_check(is_equal_approx(material.get_shader_parameter(&"age"),minf(age,.38)),
				"Relógio da abertura %.3f s" % age)
		_check(wing.mesh == torn,"Reutilização da malha")
	var curve := PackedVector4Array([Vector4.ZERO,Vector4(.0,.014,.0,.03),
			Vector4(.01,.15,.02,.055),Vector4(.033,.43,.067,.085),Vector4(.096,.74,.137,.098)])
	f.flex.wing_l = curve
	plane.sync(f,DT,true)
	for j in 5:
		_check(wing.get_instance_shader_parameter(plane._damage.STATIONS[j]) == curve[j], "Estação %d" % j)
	_check(not plane._crew.visible,"Câmera do piloto preservada")
	f.strike(&"wing_l",plane.global_transform*Vector3(-1.28,.792,.14),1.,&"tree")
	plane.sync(f,DT,false)
	_check(wing.top_level and f.detached.wing_l,"Ruptura por segundo choque")
	_check(wing.get_instance_shader_parameter(&"strike").w > .0,"Segundo dano localizado")
	for i in 28:
		Flight.Fragment.advance(f.fragments.wing_l,DT,f.env)
		plane.sync(f,DT,false)
		_check(wing.mesh == torn and wing.global_transform == Flight.Fragment.pose(f.fragments.wing_l),
				"Abertura presa ao destroço %d" % i)
		_check(wing.get_instance_shader_parameter(&"flex4") == curve[4],"Forma final %d" % i)


func _run() -> void:
	root.add_child(plane)
	wing = plane.parts.wing_l
	original = wing.mesh
	intact_right = plane.parts.wing_r.mesh
	for i in original.get_surface_count():
		finishes.append(wing.get_active_material(i))
	_init_state()
	_hit(CENTRE)
	_geometry()
	_motion()
	var torn := wing.mesh
	for dx: float in [-1.,0.,1.]:
		for dz: float in [-1.,0.,1.]:
			_init_state()
			_hit(CENTRE + Flight.METEOR_TOLERANCE*Vector3(dx,0.,dz))
			_check(wing.mesh == torn, "Uma malha para todos os impactos")
	_init_state()
	f.meteor_hit(CENTRE,Vector3.DOWN*18.,.07,.026)
	plane.sync(f,DT,false)
	_check(wing.mesh == original and f.perforation.w == 0.,"Impacto de baixa energia sem passagem")
	for error in errors:
		push_error(error)
	print("Asa PT-SDV | %d verificações | %d erros" % [checks,errors.size()])
	quit(0 if errors.is_empty() else 1)
