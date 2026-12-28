# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Captura para o modo Movie Maker do Godot a 30 quadros/s. Entre tomadas
## avançamos a dinâmica completa em passos fixos sem desenhar o intervalo.

const Main := preload("res://main.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const Diversions := preload("res://tests/diversions.gd")
const DT := 1./120.
const FPS := 30
var game: Main
var pad := Pad.new()
var frame := 0
var failures := 0
var tick := 0
var shot := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		printerr("Use -- --test")
		quit(2)
		return
	game = Main.new()
	game.pilot = pad
	root.add_child(game)
	game.set_process_input(false)
	game.set_physics_process(false)
	game.set_process(false)
	pad.prefer_pad = true
	var s := game.sortie
	var f := s.f
	game.cfg.start_cockpit = false
	if "--mix-max" in OS.get_cmdline_user_args(): game.sound.volume = 1.
	_start("menu")
	await _render(60)
	_start("decolagem")
	s.sky = 0
	s.origin = 0
	game.depart(0)
	game.cfg.hud = true
	_until(27.,func(): return f.ias_kt>=51.)
	await _render(165)
	_check(not f.on_ground and f.agl_m>2.,"decolagem")
	_start("serra")
	s.sky = 3
	s.origin = 2
	s.custom_height = 195.
	game.depart(0)
	game.cfg.hud = false
	pad.analog = Vector2(-.46,0.)
	await _render(113)
	_start("chuva")
	game.depart(5)
	game.camera.reset(true)
	_until(25.,func(): return f.position.z<1710.)
	await _render(113)
	_start("microexplosão")
	game.depart(s.MICROBURST)
	_until(17.,func(): return false)
	await _render(142)
	_check(s.env.hazards.microburst>.2,"vento da célula")
	_start("granizo")
	game.depart(s.HAIL)
	game.camera.reset(true)
	_until(8.,func(): return false)
	await _render(145)
	_check(s.env.hazards.hail_hits>8 and s.env.hazards.hail_panel>.0,"impactos do gelo")
	_start("meteorito")
	game.depart(s.METEOR)
	_until(9.,func(): return false)
	game.pause_game()
	game.review.open(game)
	game.review._action(game,11)
	game.review._jump(game,game.review.impact_tick-30)
	game.recorder.playing = true
	game.menu.visible = false
	await _render(139)
	_check(f.perforation.w>.249,"perfuração vista em detalhe")
	game.menu.visible = true
	game.review._action(game,7)
	_start("fogo")
	game.depart(6)
	_until(5.,func(): return false)
	await _render(109)
	_check(f.fire>0.,"incêndio")
	_start("impacto")
	game.benchmark_phase(&"impact")
	_until(2.,func(): return false)
	await _render(145)
	_check(f.crashed and f.fragments.size()>=2,"impacto com ruptura")
	_start("revisao")
	game.review.open(game)
	game.review._jump(game,maxi(0,game.recorder._crash-50))
	game.recorder.rate = 1
	game.recorder.playing = true
	await _render(90)
	game.review._action(game,7)
	_start("lago")
	game.depart(10)
	_until(36.,func(): return f.agl_m<6.)
	await _render(153)
	_check(f.in_water and not f.crashed and f.worst_fpm<500.,"amerissagem")
	_start("noite")
	s.sky = 5
	s.origin = 2
	s.custom_height = 110.
	game.depart(0)
	f.reset(Vector3(0,48,1220),68.,0.,381.,20)
	pad.reset(f)
	game.recorder.begin(s,pad.command)
	game.camera.reset(true)
	await _render(105)
	_start("pouso")
	game.depart(3)
	_until(125.,func(): return f.agl_m<4.2 and f.position.z<1000.)
	await _render(218)
	_check(f.touchdowns>0 and not f.crashed,"pouso sem motor")
	print("SHOWCASE frames=%d failures=%d"%[frame,failures])
	quit(int(failures>0))


func _check(ok: bool,what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",what)


func _start(name_of_shot: String) -> void:
	shot = name_of_shot
	tick = 0
	pad.restore([Vector2.ZERO,0,0,false,JOY_BUTTON_INVALID])
	print("CUT ",shot," frame=",frame)


func _until(maximum: float,stop: Callable) -> void:
	for i in roundi(maximum*120.):
		if stop.call(): break
		_step()
	game.camera._cut = true


func _step() -> void:
	var f := game.sortie.f
	if tick%12==0:
		match shot:
			"decolagem":
				pad.trigger = 1
				pad.analog.y = 1. if f.on_ground and f.ias_kt>55. else 0.
			"lago": Diversions.decide(pad,game.sortie,true,-1)
			"pouso":
				if f.agl_m<8. and f.position.z<1500.:
					pad.trigger = -1
					pad.analog.y = .81
				if f.touchdowns>0:
					pad.analog.y = 0.
					pad.braking = true
	game._physics_process(DT)
	tick += 1


func _render(count: int) -> void:
	for i in count:
		var t := float(i)/float(count)
		var camera := game.camera
		camera._last_input = -5.
		match shot:
			"decolagem": camera.look = Vector2(.76-.56*t,-.08+.13*t)
			"serra": camera.look = Vector2(.11-.14*t,-.03)
			"chuva": camera.look = Vector2(.17*sin(t*PI),-.046)
			"microexplosão": camera.look = Vector2(-.16+.35*t,-.012)
			"granizo": camera.look = Vector2(.021-.094*t,.031)
			"fogo": camera.look = Vector2(.82+.55*t,.062)
			"impacto": camera.look = Vector2(.29,-.12)
			"revisao": camera.look = Vector2(-1.05,-.14)
			"lago": camera.look = Vector2(.76+.55*t,.03)
			"pouso":
				camera.look = Vector2(-1.42+.45*t,.082)
				if i == count-15:
					game.sound.reset()
					game.sound.volume = 0.
		if game.menu.screen=="flight":
			for k in 4: _step()
		game._process(1./FPS)
		await process_frame
		frame += 1
	var f := game.sortie.f
	print("END ",shot," t=",f.time_s," AGL=",f.agl_m," GS=",f.gs_kt," FPM=",f.worst_fpm,
			" water=",f.in_water," crash=",f.crashed," fragments=",f.fragments.size())
