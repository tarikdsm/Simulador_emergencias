# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## O grão usa as coordenadas da peça, inclusive nos comandos e nas rodas.
## Materiais por instância preservam a malha e o GLB de origem.

const Flight := preload("res://sim/flight.gd")
const COATING := preload("res://aircraft/coating.gdshader")
const GRAIN := preload("res://art/plane/grain.png")
const SURFACES := {
	"Fuselage": 0, "Airfoil": 0, "Enamel": 0,
	"Trim": 1, "Matte": 2, "Upholstery": 2, "Aluminium": 3,
}
var glass := ShaderMaterial.new()
var compass: StandardMaterial3D
var _cache := {}


func apply(parts: Dictionary) -> void:
	glass.shader = preload("res://aircraft/glazing.gdshader")
	glass.set_shader_parameter(&"grain", GRAIN)
	for candidate in parts.values():
		if candidate is MeshInstance3D:
			var node: MeshInstance3D = candidate
			for slot in node.mesh.get_surface_count():
				var src: StandardMaterial3D = node.mesh.surface_get_material(slot)
				var label := src.resource_name
				if label == "Glazing":
					node.set_surface_override_material(slot, glass)
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif label == "MagneticCompass":
					compass = src.duplicate()
					compass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					node.set_surface_override_material(slot, compass)
				elif label in SURFACES:
					if not _cache.has(src):
						_cache[src] = _make(src,SURFACES[label])
					node.set_surface_override_material(slot,_cache[src])


func lamp(src: StandardMaterial3D) -> ShaderMaterial:
	return _make(src,4)


func _make(src: StandardMaterial3D, kind: int) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = COATING
	result.set_shader_parameter(&"detail_map", GRAIN)
	result.set_shader_parameter(&"finish", kind)
	result.set_shader_parameter(&"tone", src.albedo_color)
	result.set_shader_parameter(&"roughness", src.roughness)
	result.set_shader_parameter(&"metal", src.metallic)
	result.set_shader_parameter(&"vertex_tint", src.vertex_color_use_as_albedo)
	if src.albedo_texture:
		result.set_shader_parameter(&"paint", src.albedo_texture)
	return result


func sync(f: Flight, cockpit: bool) -> void:
	glass.set_shader_parameter(&"inside", cockpit)
	compass.uv1_offset.x = f.heading_deg / 360.0
