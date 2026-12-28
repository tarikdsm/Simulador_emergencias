# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Rupturas, marcas locais, lavagem e recuperação das mesmas peças na revisão.

const Flight := preload("res://sim/flight.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const Bench := preload("res://tests/sim_env.gd")
const Sortie := preload("res://play/sortie.gd")
const Recorder := preload("res://play/recorder.gd")
const Pilot := preload("res://play/pilot.gd")
const DT := 1. / 120.
const PIVOTS := Flight.Fragment.PIVOTS
const ORIGINS := {
	&"prop": &"engine", &"gear_n": &"engine",
	&"engine": &"fuselage", &"tail": &"fuselage",
	&"wing_l": &"fuselage", &"wing_r": &"fuselage",
	&"gear_l": &"fuselage", &"gear_r": &"fuselage",
}
var plane := Trainer.new()
var f := Flight.new(Bench.new())
var failures := PackedStringArray()
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures.append(description)


func _present(dt := DT) -> void:
	plane.global_transform = Transform3D(f.basis,f.position)
	plane.sync(f,dt,false)


func _mark_test() -> void:
	plane.reset()
	f.reset(Vector3.UP*8.,84.)
	var marks := {}
	if "soil" in f:
		marks = f.get("soil")
	for id in f.PARTS:
		var p: Vector3 = PIVOTS.get(id,Vector3.ZERO)
		marks[id] = Vector4(p.x+.03,p.y-.21,p.z-.17,-.84 if p.x<0. else .94)
	_present()
	if not "soil" in f:
		plane._damage.soil(marks,plane.parts,plane.rest)
	for id in Trainer.Damage.NODES:
		for key in Trainer.Damage.NODES[id]:
			var mesh: MeshInstance3D = plane.parts[key]
			var mark: Vector4 = mesh.get_instance_shader_parameter(&"soil")
			var local := Vector3(mark.x,mark.y,mark.z)
			var expected: Vector4 = marks[id]
			var point := Vector3(expected.x,expected.y,expected.z)
			var t: Transform3D = plane.rest[key]
			var parent := mesh.get_parent()
			while plane.rest.has(parent.name):
				t = plane.rest[parent.name] * t
				parent = parent.get_parent()
			check((t*local).distance_to(point)<.0001,"Posição da marca em " + key)
			check(mark.w==expected.w,"Material da marca em " + key)
	marks[&"prop"] = Vector4(-.924,.049,-2.387,-1.)
	f.prop_angle = -PI*.5
	if not "soil" in f:
		plane._damage.soil(marks,plane.parts,plane.rest,f.prop_angle)
	_present()
	var blade: Vector4 = plane.parts.blades.get_instance_shader_parameter(&"soil")
	check(blade.x==0. and blade.y<-.924 and blade.y>-.927 and blade.w==-1.,"Capim na pá")
	for id in marks:
		marks[id] = Vector4.ZERO
	if not "soil" in f:
		plane._damage.soil(marks,plane.parts,plane.rest)
	_present()
	for id in Trainer.Damage.NODES:
		for key in Trainer.Damage.NODES[id]:
			var mesh: MeshInstance3D = plane.parts[key]
			check(mesh.get_instance_shader_parameter(&"soil")==Vector4.ZERO,"Lavagem de " + key)


func _visibility() -> void:
	for id in PIVOTS:
		for prefix in ["break_","break_back_"]:
			var mesh: MeshInstance3D = plane.parts[prefix + id]
			check(mesh.visible==f.fragments.has(id),"Visibilidade de " + mesh.name)


func _detach() -> void:
	for id in PIVOTS:
		plane.reset()
		f.reset(Vector3.UP * 21.,76.)
		f.prop_angle = PI * .92
		var impact: Vector3 = PIVOTS[id] + Vector3(.01,-.33,.04)
		f.strike(id,f.position+f.basis*impact,.86,&"tree")
		_present()
		_visibility()
		f.strike(id,f.position+f.basis*impact,.4,&"tree")
		_present()
		_visibility()
		var fixed: MeshInstance3D = plane.parts["break_"+id]
		var torn: MeshInstance3D = plane.parts["break_back_"+id]
		check(fixed.get_parent()==plane.parts[ORIGINS[id]],"Apoio " + id)
		check(plane.parts[id].is_ancestor_of(torn),"Parte solta " + id)
		for mesh in [fixed,torn]:
			check(mesh.mesh.get_surface_count()==2,"Lotes do modelo em " + mesh.name)
			check(mesh.transform==Transform3D.IDENTITY,"Pivô da ruptura em " + mesh.name)
		var piece: Dictionary = f.fragments[id]
		piece.basis = Basis(Vector3(1.,2.,3.).normalized(),1.27)
		piece.position += Vector3(.3,1.4,-1.2)
		_present()
		var expected := Flight.Fragment.pose(piece)
		check(torn.global_position.distance_to(expected.origin)<.0001,"Posição rompida de " + id)
		check(plane.parts[id].global_transform.is_equal_approx(expected),"Pose de " + id)
		var contact: Vector4 = torn.get_instance_shader_parameter(&"strike")
		plane.reset()
		_present(0.)
		check(contact==torn.get_instance_shader_parameter(&"strike"),"Contato na revisão de " + id)
		_visibility()
	plane.reset()
	f.reset(Vector3.UP * 10.,85.)
	_present()
	_visibility()
	for mesh in plane.parts.values():
		if mesh.name.begins_with("break_"):
			var strike = mesh.get_instance_shader_parameter(&"strike")
			check(strike == null or strike == Vector4.ZERO,"Limpeza " + mesh.name)


func _picture() -> Array:
	var record := []
	for id in Trainer.Damage.NODES:
		for key in Trainer.Damage.NODES[id]:
			var mesh: MeshInstance3D = plane.parts[key]
			record.append(mesh.visible)
			for field in [&"soil",&"strike"]:
				var value = mesh.get_instance_shader_parameter(field)
				record.append(value if value != null else Vector4.ZERO)
			if mesh.visible and key.begins_with("break_"):
				record.append(mesh.global_transform)
	return record


static func rollover() -> Sortie:
	var region := Sortie.Region.new()
	var sortie := Sortie.new(region)
	sortie.cases.write_enabled = false
	sortie.begin(0)
	var state := sortie.f
	state.reset(Vector3(2120.,region.ground(2120.,-212.)+4.95,-212.),91.)
	state.basis *= Basis(Vector3.BACK,deg_to_rad(109.))
	state.velocity.y = -18.
	state._read_state()
	return sortie


func _rewind() -> void:
	var sortie := rollover()
	f = sortie.f
	var pilot := Pilot.new()
	var recorder := Recorder.new()
	pilot.reset(f)
	recorder.begin(sortie,pilot.command)
	var trace := {}
	plane.reset()
	for i in range(1,581):
		sortie.step(DT,pilot.command)
		recorder.record(pilot.command)
		_present()
		if i%7==0 or i==580:
			trace[i] = _picture()
	check(not f.fragments.is_empty(),"Capotamento com pelo menos uma peça solta")
	if "soil" in f:
		check(not plane._damage._marks.is_empty(),"Contato com terreno da região")
	recorder.open()
	for i in range(574,0,-7):
		recorder.seek(i)
		plane.reset()
		_present(0.)
		check(_picture()==trace[i],"Divergência visual no passo %d" % i)
	recorder.exit()
	plane.reset()
	_present(0.)
	check(_picture()==trace[580],"Recuperação do último instante")


func _run() -> void:
	root.add_child(plane)
	_mark_test()
	_detach()
	_rewind()
	print("Avarias visuais | %d verificações | %d erros" % [checks,failures.size()])
	for i in mini(8,failures.size()):
		printerr(failures[i])
	quit(0 if failures.is_empty() else 1)
