# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Enter a meteor specification, reject invalid data, combine three events
## and recover the same timeline. Pass --out=directory to capture the UI.

const Main := preload("res://main.gd")
const Pilot := preload("res://tests/gameplay_routes.gd").Pad
const Sortie := preload("res://play/sortie.gd")
const Cases := preload("res://play/cases.gd")
const Meteor := preload("res://sim/meteor.gd")
const DT := 1./120.
var out := ""
var checks := 0
var failures := 0
var game: Main


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args:
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
	_run.call_deferred()


func check(ok: bool,description: String) -> void:
	checks+=1
	if not ok:
		printerr("FAIL ",description)
		failures+=1


func tap(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.pressed = true
	e.button_index = button
	game.menu.handle(e)


func keyboard(key: Key) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = key
	game.menu.handle(e)


func shot(name_: String) -> void:
	if out.is_empty() or DisplayServer.get_name()=="headless": return
	game.menu.queue_redraw()
	for i in 6:
		game._process(.002)
		await RenderingServer.frame_post_draw
	var path := out.path_join(name_+".png")
	check(root.get_texture().get_image().save_png(path)==OK,"capture "+name_)


func _run() -> void:
	game = Main.new()
	game.pilot = Pilot.new()
	root.add_child(game)
	game.set_process_input(false)
	game.set_process(false)
	game.set_physics_process(false)
	game.pilot.prefer_pad = true
	game.cfg.start_cockpit = false
	game.sound.volume = 0.
	var s := game.sortie
	var menu := game.menu
	var panel := menu.stone
	var library := s.cases
	var f := s.f
	check(not game.cfg.write_enabled and not library.write_enabled,"isolated")
	menu.show_page("free",6)
	s.origin = 2
	keyboard(KEY_M)
	check(menu.screen=="free","no hidden menu without a meteor")
	s.custom_failure = Sortie.FAULTS.find(&"meteor")
	s.custom_delay = 0.
	await shot("free_meteor")
	tap(JOY_BUTTON_X)
	check(menu.screen=="stone" and panel.trial!=null,"open on square")
	var reference := panel.trial.meteor.diameter
	check(reference>.45 and panel.values.mass==5. and panel.trial.meteor.collision_s>0.,"reference")
	await shot("stone_editor")
	for i in 10: tap(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(panel.values.mass,4.) and panel.trial.meteor.diameter<reference,"smaller aperture")
	tap(JOY_BUTTON_B)
	check(menu.screen=="free" and s.free_stone.is_empty() and menu.cursor==6,"cancel")
	var initial := f.position
	keyboard(KEY_M)
	keyboard(KEY_UP)
	check(menu.cursor==4,"wrap")
	keyboard(KEY_DOWN)
	for i in 30: keyboard(KEY_LEFT)
	# Wing station and distance from the leading edge can change separately.
	keyboard(KEY_DOWN)
	for i in 5: keyboard(KEY_RIGHT)
	keyboard(KEY_DOWN)
	for i in 5: keyboard(KEY_LEFT)
	var expected := panel.trial.meteor.diameter
	var impact := panel.trial.meteor.hole_centre
	check(is_equal_approx(panel.values.mass,2.) and panel.values.span_cm==25 and panel.values.chord_cm==-5,"independent sliders")
	check(impact.x< -4.34 and impact.z<.082,"aim point")
	check(s.f.position==initial and s.f.perforation.w==0. and s.meteor.phase==Meteor.READY,"no side effects")
	game.pilot.prefer_pad = false
	await shot("stone_offset")
	keyboard(KEY_DOWN)
	keyboard(KEY_DOWN)
	keyboard(KEY_ENTER)
	check(menu.screen=="free" and s.free_stone.mass==2. and panel.trial==null,"apply")
	keyboard(KEY_F5)
	for i in 60: game._physics_process(DT)
	check(absf(s.meteor.diameter-expected)<.0001 and s.meteor.mass==2.,"estimate at initial conditions")
	game.depart(Sortie.METEOR)
	for i in 652: game._physics_process(DT)
	check(s.meteor.mass==5. and s.meteor.diameter==.5,"fixed mission is independent")
	game.home()
	game.pilot.prefer_pad = true
	menu.show_page("cases",Cases.REPORTS.size())
	tap(JOY_BUTTON_A)
	var draft := menu.editor.draft
	draft.events = [[1.,"microburst"],[2.,"hail"],[10.,"meteor"]]
	await shot("events_3")
	tap(JOY_BUTTON_X)
	check(menu.screen=="stone" and panel.values.mass==5.,"editor independence")
	for i in 20: tap(JOY_BUTTON_DPAD_LEFT)
	tap(JOY_BUTTON_DPAD_UP)
	tap(JOY_BUTTON_A)
	check(draft.meteor.mass==3. and library.valid(JSON.parse_string(JSON.stringify(draft))),"json round trip")
	var old := draft.duplicate(true)
	old.erase("meteor")
	check(library.valid(old),"legacy saves")
	for v in [{"mass":0.,"span_cm":0,"chord_cm":0},{"mass":5.,"span_cm":26,"chord_cm":0},
			{"mass":INF,"span_cm":0,"chord_cm":0},{"mass":"5","span_cm":0,"chord_cm":0},
			{"mass":NAN,"span_cm":0,"chord_cm":0},{"mass":5.,"span_cm":0,"chord_cm":-5.3},
			{"mass":2.0},{"mass":2.0,"span_cm":.4,"chord_cm":0},[1.,.2,.5],true,null]:
		var bad := old.duplicate(true)
		bad.meteor = v
		check(not library.valid(bad),"invalid preset")
	tap(JOY_BUTTON_START)
	check(menu.screen=="flight" and s.mission==s.CASE and library.active.meteor.mass==3.,"launch edited case")
	await _combined()
	if not out.is_empty():
		menu.show_page("missions",Sortie.HAIL-1)
		await shot("hail_menu")
		menu.cursor = Sortie.MICROBURST-1
		await shot("burst_menu")
	game.home()
	game._process(.1)
	check(s.env.hazards.hail_hits==0 and game.hazard_fx.local_rain==0. and not game.hazard_fx.visible,"back to menu")
	game.queue_free()
	await create_timer(.25).timeout
	print("HAZARD_PLAY checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))


func _combined() -> void:
	var s := game.sortie
	var h := s.env.hazards
	var f := s.f
	var r := game.recorder
	var a := game.sound.wing
	game.sound.volume = .68
	var seen := 0
	var glass := false
	var shell := false
	var maximum := 0.
	var track := PackedVector3Array()
	var stats := PackedVector4Array()
	for i in 120*22:
		game._physics_process(DT)
		track.append(f.position)
		stats.append(Vector4(h.hail_hits,h.microburst,h.hail_panel,f.perforation.w))
		if i%6==5:
			game._process(.05)
			maximum = maxf(maximum,game.hazard_fx.local_rain)
			if a.hail.playing: seen+=1
			if a.glass.playing: glass = true
			if a.shell.playing: shell = true
		if i%120==119: await process_frame
	check(glass and shell and seen>=30,"ice sounds")
	check(a._impact and s.meteor.mass==3. and f.perforation.w>.0,"third incident")
	check(s.events.size()==3 and h.hail_hits>5 and h.microburst>0.,"cumulative damage")
	check(maximum>.45 and game.sound.rain.playing,"rain follows field")
	var pos := f.position
	var end := var_to_bytes([f.damage,f.flex,h.hail_recent,h.hail_glass,f.perforation,s.meteor.position])
	game.pause_game()
	game.review.open(game)
	for i in [1239,21,1876,120,247,620,1211,1250,909]:
		r.seek(i)
		check(f.position==track[i-1],"position after seek")
		check(stats[i-1]==Vector4(h.hail_hits,h.microburst,h.hail_panel,f.perforation.w),"weather after seek")
	r.seek(0)
	for i in r.end:
		r._step()
		if f.position!=track[i] or stats[i]!=Vector4(h.hail_hits,h.microburst,h.hail_panel,f.perforation.w):
			check(false,"combined replay at %d"%i)
			break
	check(end==var_to_bytes([f.damage,f.flex,h.hail_recent,h.hail_glass,f.perforation,s.meteor.position]),"combined signals reproduced")
	game.review._action(game,7)
	check(f.position==pos and game.menu.screen=="pause","exit without changing state")
	game.depart(0)
	s.trigger(&"microburst")
	var count := s.events.size()
	game.controls.act(&"failures",game)
	game.controls.fault = s.FAULTS.find(&"microburst")
	game.controls.act(&"engage",game)
	check(s.events.size()==count and game.controls.toast.contains("curso"),"do not reset ongoing cell")
