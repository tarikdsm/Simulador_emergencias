# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Tabela de peças da simulação para os subconjuntos articulados do GLB.
## As mesmas superfícies acompanham flexão, choque e desprendimento.

const Flight := preload("res://sim/flight.gd")
const Fragment := preload("res://sim/fragment.gd")
const NODES := {
	&"fuselage": [&"fuselage", &"Windows", &"panel", &"upholstery"],
	&"wing_l": [&"wing_l", &"aileron_l", &"flap_l"],
	&"wing_r": [&"wing_r", &"aileron_r", &"flap_r"],
	&"tail": [&"tail", &"elevator", &"rudder"],
	&"prop": [&"prop", &"blades"],
	&"engine": [&"engine"],
	&"gear_l": [&"spring_l", &"bogie_l", &"wheel_l"],
	&"gear_r": [&"spring_r", &"bogie_r", &"wheel_r"],
	&"gear_n": [&"spring_n", &"bogie_n", &"wheel_n"],
}
const STATIONS := [&"flex0", &"flex1", &"flex2", &"flex3", &"flex4"]
const SEAMS := {
	&"engine": Vector2(-2.228,-1.112),
	&"fuselage": Vector2(-1.112,2.94),
	&"tail": Vector2(2.94,5.98),
}
var _frame := preload("res://aircraft/frame.gd").new()
var _puncture := preload("res://aircraft/perforation.gd").new()
var _fragments := {}
var _amount := {}
var _centres := {}


func reset(parts: Dictionary) -> void:
	_frame.reset(parts)
	_puncture.reset(parts)
	for id in _fragments:
		parts[id].top_level = false
	for id in _amount:
		for key in NODES[id]:
			parts[key].set_instance_shader_parameter(&"strike", Vector4.ZERO)
			parts[key].set_instance_shader_parameter(&"dent", Vector4.ZERO)
			if SEAMS.has(id):
				parts[key].set_instance_shader_parameter(&"seams", Vector2.ZERO)
	_amount.clear()
	_centres.clear()
	_fragments.clear()


func bind(parts: Dictionary, rest: Dictionary) -> void:
	_puncture.bind(parts.wing_l,rest.wing_l.origin)
	for id in [&"wing_l", &"wing_r"]:
		for key in NODES[id]:
			var origin: Vector3 = rest[id].origin
			if key != id:
				origin += rest[key].origin
			var node: MeshInstance3D = parts[key]
			node.set_instance_shader_parameter(&"mount", Vector4(origin.x,origin.y,origin.z,1.0))
			node.set_instance_shader_parameter(&"hinge", Vector3.ZERO)
			node.extra_cull_margin = 1.7
			for param in STATIONS:
				node.set_instance_shader_parameter(param, Vector4.ZERO)


func _wing(id: StringName, data: PackedVector4Array, parts: Dictionary, rest: Dictionary) -> void:
	for key in NODES[id]:
		var node: MeshInstance3D = parts[key]
		if key != id:
			var offset: Vector3 = node.position - rest[key].origin
			node.set_instance_shader_parameter(&"hinge", Vector3(offset.y,offset.z,node.rotation.x))
		for index in 5:
			node.set_instance_shader_parameter(STATIONS[index], data[index])


func sync(f: Flight, parts: Dictionary, rest: Dictionary) -> void:
	_frame.sync(f.frame_flex, parts, rest)
	if f.perforation.w > 0. or _puncture._active:
		_puncture.sync(parts,f.perforation,f.time_s-f.perforation_s)
	if not f.detached.prop:
		var hub: Vector3 = rest.prop.origin
		parts.prop.position = hub + f.frame_offset(&"prop", hub)
	for id in [&"wing_l", &"wing_r"]:
		if not _fragments.has(id):
			_wing(id,f.flex[id],parts,rest)
	for id in NODES:
		var severity: float = f.damage[id]
		if severity > 0.0 and (severity != _amount.get(id, 0.0) or f.dents[id] != _centres[id]):
			_amount[id] = severity
			_centres[id] = f.dents[id]
			# O próprio rasgo já representa o contato. Não sobrepor uma
			# segunda concavidade de um metro ao redor do mesmo furo.
			if id == &"wing_l" and _puncture.is_entry(f.perforation,f.dents[id]):
				severity = 0.
			_apply(id, f.dents[id], severity, parts, rest)
		if f.fragments.has(id):
			if not _fragments.has(id):
				parts[id].top_level = true
				_fragments[id] = true
				var seam := "break_" + String(id)
				if parts.has(seam):
					parts[seam].visible = true
			parts[id].global_transform = Fragment.pose(f.fragments[id])


func _apply(id: StringName, centre: Vector3, severity: float, parts: Dictionary, rest: Dictionary) -> void:
	var radius := .83
	var distance := .32
	var inward := Vector3(-centre.x, .04 - centre.y, 0.)
	match id:
		&"fuselage":
			# A malha de cavernas já leva o deslocamento estrutural.
			# O amassado local representa apenas a dobra da chapa.
			distance = .092 if centre.z > 1.5 else .058
		&"wing_l", &"wing_r":
			inward = Vector3(clampf(centre.x, -5.05, 5.05) - centre.x,
					.79 + .029 * (absf(centre.x) - .46) - centre.y, .07 - centre.z)
			radius = 1.10
			distance = .235
		&"tail":
			inward = Vector3(-centre.x, .23 - centre.y, clampf(centre.z, 2.94, 5.2) - centre.z)
			radius = .95
			distance = .084
		&"engine":
			inward = Vector3(0., -.065, -1.56) - centre
			radius = .94
			distance = .154
		&"prop":
			# Flight contacts trace a disc, but the model only has two blades.
			var local: Vector3 = parts.prop.basis.inverse() * (centre - rest.prop.origin)
			centre = rest.prop.origin + Vector3(0., -.86 if local.y < 0. else .86, 0.)
			inward = Vector3.BACK
			distance = .335
			radius = .7
		&"gear_l", &"gear_r", &"gear_n":
			inward = Vector3(-.4 * centre.x, .25, .56)
			radius = .54
			distance = .075
	if inward.length_squared() < .002:
		inward = Vector3.UP
	inward = inward.normalized() * distance
	for key in NODES[id]:
		var node: MeshInstance3D = parts[key]
		# GLB frames use translation-only bind transforms, including the bogies.
		var offset: Vector3 = rest[key].origin
		var parent := node.get_parent()
		while parent and rest.has(parent.name):
			offset += rest[parent.name].origin
			parent = parent.get_parent()
		var q := centre - offset
		node.set_instance_shader_parameter(&"strike", Vector4(q.x,q.y,q.z,severity))
		node.set_instance_shader_parameter(&"dent", Vector4(inward.x,inward.y,inward.z,radius))
		if SEAMS.has(id):
			node.set_instance_shader_parameter(&"seams", SEAMS[id] - Vector2.ONE * offset.z)
