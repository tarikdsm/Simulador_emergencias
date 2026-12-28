extends SceneTree
## Headless, debug-only stage measurements. Never use draw counters from this test.
## --without-tree-index disables tree insertions in this process only, keeping the same meshes.
## --legacy-allocation tests inserting a first trunk separately from its bounds.
## --compare-index replays the exact insertions for both methods, including farm trees.

const Main = preload("res://main.gd")
const Samples = preload("res://bench/samples.gd")
const Obstacles = preload("res://world/obstacles.gd")

class EmptyIndex extends "res://world/obstacles.gd":
	func add_tree(_base: Vector3, _height: float, _radius: float) -> void:
		pass

class CapturedIndex extends "res://world/obstacles.gd":
	var bases := PackedVector3Array()
	var heights := PackedFloat64Array()
	var radii := PackedFloat64Array()

	func add_tree(base: Vector3, height: float, radius: float) -> void:
		bases.append(base)
		heights.append(height)
		radii.append(radius)
		super(base, height, radius)

class LegacyIndex extends "res://world/obstacles.gd":
	func add_tree(base: Vector3, height: float, radius: float) -> void:
		if height <= 0.0 or radius <= 0.0:
			return
		var half_height := height * 0.5
		radius = minf(radius, half_height)
		if radius > _tree_margin.x:
			_tree_margin = Vector3(radius, 0.0, radius)
		var key := _cell(base)
		var trees := _trees[key] if _trees.has(key) else PackedFloat64Array([INF, -INF])
		trees[0] = minf(trees[0], base.y)
		trees[1] = maxf(trees[1], base.y + height)
		trees.append_array(PackedFloat64Array([base.x, base.y + half_height, base.z, half_height, radius]))
		_trees[key] = trees
		_bottom = minf(_bottom, base.y)
		_top = maxf(_top, base.y + height)

class Probe extends "res://world/forest.gd":
	var meshes_us := 0
	var build_us := 0
	var bytes := 0
	var objects := 0
	var skip_index := false

	func _load_meshes() -> void:
		var t := Time.get_ticks_usec()
		super()
		meshes_us = Time.get_ticks_usec() - t

	func build(environment) -> void:
		var original: Obstacles = environment.obstacles
		if skip_index:
			environment.obstacles = EmptyIndex.new()
		var mem := OS.get_static_memory_usage()
		var count := Performance.get_monitor(Performance.OBJECT_COUNT)
		var t := Time.get_ticks_usec()
		super(environment)
		build_us = Time.get_ticks_usec() - t
		objects = int(Performance.get_monitor(Performance.OBJECT_COUNT) - count)
		bytes = OS.get_static_memory_usage() - mem
		environment.obstacles = original


var app: Main
var forest: Probe
var stages := {}
var previous := {}
var active := "composition"


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--test" not in OS.get_cmdline_user_args():
		printerr("Use --headless --script res://tests/perf_startup.gd -- --test")
		quit(2)
		return
	_begin.call_deferred()


func _begin() -> void:
	previous = _snapshot()
	app = Main.new()
	forest = Probe.new()
	forest.skip_index = "--without-tree-index" in OS.get_cmdline_user_args()
	if "--legacy-allocation" in OS.get_cmdline_user_args():
		app.region.obstacles = LegacyIndex.new()
	if "--compare-index" in OS.get_cmdline_user_args():
		app.region.obstacles = CapturedIndex.new()
	app.forest.free()
	app.forest = forest
	app.launcher = self
	root.add_child(app)


func _snapshot() -> Dictionary:
	return {
		"ms": Time.get_ticks_usec() / 1000.0,
		"mib": OS.get_static_memory_usage() / 1048576.0,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	}


func _mark(next: String) -> void:
	var stamp := _snapshot()
	var delta := {}
	for key in stamp:
		delta[key] = stamp[key] - previous[key]
	stages[active] = delta
	previous = stamp
	active = next


func stage(progress: float, _label: String) -> void:
	if progress < .6: _mark("landscape")
	elif progress < .7: _mark("scenery")
	elif progress < 1.: _mark("forest_and_ui")
	else: _mark("ready")


func finish(_world: Node) -> void:
	app.process_mode = Node.PROCESS_MODE_DISABLED
	_mark("done")
	_report.call_deferred()


func _report() -> void:
	if app.region.obstacles is CapturedIndex:
		_compare(app.region.obstacles)
		return
	var cells := app.region.obstacles._trees
	var singles := 0
	var indexed := 0
	for key in cells:
		var count := (cells[key].size() - 2) / 5
		if count == 1: singles += 1
		indexed += count
	var batches := 0
	var instances := 0
	for key in forest._tiles:
		var tile := forest._tiles[key]
		batches += tile.species.size()
		for kind in tile.species:
			instances += tile.species[kind].data.size() >> 4
	var control := forest.skip_index
	if instances != forest.tree_count or indexed != (0 if control else instances):
		printerr("Inconsistent forest population")
		quit(1)
		return
	var result := {
		"stages": stages, "snapshot": previous,
		"forest": {
			"build_ms": forest.build_us / 1000.0, "meshes_ms": forest.meshes_us / 1000.0,
			"mib": forest.bytes / 1048576.0, "objects": forest.objects,
			"instances": instances, "indexed": indexed, "cells": cells.size(), "singles": singles,
			"index_hash": cells.hash(), "far": forest._groups.size(), "tiles": forest._tiles.size(),
			"batches": batches
		},
		"routes": []
	}
	for quality in 3:
		result.routes.append(await _route(quality))
	print("AUDIT_START ", JSON.stringify(result))
	quit()


func _compare(source: CapturedIndex) -> void:
	var baseline := PackedFloat64Array()
	var sparse := PackedFloat64Array()
	var regular_queries := PackedFloat64Array()
	var sparse_queries := PackedFloat64Array()
	var references: Array[Dictionary] = []
	var bounds := PackedFloat64Array()
	for trial in 18:
		var optimized := trial % 4 in [1, 2]
		var grid: Obstacles = Obstacles.new() if optimized else LegacyIndex.new()
		var start := Time.get_ticks_usec()
		for i in source.bases.size():
			grid.add_tree(source.bases[i], source.heights[i], source.radii[i])
		var elapsed := (Time.get_ticks_usec() - start) * .001
		if optimized: sparse.append(elapsed)
		else: baseline.append(elapsed)
		var limits := PackedFloat64Array([grid._bottom, grid._top])
		if trial == 0: bounds = limits
		if grid._trees != source._trees or grid._tree_margin != source._tree_margin or limits != bounds:
			printerr("Grid data changed")
			quit(1)
			return
		var contacts: Array[Dictionary] = []
		start = Time.get_ticks_usec()
		for i in range(0, source.bases.size(), 17):
			var p := source.bases[i] + Vector3.UP
			contacts.append(grid.sweep(p + Vector3.LEFT, p + Vector3.RIGHT, .11))
		elapsed = (Time.get_ticks_usec() - start) * .001
		if optimized: sparse_queries.append(elapsed)
		else: regular_queries.append(elapsed)
		if trial == 0:
			references = contacts
			if references.is_empty() or {} in references:
				printerr("Expected contact on each sampled trunk")
				quit(1)
				return
		elif contacts != references:
			printerr("Contact data changed")
			quit(1)
			return
	print("AUDIT_INDEX ", JSON.stringify({
		"records": source.bases.size(), "queries": references.size(),
		"baseline_ms": Samples.stats(baseline), "sparse_ms": Samples.stats(sparse),
		"baseline_sweep_ms": Samples.stats(regular_queries), "sparse_sweep_ms": Samples.stats(sparse_queries)
	}))
	quit()


func _route(quality: int) -> Dictionary:
	# Force a cold activation from above the height of all detailed geometry.
	forest.update_view(Vector3(0, 4000, 0), quality)
	await process_frame
	var start := Vector3(1728, app.region.ground(1728, -480) + 24.0, -480)
	var before := Time.get_ticks_usec()
	forest.update_view(start, quality)
	var activation := Time.get_ticks_usec() - before
	var layers := forest._live.size()
	var groups := 0
	for key in forest._live:
		groups += forest._live[key].get_child_count()
	before = Time.get_ticks_usec()
	for i in 10000:
		forest.update_view(start, quality)
	var static_us := (Time.get_ticks_usec() - before) / 10000.0
	var changes := PackedFloat64Array()
	for i in range(1, 101):
		var eye := start + Vector3(0, 0, i * forest.UPDATE_DISTANCE)
		eye.y = app.region.ground(eye.x, eye.z) + 24.0
		before = Time.get_ticks_usec()
		forest.update_view(eye, quality)
		changes.append(Time.get_ticks_usec() - before)
		# Drop queued nodes between movements as in the running game.
		await process_frame
	return {
		"quality": quality, "activation_us": activation, "layers": layers, "groups": groups,
		"stationary_us": static_us, "movement_us": Samples.stats(changes)
	}
