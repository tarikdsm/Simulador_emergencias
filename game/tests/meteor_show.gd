# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Take the actual flight all the way to the runway. Only the idle cruise
## between shots is elided. The inspection and pilot shots use its recorder.
const Main := preload("res://main.gd")
const Route := preload("res://tests/meteor_route.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const DT := 1./120.
var game: Main
var pad := Pad.new()
var frame := 0
var tick := 0
var entry := -1
var failures := 0


func _initialize() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	game = Main.new()
	game.pilot = pad
	root.add_child(game)
	game.set_process_input(false)
	game.set_physics_process(false)
	game.set_process(false)
	pad.prefer_pad = true
	game.cfg.hud = false
	game.cfg.start_cockpit = false
	game.sound.volume = 1. if "--mix-max" in OS.get_cmdline_user_args() else .7
	game.menu.show_page("missions",game.sortie.METEOR-1)
	await render("missão",68)
	game.depart(game.sortie.METEOR)
	advance_until(3.25,func(): return false)
	await render("externa",152)
	var s := game.sortie
	var f := s.f
	check(entry==643 and f.perforation.w>.249,"perfuração")
	var after := f.position
	game.pause_game()
	game.review.open(game)
	game.review._action(game,11)
	game.menu.visible = false
	await render("inspeção",206)
	check(game.recorder.tick>game.review.impact_tick+15 and game.recorder.playing,"revisão em detalhe")
	game.menu.visible = true
	await render("gravação",63)
	game.review._action(game,11)
	game.review._jump(game,game.review.impact_tick-29)
	game.recorder.playing = true
	game.menu.visible = false
	await render("saída",147)
	check(game.review.underside and f.perforation.w>.249 and game.recorder.tick>game.review.impact_tick+5,"lado inferior da asa")
	game.review._action(game,5)
	game.review._action(game,5)
	game.review._jump(game,game.review.impact_tick-192)
	game.recorder.rate = 2
	game.recorder.playing = true
	game.menu.visible = false
	await render("cabine",123)
	check(f.time_s>7.8 and game.recorder.playing,"cabine sem saltos")
	game.menu.visible = true
	game.review._action(game,7)
	game.resume()
	check(f.position==after,"retorno à trajetória original")
	advance_until(110.,func(): return f.agl_m<14. and f.position.z<1200.)
	game.camera.reset(true)
	await render("aproximação",98)
	game.camera.reset(false)
	await render("toque",172)
	check(f.touchdowns>0 and not f.crashed,"pouso com asa perfurada")
	advance_until(124.,func(): return f.gs_kt<7.)
	await render("parada",92)
	check(s.final_state=="Missão cumprida","frenagem até a parada")
	game.pause_game()
	game.menu.show_page("report")
	await render("relatório",81)
	print("METEOR_SHOW frames=%d failures=%d" % [frame,failures])
	quit(int(failures>0))


func check(value: bool,what: String) -> void:
	if not value:
		failures+=1
		printerr("FAIL ",what)


func step() -> void:
	if tick%12==0 and entry>=0 and tick>=entry+90:
		Route.correct(pad,game.sortie.f)
	game._physics_process(DT)
	tick+=1
	if entry<0 and game.sortie.meteor.collision_s>=0.: entry=tick


func advance_until(limit: float, reached: Callable) -> void:
	while tick<roundi(120.*limit) and not reached.call(): step()
	game.camera._cut = true


func render(shot: String,count: int) -> void:
	var f := game.sortie.f
	print("CUT ",shot," frame=",frame," t=",f.time_s)
	for i in count:
		var t := float(i)/float(count)
		var camera := game.camera
		camera._last_input = -15.
		match shot:
			"externa": camera.look = Vector2(-.83+.41*t,-.17+.08*t)
			"cabine": camera.look = Vector2(lerpf(.04,1.63,smoothstep(.015,.29,t)),.07)
			"aproximação": camera.look = Vector2(.063*(1.-t),-.065)
			"toque": camera.look = Vector2(-1.33+.49*t,.064)
			"parada": camera.look = Vector2(-2.37-.35*t,-.17)
			"relatório":
				if i==0:
					game.sound.reset()
					game.sound.volume = 0.
		if game.menu.screen=="flight":
			for j in 4: step()
		game._process(1./30.)
		await process_frame
		frame+=1
	print("END ",shot," t=",f.time_s," AGL=",f.agl_m," GS=",f.gs_kt," FPM=",f.worst_fpm,
		" status=",game.sortie.final_state," pos=",f.position)
