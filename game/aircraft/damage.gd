# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Tabela de peças da simulação para os subconjuntos articulados do GLB.
## Só instala o material de impacto quando um componente é atingido.

const Fragment := preload("res://aircraft/fragment.gd")
const DENT := preload("res://aircraft/impact.gdshader")
const NODES := {
	&"fuselage": [&"fuselage"],
	&"wing_l": [&"wing_l", &"aileron_l", &"flap_l"],
	&"wing_r": [&"wing_r", &"aileron_r", &"flap_r"],
	&"tail": [&"tail", &"elevator", &"rudder"],
	&"prop": [&"prop", &"blades"],
	&"engine": [&"engine"],
	&"gear_l": [&"spring_l", &"bogie_l", &"wheel_l"],
	&"gear_r": [&"spring_r", &"bogie_r", &"wheel_r"],
	&"gear_n": [&"spring_n", &"bogie_n", &"wheel_n"],
}
var _fragments := {}
var _surfaces := {}
var _paint := {}
var _amount := {}
var _centres := {}


func reset(parts: Dictionary) -> void:
	for id in _fragments:
		parts[id].top_level = false
	for node in _surfaces:
		for index in _surfaces[node]:
			node.set_surface_override_material(index, _surfaces[node][index])
	_surfaces.clear()
	_amount.clear()
	_centres.clear()
	_fragments.clear()


func sync(f, dt: float, parts: Dictionary, rest: Dictionary, terrain) -> void:
	for id in NODES:
		var severity: float = f.damage[id]
		if severity > 0.0 and (severity != _amount.get(id, 0.0) or f.dents[id] != _centres[id]):
			_amount[id] = severity
			_centres[id] = f.dents[id]
			_apply(id, f.dents[id], severity, parts, rest)
		if f.detached[id] and id != &"fuselage":
			if not _fragments.has(id):
				_fragments[id] = Fragment.new(id, parts[id], f)
				var seam := "break_" + String(id)
				if parts.has(seam):
					parts[seam].visible = true
			_fragments[id].advance(dt, terrain)


func _prepare(node: MeshInstance3D) -> void:
	_surfaces[node] = {}
	for index in node.mesh.get_surface_count():
		var source: StandardMaterial3D = node.mesh.surface_get_material(index)
		if source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		if not _paint.has(source):
			var mat := ShaderMaterial.new()
			mat.shader = DENT
			mat.set_shader_parameter(&"tone", source.albedo_color)
			mat.set_shader_parameter(&"metal", source.metallic)
			mat.set_shader_parameter(&"roughness", source.roughness)
			mat.set_shader_parameter(&"vertex_tint", source.vertex_color_use_as_albedo)
			if source.albedo_texture:
				mat.set_shader_parameter(&"paint", source.albedo_texture)
			_paint[source] = mat
		_surfaces[node][index] = node.get_surface_override_material(index)
		node.set_surface_override_material(index, _paint[source])


func _apply(id: StringName, centre: Vector3, severity: float, parts: Dictionary, rest: Dictionary) -> void:
	var radius := .83
	var distance := .32
	var inward := Vector3(-centre.x, .04 - centre.y, 0.)
	match id:
		&"fuselage":
			distance = .157
			if centre.z > 1.5:
				distance = .251
		&"wing_l", &"wing_r":
			inward = Vector3(clampf(centre.x, -5.05, 5.05) - centre.x,
					.79 + .029 * (absf(centre.x) - .46) - centre.y, .07 - centre.z)
			radius = 1.10
			distance = .49
		&"tail":
			inward = Vector3(-centre.x, .23 - centre.y, clampf(centre.z, 2.94, 5.2) - centre.z)
			radius = .95
		&"engine":
			inward = Vector3(0., -.065, -1.56) - centre
			radius = .94
			distance = .42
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
			distance = .20
	if inward.length_squared() < .002:
		inward = Vector3.UP
	inward = inward.normalized() * distance
	for key in NODES[id]:
		var node: MeshInstance3D = parts[key]
		if not _surfaces.has(node):
			_prepare(node)
		# GLB frames use translation-only bind transforms, including the bogies.
		var offset: Vector3 = rest[key].origin
		var parent := node.get_parent()
		while parent and rest.has(parent.name):
			offset += rest[parent.name].origin
			parent = parent.get_parent()
		var q := centre - offset
		node.set_instance_shader_parameter(&"strike", Vector4(q.x,q.y,q.z,severity))
		node.set_instance_shader_parameter(&"dent", Vector4(inward.x,inward.y,inward.z,radius))
