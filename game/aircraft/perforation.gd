# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Prepara o trecho perfurável uma vez. O centro e o raio exatos são
## definidos no shader no instante da colisão, sem refazer a malha.

const Cut := preload("res://aircraft/wing_cut.gd")
const TORN := preload("res://aircraft/torn_skin.gdshader")
var _original: Mesh
var _torn: ArrayMesh
var _coating: ShaderMaterial
var _hole := Vector4.ZERO
var _last_age := -1.
var _layers := Vector4.ZERO
var _active := false


func reset(parts: Dictionary) -> void:
	if _active:
		parts.wing_l.mesh = _original
		_active = false
		_last_age = -1.


func bind(wing: MeshInstance3D, origin: Vector3) -> void:
	if not _original:
		_original = wing.mesh
		_coating = ShaderMaterial.new()
		_coating.shader = TORN
		for i in _original.get_surface_count():
			if _original.surface_get_material(i).resource_name == "Airfoil":
				var skin: ShaderMaterial = wing.get_surface_override_material(i)
				for key in [&"paint",&"detail_map",&"tone",&"roughness",&"metal"]:
					_coating.set_shader_parameter(key,skin.get_shader_parameter(key))
		_coating.set_shader_parameter(&"template_hole",Cut.TEMPLATE)
		_torn = Cut.new().build(_original,origin,_coating)
		if DisplayServer.get_name() != "headless":
			# Pré-aquece só a nova superfície. A primeira passagem registra
			# material e variante sem cobrir nenhum pixel da cena.
			var proxy := MeshInstance3D.new()
			var patch := ArrayMesh.new()
			patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
					_torn.surface_get_arrays(_torn.get_surface_count()-1))
			var preview: ShaderMaterial = _coating.duplicate()
			preview.set_shader_parameter(&"hole",Cut.TEMPLATE)
			preview.set_shader_parameter(&"preparing",true)
			patch.surface_set_material(0,preview)
			proxy.mesh = patch
			proxy.custom_aabb = AABB(-Vector3.ONE*32768.,Vector3.ONE*65536.)
			wing.add_child(proxy)
			preload("res://world/weather_warmup.gd").retire(proxy)


func sync(parts: Dictionary, hole: Vector4, elapsed: float, layers := Vector4(.0017,.28,1.,.0016)) -> void:
	if hole.w <= 0. or elapsed < 0.:
		reset(parts)
		return
	var wing: MeshInstance3D = parts.wing_l
	if hole != _hole:
		_coating.set_shader_parameter(&"hole",hole)
		_hole = hole
	if _layers!=layers:
		_layers = layers
		_coating.set_shader_parameter(&"sheet_timing",layers)
	if not _active:
		wing.mesh = _torn
		_active = true
	var age := minf(.38,elapsed)
	if age != _last_age:
		_coating.set_shader_parameter(&"age",age)
		_last_age = age


static func is_entry(hole: Vector4, centre: Vector3) -> bool:
	return hole.w > 0. and absf(centre.y - hole.y) < .24 and \
			Vector2(centre.x - hole.x,centre.z - hole.z).length() < hole.w + .05
