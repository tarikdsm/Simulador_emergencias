# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Same camera, geometry and quality for two forests, one without replay reuse.
## Compare visible layers, instance populations and node lifetime after every
## frame. Normal flight, switches and cleanup are measured separately.

const Forest = preload("res://world/forest.gd")
const Region = preload("res://world/region.gd")
const Samples = preload("res://bench/samples.gd")
const QUALITY := [2, 1, 0, 1]
const SITES := [Vector2(1728, -480), Vector2(-992, 1024), Vector2(1728, 2700)]
var failures := 0
var frames := 0
var a: Forest
var b: Forest
var env: Region


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--test" not in OS.get_cmdline_user_args():
		printerr("Use --headless --script res://tests/perf_forest_cache.gd -- --test")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	a = Forest.new()
	b = Forest.new()
	env = Region.new()
	root.add_child(a)
	root.add_child(b)
	a.build(Region.new())
	b.build(env)
	var report := {}
	for phase in [&"flight", &"quality", &"review", &"resume"]:
		report[phase] = await _route(phase)
	_check(a.tree_count == 110000 and a.tree_count == b.tree_count, "base forest population")
	_check(b._recent.is_empty(), "cache still retained after 42 stationary frames")
	report.frames = frames
	report.failures = failures
	print("AUDIT_LAYERS ", JSON.stringify(report))
	quit(mini(failures, 1))


func _check(ok: bool, message: String) -> void:
	if ok: return
	if failures < 6: printerr("FAIL frame %d: %s" % [frames, message])
	failures += 1


func _run_view(forest: Forest, eye: Vector3, quality: int) -> int:
	var start := Time.get_ticks_usec()
	forest.update_view(eye, quality)
	return Time.get_ticks_usec() - start


func _route(phase: StringName) -> Dictionary:
	var previous := PackedFloat64Array()
	var current := PackedFloat64Array()
	var switches := PackedFloat64Array()
	var base_switches := PackedFloat64Array()
	var peak_hidden := 0
	var peak_nodes := 0
	var steps := 192 if phase != &"resume" else 42
	var quality := 2
	var eye := Vector3.ZERO
	b.reviewing = phase == &"review"
	for i in steps:
		var old_quality := b._quality
		var old_count := b._recent.size()
		match phase:
			&"flight":
				quality = i / 64
				eye = Vector3(1728., 0., -480. + 22. * (i % 64))
			&"quality":
				quality = QUALITY[i % QUALITY.size()]
				eye = Vector3(1728., 0., -480. + 22. * (i / 16))
			&"review":
				quality = QUALITY[(i / 8) % QUALITY.size()] if i < 160 else 2
				var site: Vector2 = SITES[i % SITES.size()]
				eye = Vector3(site.x, 0., site.y + 12. * (i % 10))
			&"resume":
				eye = b._last_eye
		eye.y = env.ground(eye.x, eye.z) + 24.
		var reference := 0
		var actual := 0
		# Alternate order in pairs to avoid always warming the same variant.
		if i % 4 in [1, 2]:
			actual = _run_view(b, eye, quality)
			reference = _run_view(a, eye, quality)
		else:
			reference = _run_view(a, eye, quality)
			actual = _run_view(b, eye, quality)
		if old_quality == quality:
			previous.append(reference)
			current.append(actual)
		else:
			base_switches.append(reference)
			switches.append(actual)
		await process_frame
		frames += 1
		var limit := int(Forest.REVIEW_LAYERS[quality]) if b.reviewing else 0
		var permitted := maxi(limit, old_count - Forest.RETIRE_PER_FRAME)
		_check(b._recent.size() <= permitted and b._recent.size() <= 308, "cache exceeded budget")
		_check(a._recent.is_empty(), "retained layers outside review")
		if phase in [&"flight", &"quality"]: _check(b._recent.is_empty(), "cold flight cached layers")
		_check(_consistent(), "orphan, duplicate or missing layer, species or instance")
		peak_hidden = maxi(peak_hidden, b._recent.size())
		peak_nodes = maxi(peak_nodes, b.get_child_count())
	if b.reviewing: _check(peak_hidden > 0, "no cache activation during review")
	return {"reference_us": Samples.stats(previous), "update_us": Samples.stats(current),
			"switch_reference_us": Samples.stats(base_switches), "switch_us": Samples.stats(switches),
			"peak_hidden": peak_hidden, "peak_nodes": peak_nodes}


func _consistent() -> bool:
	if a._live.size() != b._live.size(): return false
	if b.get_child_count() != 2 * b._groups.size() + b._live.size() + b._recent.size(): return false
	var owners := {}
	for key in b._recent:
		var node := b._recent[key]
		if b._live.has(key) or node.visible or node.get_parent() != b or owners.has(node):
			return false
		owners[node] = true
	for key in a._live:
		var node: Node3D = b._live.get(key)
		if not node or owners.has(node) or not node.visible or node.get_parent() != b: return false
		owners[node] = true
		var reference := a._live[key]
		if node.get_child_count() != reference.get_child_count(): return false
		var species := b._tiles[Vector2i(key.x, key.y)].species
		if node.get_child_count() != species.size(): return false
		var i := 0
		for kind in species:
			var detail: MultiMeshInstance3D = node.get_child(i)
			var control: MultiMeshInstance3D = reference.get_child(i)
			if detail.multimesh.mesh != b._meshes[kind * 2 + key.z]: return false
			if detail.multimesh.instance_count != control.multimesh.instance_count: return false
			if detail.multimesh.custom_aabb != control.multimesh.custom_aabb: return false
			i += 1
	return true
