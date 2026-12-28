# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## A segunda passagem usa os mesmos vértices e as mesmas curvas estruturais.
## Não há outra pele por cima do vão perfurado nem uma cópia do avião.

const Warmup := preload("res://world/weather_warmup.gd")
const HULL := preload("res://world/hail_skin.gdshader")
const GLASS := preload("res://world/hail_glass.gdshader")

var layer := ShaderMaterial.new()
var active := false
var _source: MeshInstance3D
var _slot := -1
var _base: ShaderMaterial
var _coating: ShaderMaterial
var _glass := false
var _saved := PackedVector4Array()


func bind(source: MeshInstance3D, glass: bool, warm: bool, root: Node) -> void:
	_source = source
	_glass = glass
	var label := "Glazing" if glass else "Airfoil"
	for i in source.mesh.get_surface_count():
		if source.mesh.surface_get_material(i).resource_name == label:
			_slot = i
			break
	assert(_slot >= 0)
	_base = source.get_active_material(_slot)
	layer.shader = GLASS if glass else HULL
	layer.render_priority = 94 if glass else -86
	if not glass:
		# Airfoil também é usado nos flaps e no aileron. A cópia pertence
		# só à superfície fixa desta asa. Glazing já é único por avião.
		_coating = _base.duplicate()
		_coating.next_pass = layer
		for key in [&"tone", &"paint"]:
			layer.set_shader_parameter(key, _base.get_shader_parameter(key))
	if warm:
		var proxy := MeshInstance3D.new()
		var skin := ArrayMesh.new()
		skin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.mesh.surface_get_arrays(_slot))
		proxy.mesh = skin
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		proxy.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		Warmup.once(proxy, layer, root)
		proxy.free()


func sync(marks: PackedVector4Array, inside := false, night := false) -> void:
	if marks.is_empty():
		if active: clear()
		return
	if not active:
		active = true
		if _glass:
			_base.next_pass = layer
		else:
			_source.set_surface_override_material(_slot, _coating)
	if _saved != marks:
		_saved = marks.duplicate()
		var data := _saved.duplicate()
		data.resize(5 if _glass else 14)
		layer.set_shader_parameter(&"marks", data)
		layer.set_shader_parameter(&"count", marks.size())
	if _glass:
		layer.set_shader_parameter(&"night", night)
		layer.set_shader_parameter(&"inside", inside)


func clear() -> void:
	if not active: return
	active = false
	if _glass:
		_base.next_pass = null
	else:
		_source.set_surface_override_material(_slot, _base)
	_saved.clear()
	layer.set_shader_parameter(&"count", 0)
