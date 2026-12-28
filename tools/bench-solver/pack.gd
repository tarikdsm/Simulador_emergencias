# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Pacote de bancada com scripts de texto. O jogo e os seus pacotes ficam intactos.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--test":
		quit(2)
		return
	var files := ["project.godot", "main.tscn", "runner.gd", "cases.gd",
			"bench/samples.gd", "world/obstacles.gd", "tests/sim_env.gd"]
	for folder in ["base", "candidate"]:
		for file in DirAccess.get_files_at("res://" + folder):
			if file.get_extension() == "gd":
				files.append(folder + "/" + file)
	var pack := PCKPacker.new()
	if pack.pck_start(args[1]) != OK:
		quit(2)
		return
	for name in files:
		var path: String = "res://" + name
		if pack.add_file(path, ProjectSettings.globalize_path(path)) != OK:
			printerr("Erro ao incluir ", path)
			quit(2)
			return
	var empty := ProjectSettings.globalize_path("res://empty.cfg")
	if pack.add_file("res://.godot/global_script_class_cache.cfg", empty) != OK:
		quit(2)
		return
	quit(0 if pack.flush() == OK else 2)
