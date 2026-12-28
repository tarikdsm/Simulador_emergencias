extends SceneTree
## Synthetic culling experiment. Identical transforms, one mesh and material,
## the same camera path and no distance fade or shadows in every phase.

class Fixture extends Node3D:
	const Runner := preload("res://bench/benchmark.gd")
	const COUNT := 65536
	const SIZES := [4096, 512, 256, 128, 64]
	var _fields: Dictionary[StringName, Node3D] = {}
	var _camera := Camera3D.new()

	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 345129
		var positions := PackedVector3Array()
		for i in COUNT:
			positions.append(Vector3(rng.randf_range(-2048, 2048), 6, rng.randf_range(-2048, 2048)))
		var tree := CylinderMesh.new()
		tree.rings = 1
		tree.radial_segments = 8
		tree.height = 12
		tree.top_radius = 0.0
		tree.bottom_radius = 3
		tree.cap_bottom = false
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.2, 0.55, 0.2)
		tree.material = material
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-52, -35, 0)
		add_child(sun)
		_camera.fov = 60
		_camera.far = 5000
		add_child(_camera)
		_camera.make_current()
		var runner := Runner.new()
		runner.output = "user://multimesh.json"
		runner.context = {"scene": "multimesh", "seed": 345129, "trees": COUNT,
			"reverse": "--reverse" in OS.get_cmdline_user_args()}
		runner.warmup_seconds = 4.0
		runner.phase_seconds = 5.0
		runner.phases.clear()
		for size in SIZES:
			var label := StringName("cell_%d" % size)
			runner.phases.append(label)
			_fields[label] = _make_field(positions, size, tree)
			add_child(_fields[label])
		if "--reverse" in OS.get_cmdline_user_args():
			runner.phases.reverse()
		add_child(runner)

	func _make_field(positions: PackedVector3Array, size: int, tree: Mesh) -> Node3D:
		var field := Node3D.new()
		field.visible = false
		var cells := {}
		for pos in positions:
			var key := Vector2i(floori((pos.x + 2048) / size), floori((pos.z + 2048) / size))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(pos)
		for values: Array in cells.values():
			var group := MultiMeshInstance3D.new()
			var mesh := MultiMesh.new()
			mesh.transform_format = MultiMesh.TRANSFORM_3D
			mesh.mesh = tree
			mesh.instance_count = values.size()
			for i in values.size():
				mesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, values[i]))
			group.multimesh = mesh
			field.add_child(group)
		return field

	func benchmark_phase(phase: StringName) -> void:
		for key in _fields:
			_fields[key].visible = key == phase

	func benchmark_frame(_phase: StringName, progress: float) -> void:
		var angle := TAU * progress
		var height := 25.0 + 575.0 * (0.5 - 0.5 * cos(angle))
		_camera.position = Vector3(330.0 * sin(angle), height, 1000.0 - progress * 2000.0)
		_camera.look_at(_camera.position + Vector3(400.0 * cos(angle), -height, -900.0))


func _init() -> void:
	root.add_child.call_deferred(Fixture.new())
