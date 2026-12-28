# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## A estrutura fornece deslocamentos no referencial do CG. A malha do GLB
## continua no pivô original, mesmo quando a peça se solta. O shader aplica
## a curva antes da transformação de mundo do avião ou do fragmento.

const GROUPS := {
	&"engine": [&"engine", &"break_back_engine", &"break_prop", &"break_gear_n"],
	&"fuselage": [&"fuselage", &"Windows", &"panel", &"upholstery", &"break_engine", &"break_tail",
			&"break_wing_l", &"break_wing_r", &"break_gear_l", &"break_gear_r"],
	&"tail": [&"tail", &"elevator", &"rudder", &"break_back_tail"],
}
const MODE := {&"engine": -1., &"fuselage": -2., &"tail": -3.}
# Limites internos em |X| e |Z|. Os instrumentos e a região central do
# assento continuam registrados com o manche, mãos e olhos do piloto.
const LINING := {&"panel":Vector2(.49,.828), &"upholstery":Vector2(.347,.264)}
const SAMPLES := [&"flex0", &"flex1", &"flex2", &"flex3", &"flex4",
		&"flex5", &"flex6", &"flex7", &"flex8"]

var _curves: Dictionary[StringName, PackedVector4Array] = {}
var _active: Dictionary[StringName, bool] = {}


func reset(parts: Dictionary) -> void:
	for id in _active:
		if _active[id]:
			_clear(id, parts)
	_curves.clear()
	_active.clear()
	if not parts.is_empty():
		for key in LINING:
			parts[key].set_instance_shader_parameter(&"lining", LINING[key])


func _clear(id: StringName, parts: Dictionary) -> void:
	for key in GROUPS[id]:
		var node: MeshInstance3D = parts[key]
		node.set_instance_shader_parameter(&"mount", Vector4.ZERO)
		node.set_instance_shader_parameter(&"hinge", Vector3.ZERO)
		node.extra_cull_margin = 0.
		for i in _curves[id].size():
			node.set_instance_shader_parameter(SAMPLES[i], Vector4.ZERO)


static func margin(id: StringName, curve: PackedVector4Array) -> float:
	# Limite conservador por peça, incluindo o gradiente vertical e a dobra
	# da chapa. Arredondar para cima evita atualizar a caixa em todo passo.
	var reach := 0.
	var tail := id == &"tail"
	for i in (6 if tail else curve.size()):
		var q := curve[i]
		var h := absf(q.w) * (1.4 if tail else .86)
		reach = maxf(reach,Vector3(q.x,absf(q.y)+h,q.z).length())
	if tail:
		reach += maxf(curve[6].length(),curve[7].length()) + curve[8].length()
	if reach == 0.:
		return 0.
	return ceilf((reach + (.19 if id == &"engine" else .112))*4.) * .25


func _upload(id: StringName, curve: PackedVector4Array, parts: Dictionary, rest: Dictionary) -> void:
	# Os dados da simulação podem ser atualizados no próprio vetor. Guardar a
	# referência aqui faria a comparação do próximo quadro sempre passar.
	_curves[id] = curve.duplicate()
	var padding := margin(id,curve)
	if padding > 0.:
		for key in GROUPS[id]:
			var node: MeshInstance3D = parts[key]
			if not _active.get(id, false):
				var origin: Vector3 = rest[id].origin
				if key != id:
					origin += rest[key].origin
				node.set_instance_shader_parameter(&"mount", Vector4(origin.x, origin.y, origin.z, MODE[id]))
			if node.extra_cull_margin != padding:
				node.extra_cull_margin = padding
			for i in curve.size():
				node.set_instance_shader_parameter(SAMPLES[i], curve[i])
	elif _active.get(id, false):
		_clear(id, parts)
	_active[id] = padding > 0.


func sync(data: Dictionary, parts: Dictionary, rest: Dictionary) -> void:
	for id in GROUPS:
		if not _curves.has(id) or data[id] != _curves[id]:
			_upload(id, data[id], parts, rest)
	if _active.tail:
		# O leme gira sobre uma dobradiça inclinada. Use a orientação real
		# também no profundor, inclusive com os comandos retidos na ruptura.
		for key in [&"elevator", &"rudder"]:
			var node: MeshInstance3D = parts[key]
			var q := node.basis.get_rotation_quaternion()
			node.set_instance_shader_parameter(&"hinge", Vector3(q.x, q.y, q.z))
