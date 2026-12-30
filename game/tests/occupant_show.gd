# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Duas missões sem intervenção. Acelerar apenas os intervalos entre
## tomadas. O relógio físico, o relatório e os comandos são os do jogo.
const Main := preload("res://main.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const FPS := 30
const DT := 1./120.
var game: Main
var pad := Pad.new()
var out := ""
var headless := false
var frames := 0
var failed := false


func _initialize() -> void:
	var opts := OS.get_cmdline_user_args()
	for arg in opts:
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	headless = DisplayServer.get_name()=="headless"
	if "--test" not in opts or (not headless and out.is_empty()):
		quit(2)
		return
	if not headless and DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))!=OK:
		quit(3)
		return
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if ok: return
	printerr("FAIL ",what)
	failed = true


func _to(seconds: float) -> void:
	while game.recorder.end<roundi(seconds*120.):
		var before := game.recorder.end
		game._physics_process(DT)
		if game.recorder.end==before:
			_check(false,"A gravação se encerrou antes da tomada.")
			return
	game.camera._cut = true


func _clip(label: String, seconds: float, look := Callable()) -> void:
	var count := roundi(seconds*FPS)
	print("TAKE ",frames," ",label," t=",snappedf(game.sortie.f.time_s,.001))
	for i in count:
		if look.is_valid():
			game.camera._last_input = -15.
			game.camera.look = look.call(smoothstep(0.,1.,float(i)/(count-1)))
		if game.menu.screen=="flight":
			for j in 4: game._physics_process(DT)
		game._process(1./FPS)
		if headless:
			if i%30==0: await process_frame
		else:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if img.save_jpg(out.path_join("%05d.jpg" % frames),.97)!=OK:
				failed = true
				return
		frames += 1


func _run() -> void:
	game = Main.new()
	game.pilot = pad
	root.add_child(game)
	game.set_process_input(false)
	game.set_physics_process(false)
	game.set_process(false)
	pad.prefer_pad = true
	game.cfg.set_hud_mode(2)
	game.cfg.start_cockpit = false
	var m := game.menu
	var f := game.sortie.f
	var o := f.occupant
	var r := game.recorder
	var review := game.review
	m.show_page("missions",5)
	await _clip("Missão do motor",2.5)
	game.depart(6)
	_to(2.5)
	await _clip("Da ruptura ao fogo",7.,func(u: float): return Vector2(-.3-1.45*u,-.13))
	_check(f.fire>0. and o.burn_mask==0,"fogo sem dano térmico imediato")
	_to(39.)
	await _clip("Perda de consciência",5.,func(u: float): return Vector2(-1.13+.91*u,-.09))
	_check(o.state==o.State.UNCONSCIOUS and o.cause==o.Cause.SMOKE,"desmaio pela fumaça")
	var loss := roundi(o.first_loss_s*120.)
	game.pause_game()
	m.show_page("report")
	await _clip("Relatório do motor",3.)
	m.seat.open(m)
	await _clip("Pontos de medição",3.5)
	m.seat.nav(m,1,0)
	await _clip("Cabine",3.5)
	m.seat.nav(m,1,0)
	await _clip("Ocorrências",3.5)
	m.seat.inspect(m)
	_check(m.screen=="review" and r.tick==loss,"abrir a ocorrência")
	review._jump(game,loss-120)
	r.rate = 1
	r.playing = true
	await _clip("Amostras antes e depois do desmaio",4.)
	review._action(game,7)
	game.resume()
	_to(58.)
	_check(o.state==o.State.DEAD and o.cause==o.Cause.HEAT,"desfecho pelo calor")
	game.pause_game()
	m.seat.open(m)
	m.seat.nav(m,-1,0)
	await _clip("Exposição prolongada sem intervenção",4.)
	game.home()
	m.show_page("missions",game.sortie.METEOR-1)
	await _clip("Missão da asa",2.5)
	game.depart(game.sortie.METEOR)
	_to(3.)
	await _clip("Abertura sem correção do piloto",5.,func(u: float): return Vector2(-.87+.45*u,-.15))
	_check(f.perforation.w>.24,"asa perfurada")
	for i in 120*112:
		if f.crashed: break
		game._physics_process(DT)
	var crash := r._crash
	_check(crash>0,"contato com o solo")
	_to(crash*DT+20.)
	_check(o.state==o.State.INJURED and not o.history.is_empty() and int(o.history[-1].y)==o.Event.AWAKE,"sobreviveu e recobrou a consciência")
	var awake := roundi(o.history[-1].x*120.) if not o.history.is_empty() else r.end
	game.pause_game()
	review.open(game)
	review._jump(game,crash-216)
	game.camera.look = Vector2(-.6,-.18)
	review._action(game,14)
	r.rate = 1
	r.playing = true
	await _clip("Impactos sucessivos",7.5)
	_check(o.state==o.State.UNCONSCIOUS and o.cause==o.Cause.IMPACT,"desmaio por impacto")
	review._action(game,15)
	await _clip("Acelerações após a queda",4.)
	m.seat.nav(m,-1,0)
	await _clip("Trauma",3.)
	m.seat.inspect(m)
	_check(m.screen=="review" and not r.playing,"inspecionar a segunda colisão")
	await _clip("Instante do trauma",3.)
	review._jump(game,awake-120)
	r.rate = 1
	r.playing = true
	await _clip("Recobrou a consciência",4.)
	_check(o.state==o.State.INJURED and o.blackout_count==1,"trauma persistente após o desmaio")
	review._action(game,15)
	m.seat.nav(m,-1,0)
	await _clip("Duração e resultado após o impacto",4.)
	print("PILOT_FILM frames=",frames," fps=",FPS," ok=",not failed)
	quit(1 if failed else 0)
