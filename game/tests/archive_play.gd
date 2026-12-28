# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Exercise the library through the same pad events as the player. Test-only
## saves are isolated even if a real flight is already present on this PC.
const Game := preload("res://main.gd")
const Controls := preload("res://tests/taxi_route.gd").Controls
const Files := preload("res://play/archive.gd")
var game: Game
var pad := Controls.new()
var failures := 0
var checks := 0


func _init() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool,what: String) -> void:
	checks += 1
	if ok: return
	printerr("FAIL ",what)
	failures += 1


func select_row(row: int) -> void:
	for i in posmod(row-game.menu.cursor,game.menu._count()): pad.tap(JOY_BUTTON_DPAD_DOWN)
	pad.tap(JOY_BUTTON_A)


func _run() -> void:
	game = Game.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.pilot.pad = pad.DEVICE
	var m := game.menu
	var rec := game.recorder
	var s := game.sortie
	var files := m.library.files
	check(not files.write_enabled,"test writes disabled")
	files.directory = "user://ensaios/painel-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	files.write_enabled = true
	s.custom_speed = 93
	s.remaining_l = 82.
	s.origin = 2
	var previous := Files.settings(s)
	var best := game.cfg.best.duplicate(true)
	select_row(m.HOME.find("Voos salvos"))
	check(m.screen=="archive" and m._count()==7 and m.cursor==0,"library")
	check(m.library.entries[0].get("meteor",false),"demo preview")
	select_row(1)
	check(m.screen=="archive" and not m.library._message.is_empty(),"empty")
	select_row(0)
	check(m.screen=="review" and game.review.from_library and rec.practice,"demo in practice")
	if m.screen!="review":
		quit(1)
		return
	var hit := game.review.impact_tick
	check(rec.tick==hit-360 and s.f.perforation.w==0.,"before")
	pad.tap(JOY_BUTTON_LEFT_STICK)
	check(game.review.inspecting and rec.playing and rec.rate==0,"inspection")
	for i in 900:
		game.review.update(1./60.,game)
		if rec.tick>=hit+5: break
	check(rec.tick>=hit and s.f.perforation.w>.249,"visible cut")
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="archive" and m.cursor==0 and Files.settings(s)==previous,"plan restored")
	select_row(0)
	pad.tap(JOY_BUTTON_DPAD_RIGHT)
	pad.tap(JOY_BUTTON_X)
	check(m.screen=="flight" and rec.practice and not game.review.from_library and game._has_result,"take over")
	check(rec.end==hit-240,"cut at cursor")
	for i in 320: game._physics_process(1./120.)
	check(s.f.perforation.w>.249 and rec.end==hit+80,"new timeline")
	pad.tap(JOY_BUTTON_START)
	var last := rec._frame.capture()
	select_row(m.PAUSE.find("Salvar voo"))
	check(m.screen=="store" and m._count()==6,"slots")
	for i in 3:
		game._process(1./60.)
		game._physics_process(1./120.)
	check(rec._frame.capture()==last,"paused")
	select_row(1)
	var path := files.path_for(1)
	check(m.library._success and FileAccess.file_exists(path),"saved")
	var bytes := FileAccess.get_file_as_bytes(path)
	select_row(1)
	check(m.screen=="replace" and m.cursor==0,"keep first")
	game._process(1./60.)
	pad.tap(JOY_BUTTON_A)
	check(rec._frame.capture()==last and m.screen=="store" and m.cursor==1,"kept")
	check(FileAccess.get_file_as_bytes(path)==bytes,"untouched")
	pad.tap(JOY_BUTTON_B)
	pad.tap(JOY_BUTTON_START)
	for i in 20: game._physics_process(1./120.)
	pad.tap(JOY_BUTTON_START)
	select_row(m.PAUSE.find("Salvar voo"))
	select_row(1)
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="store" and m.cursor==1 and FileAccess.get_file_as_bytes(path)==bytes,"cancel replace")
	select_row(1)
	select_row(1)
	check(m.screen=="store" and m.library._success and FileAccess.get_file_as_bytes(path)!=bytes,"confirmed")
	pad.tap(JOY_BUTTON_B)
	select_row(m.PAUSE.find("Menu inicial"))
	check(m.screen=="home" and Files.settings(s)==previous,"return after practice")
	select_row(m.HOME.find("Voos salvos"))
	select_row(2)
	check(rec.end==hit+100 and m.screen=="review" and game.review.impact_tick==hit,"local replay")
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="archive" and m.cursor==2,"same slot")
	pad.tap(JOY_BUTTON_B)
	check(m.screen=="home" and m.cursor==m.HOME.find("Voos salvos"),"home focus")
	check(best==game.cfg.best and Files.settings(s)==previous,"no records or preferences changed")
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var folder := ProjectSettings.globalize_path(files.directory)
	if DirAccess.dir_exists_absolute(folder): check(DirAccess.remove_absolute(folder)==OK,"folder cleaned")
	print("LIBRARY checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))
