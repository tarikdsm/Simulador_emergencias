# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## A geometria do desvio é a pele externa do modelo. O código de simulação
## recebe uma cópia de leitura e não precisa de Node, viewport ou arquivo GLB.
const Surface := preload("res://sim/lab_model_surface.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const SHELL := ["fuselage","Windows","engine","wing_l","wing_r","tail",
	"spring_l","spring_r","spring_n","bogie_l","bogie_r","bogie_n","wheel_l","wheel_r","wheel_n"]
const MOVABLE := ["elevator","rudder","flap_l","flap_r","aileron_l","aileron_r"]
var _faces := PackedVector3Array()
var _movable: Array[PackedVector3Array] = []
var _base := Surface.new()
var _pieces: Array[Surface] = []
var _initialized := false


func extract(plane: Trainer) -> void:
	var inverse := plane.global_transform.affine_inverse()
	for name_ in SHELL:
		var node: MeshInstance3D = plane.parts[name_]
		_faces.append_array((inverse * node.global_transform) * node.mesh.get_faces())
	for name_ in MOVABLE:
		var node: MeshInstance3D = plane.parts[name_]
		_movable.append(node.mesh.get_faces())


func poses(plane: Trainer) -> Array[Transform3D]:
	var inverse := plane.global_transform.affine_inverse()
	var states: Array[Transform3D] = []
	for name_ in MOVABLE: states.append(inverse * plane.parts[name_].global_transform)
	return states


# As chamadas a este método são sequenciais no trabalhador de LabTrails.
func assemble(states: Array[Transform3D]) -> Surface:
	if not _initialized:
		_base.configure(_faces)
		for faces in _movable:
			var part := Surface.new()
			part.configure(faces)
			_pieces.append(part)
		_faces.clear()
		_movable.clear()
		_initialized = true
	var surface: Surface = _base.snapshot()
	for i in _pieces.size(): surface.attach(_pieces[i],states[i])
	return surface
