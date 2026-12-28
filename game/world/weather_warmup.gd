# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Variantes de material que o modo Forward+ adia até o primeiro desenho.

static func once(source: GeometryInstance3D, material: ShaderMaterial, parent: Node = null) -> void:
	# Uma instância temporária compartilha o formato da malha e o shader reais.
	# Os vértices colapsam, sem cobrir pixels ou alterar o estado do voo.
	var proxy := source.duplicate(0) as GeometryInstance3D
	var preview := material.duplicate() as ShaderMaterial
	preview.set_shader_parameter(&"preparing", true)
	proxy.material_override = preview
	proxy.custom_aabb = AABB(Vector3.ONE * -32768., Vector3.ONE * 65536.)
	proxy.visible = true
	if parent: parent.add_child.call_deferred(proxy)
	else: source.add_sibling(proxy)
	retire(proxy)


static func retire(proxy: GeometryInstance3D) -> void:
	# Durante o carregamento, a cena de abertura ainda é a cena atual e a
	# qualidade de voo pode não ter sido aplicada. Aguarde a câmera principal
	# e a ativação do TAA, com um limite para cenas de teste sem câmera.
	var draws := 0
	for _frame in 10:
		await RenderingServer.frame_post_draw
		if not is_instance_valid(proxy) or proxy.is_queued_for_deletion(): return
		if not proxy.is_inside_tree(): continue
		var scene := proxy.get_tree().current_scene
		if scene and not scene.is_ancestor_of(proxy): continue
		if not proxy.get_viewport().get_camera_3d(): continue
		draws += 1
		if draws == 2: break
	proxy.queue_free()
