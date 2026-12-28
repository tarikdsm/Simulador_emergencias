# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Pipelines de transparência que o modo Forward+ adia até o primeiro desenho.

static func once(source: GeometryInstance3D, material: ShaderMaterial) -> void:
	# Uma instância temporária compartilha o formato da malha e o shader reais.
	# Os vértices colapsam, sem cobrir pixels ou alterar o estado do voo.
	var proxy := source.duplicate(0) as GeometryInstance3D
	var preview := material.duplicate() as ShaderMaterial
	preview.set_shader_parameter(&"preparing", true)
	proxy.material_override = preview
	proxy.custom_aabb = AABB(Vector3.ONE * -32768., Vector3.ONE * 65536.)
	proxy.visible = true
	source.add_sibling(proxy)
	RenderingServer.frame_post_draw.connect(proxy.queue_free, CONNECT_ONE_SHOT)
