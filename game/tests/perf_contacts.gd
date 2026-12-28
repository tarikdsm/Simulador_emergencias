extends SceneTree
## Compares full aircraft probes with and without a conservative bounding sweep.

const Region := preload("res://world/region.gd")
const Forest := preload("res://world/forest.gd")
const Contacts := preload("res://sim/contact.gd")
const Samples := preload("res://bench/samples.gd")
const COUNT := 2000
var env := Region.new()
var failed := false


func _init() -> void:
	var forest := Forest.new()
	forest.build(env)
	_check_trunks(forest.tree_count)
	forest.free()
	var radius := 0.0
	for shape in Contacts.SHELL:
		radius = maxf(radius, shape[1].length() + shape[2])
	print("CONTACTS probes=%d radius_m=%.3f" % [Contacts.SHELL.size(), radius])
	for altitude in [90.0, 23.0, 7.0]:
		var baseline := _run(altitude, radius, false)
		var filtered := _run(altitude, radius, true)
		if baseline != filtered or (altitude == 7.0 and baseline.is_empty()):
			failed = true
			printerr("Unexpected contacts at ", altitude, " m")
	quit(1 if failed else 0)


## Check every source location, independently of the render batches.
## The actual collision index must contain a solid trunk at half height.
func _check_trunks(count: int) -> void:
	var trees := FileAccess.get_file_as_bytes("res://art/terrain/trees.bin").to_vector4_array()
	var missing := 0
	for tree in trees:
		var p := Vector3(tree.x, env.ground(tree.x, tree.y) + .5 * tree.z, tree.y)
		var hit := env.sweep(p, p, .0)
		if hit.get("kind") != &"tree" or hit.get("t") != 0.0:
			missing += 1
	print("TRUNKS source=%d rendered=%d missing=%d" % [trees.size(), count, missing])
	if trees.size() != 110000 or count != trees.size() or missing != 0:
		failed = true
		printerr("Unexpected forest collision index")


func _run(altitude: float, radius: float, filtered: bool) -> PackedInt32Array:
	var hits := PackedInt32Array()
	var frame_us := PackedFloat64Array()
	var skipped := 0
	var rotation := Basis(Vector3.FORWARD, .17)
	var delta := Vector3(0, -.01, -.45)
	for i in COUNT:
		var x := 1730.0 + 41.0 * sin(.005 * i)
		var z := -20.0 + delta.z * i
		var a := Vector3(x, env.ground(x, z) + altitude, z)
		var time := Time.get_ticks_usec()
		if filtered and not env.obstacles.may_hit(a, a + delta, radius):
			skipped += 1
		else:
			for j in Contacts.SHELL.size():
				var shape: Array = Contacts.SHELL[j]
				var p: Vector3 = a + rotation * shape[1]
				var result := env.sweep(p, p + delta, shape[2])
				if not result.is_empty():
					hits.append(i * Contacts.SHELL.size() + j)
		frame_us.append(Time.get_ticks_usec() - time)
	var stats := Samples.stats(frame_us)
	print("AGL=%d filtered=%s skipped=%d hits=%d mean_us=%.2f p95_us=%.2f" % [
		altitude, filtered, skipped, hits.size(), stats.mean, stats.p95])
	return hits
