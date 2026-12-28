# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Hipótese. Três malhas compartilhadas podem detalhar a frota sem alterar
## o primeiro contato em nenhuma das 12 vagas. O nível distante deve usar
## menos de 1/3 dos triângulos do nível próximo e manter o mesmo envelope.
const Region = preload("res://world/region.gd")
const Fleet = preload("res://world/ground_fleet.gd")
const Scenery = preload("res://world/scenery.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 10: printerr("FAIL ", label)


func _run() -> void:
	var region := Region.new()
	var world := Scenery.new()
	root.add_child(world)
	world.build(region)
	for i in 5:
		_check_space(region, Vector3(142.,1.,271.+i*6.51), -.47)
	for i in [0,2,3,4,7,8,9]:
		_check_space(region, Vector3(188.,1.,310.+i*3.12), PI*.5)
	for i in [1,5,6]:
		var point := Vector3(188.,1.,310.+i*3.12)
		check(region.sweep(point, point, .5).is_empty(), "vaga desocupada")
	for x in [137.,143.]:
		var hit := region.sweep(Vector3(x,1.,375.), Vector3(x,1.,381.), 0.)
		check(hit.get("kind") == &"tank", "tanque")
	var cabinet := region.sweep(Vector3(125.,1.,381.),Vector3(132.,1.,381.),0.)
	check(cabinet.get("kind") == &"fuel", "bomba")
	check(region.sweep(Vector3(133.,1.,376.),Vector3(133.,1.,386.),.4).is_empty(), "vão técnico")
	var builder := Fleet.new()
	for model in 3:
		var mesh := builder._model(model)
		check(mesh.get_surface_count() == 1, "superfície única")
		var high := mesh.surface_get_array_index_len(0)
		var low := builder._indices.size()
		check(low > 0 and low * 3 < high, "redução de triângulos")
		check(mesh.get_aabb().size.x <= 2.19 and mesh.get_aabb().size.z <= 4.71, "largura e comprimento")
		check(mesh.get_aabb().position.y == 0. and mesh.get_aabb().end.y <= 2., "pneus no pavimento")
		var envelope := AABB(builder._points[builder._indices[0]], Vector3.ZERO)
		for index in builder._indices:
			envelope = envelope.expand(builder._points[index])
		check(envelope.position.y == 0. and envelope.size.z >= 4.6 and envelope.size.y >= 1.68, "silhueta distante")
		var valid := true
		for normal in builder._normals:
			valid = valid and normal.is_normalized()
		check(valid, "normais")
		print("Modelo ", model, "  Triângulos ", high / 3, " / ", low / 3)
	print("FLEET checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _check_space(region: Region, center: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	for extent in [basis.x * .965, basis.z * 2.35, Vector3.UP]:
		for s in [-1.,1.]:
			var offset: Vector3 = extent*s
			var origin := center + offset*1.25
			var hit := region.sweep(origin, center, 0.)
			check(hit.get("kind") == &"van", "tipo de colisão")
			check(absf(hit.get("t",0.) - .2) < .0001, "dimensões e orientação")
