# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Passeio filmado pela interface de produção. Para reproduzir com som
## desativado e passo de vídeo fixo, use tools/film-tunnel.ps1.
## --headless --script res://tests/tunnel_show.gd -- --test verifica
## o percurso e os cálculos no mesmo relógio sem gravar imagens.
const Main := preload("res://main.gd")
const Lab := preload("res://ui/tunnel.gd")
const FPS := 30
var app: Main
var lab: Lab
var out := ""
var count := 0
var failed := false
var headless := false
var frame: Signal


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	headless = DisplayServer.get_name()=="headless"
	frame = process_frame if headless else RenderingServer.frame_post_draw
	for arg in args:
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if "--test" not in args or (not headless and out.is_empty()):
		quit(2)
		return
	if not headless and DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))!=OK:
		quit(3)
		return
	app = Main.new()
	root.add_child(app)
	app.set_process_input(false)
	app.pilot.pad = -1
	app.pilot.prefer_pad = false
	app.menu.cursor = app.menu.HOME.find("Teste de vento")
	app.menu.queue_redraw()
	for i in 20: await frame
	await clip("Menu",2.)
	app.menu.accept()
	lab = app.tunnel
	# Quatro passos completos por quadro. O relógio fica parado enquanto
	# o desenho do próximo corte aguarda a primeira malha de trajetórias.
	app.set_physics_process(false)
	app.set_process(false)
	var s := lab.stage
	await clip("Cruzeiro",4.,func(u: float):
		s.yaw = -2.44 + u*.95
		s.pitch = .33 + sin(PI*u)*.2
		s.orbit(Vector2.ZERO))
	lab.select(0)
	lab._tab(2)
	s.reset_view()
	s.yaw = -.78
	s.pitch = .42
	s.orbit(Vector2.ZERO)
	await clip("Ailerons",4.,func(u: float):
		lab._set_value(0,roundf(85.*sin(TAU*u)))
		s.yaw = -.78+1.45*u
		s.orbit(Vector2.ZERO))
	lab.select(2)
	lab.panel.cursor = 3
	s.vector_mode = 1
	s.reset_view(1)
	s.pitch = .22
	s.orbit(Vector2.ZERO)
	await clip("Pouso",3.,func(u: float):
		lab._set_value(3,roundf(30.*smoothstep(.05,.76,u))))
	lab.select(4)
	s.reset_view()
	lab._tab(0)
	lab.panel.cursor = 1
	await clip("Vento cruzado",3.5,func(u: float):
		lab._set_value(1,roundf(14.-29.*smoothstep(.08,.90,u))))
	lab.select(1)
	lab._tab(1)
	lab.panel.cursor = 2
	await clip("Pressão",3.,func(u: float):
		lab._set_value(2,roundf(846.-182.*u)))
	lab.select(5)
	await clip("Abertura",4.,func(u: float):
		s.yaw = -1.93+u*.92
		s.pitch = .87+u*.37
		s.orbit(Vector2.ZERO))
	lab._tab(6)
	await clip("Sonda",3.)
	# A mesma ação do painel registra a asa íntegra com vento, comandos e
	# motor do instante filmado. Não avançar a física entre os dois cortes.
	lab._activate({"id":&"compare_hole"})
	lab._action("dismiss")
	lab._action("slice")
	if not await _wait_map():
		quit(5)
		return
	await clip("Corte",2.5)
	lab._volume_action()
	if not await _wait_map() or not lab._projected():
		quit(6)
		return
	await clip("Volume",2.5)
	lab._pair_action()
	if not await _wait_map() or not lab._delta or not lab._projected() or lab._delta.opened<=0:
		quit(12)
		return
	print("PAIR wing opened=",lab._delta.opened," common=",lab._delta.count)
	await clip("Asa perfurada · Atual − base",4.)
	lab._toggle_spatial()
	await clip("Camadas",5.,func(u: float):
		lab._move_depth(roundi(12.+6.*sin(TAU*u))-lab._depth)
		s.yaw = -1.93+.53*sin(TAU*u)
		s.pitch = .47+.50*u
		s.orbit(Vector2.ZERO))
	lab.spatial.hide_plane()
	await clip("Passagem pela asa",3.,func(u: float):
		s.yaw = -1.93-.55*u
		s.pitch = .97-1.27*u
		s.orbit(Vector2.ZERO))
	lab._toggle_spatial()
	lab._close_cut()
	lab._tab(4)
	s.reset_view(5)
	await clip("Face inferior",2.5,func(u: float):
		s.yaw = -1.93-u*.53
		s.orbit(Vector2.ZERO))
	s.reset_view(3)
	s.vector_mode = 4
	await clip("Carga nas asas",3.)
	lab.panel.cursor = 5
	lab._activate(lab.panel.items[5])
	await clip("Comparação",4.5,func(u: float):
		lab.selected = roundi(8.+61.*u))
	lab._action("dismiss")
	lab.select(1)
	lab._tab(3)
	s.reset_view()
	s.vector_mode = 0
	lab._action("reference")
	await clip("Hélice sob potência",2.)
	lab.message_s = 0.
	lab.panel.cursor = 1
	lab._activate({"id":&"ignition"})
	lab._activate({"id":&"equilibrate"})
	await clip("Hélice em molinete",2.)
	if not lab._windmill():
		quit(13)
		return
	lab._action("slice")
	if not await _wait_map() or lab.panel.probe.name_!="Hélice" or lab.cut.plane!=1 or lab.cut_metric!=1:
		quit(14)
		return
	lab._pair_action()
	if not await _wait_map() or not lab._delta:
		quit(15)
		return
	var k := lab.cut.index(lab.cut_at)
	var change := lab._delta.quantity(k,lab.cut_metric)
	if not is_finite(change) or change>=0.:
		quit(16)
		return
	print("PAIR rotor Vy=",lab._delta.prior.flow[k].y," -> ",lab.cut.flow[k].y," delta=",change)
	await clip("Giro do ar · Atual − base",4.)
	lab._close_cut()
	lab.cut_metric = 0
	lab.select(1)
	lab._tab(3)
	lab._activate({"id":&"thermal"})
	lab.panel.cursor = 4
	await clip("Motor quente",1.)
	lab._activate({"id":&"rupture"})
	await clip("Vazamento",2.5)
	lab.panel.cursor = 2
	lab._activate({"id":&"valve"})
	await clip("Isolamento",5.)
	lab._activate({"id":&"thermal"})
	lab.select(1)
	lab._activate({"id":&"drive"},1)
	lab.bench.throttle = 1.
	lab.bench.equilibrate()
	lab.panel.rebuild()
	s.yaw = .96
	s.pitch = -.21
	s.orbit(Vector2.ZERO)
	await clip("Um turbojato",2.)
	lab._tab(6)
	lab.panel.probe.place(lab.bench,-1)
	lab._probe_sample()
	lab.panel.rebuild()
	await clip("Sonda de escape",2.5)
	lab._action("slice")
	if not await _wait_map():
		quit(7)
		return
	lab._volume_action()
	if not await _wait_map() or not lab._projected() or not lab._port_info().begins_with("Saída"):
		quit(8)
		return
	await clip("Vazão e densidade",3.)
	lab._toggle_spatial()
	await clip("Escape",5.,func(u: float):
		s.yaw = -1.27+.65*u
		s.pitch = -.28-.16*u
		s.orbit(Vector2.ZERO))
	lab._close_cut()
	lab._tab(3)
	lab.select(0)
	lab._activate({"id":&"drive"},1)
	if lab.bench.drive!=lab.bench.TWIN_JET: failed = true
	lab.panel.cursor = 3
	s.yaw = -.82
	s.pitch = .07
	s.orbit(Vector2.ZERO)
	await clip("Dois turbojatos",2.)
	lab._activate({"id":&"ignition_r"})
	await clip("Corte do direito",4.,func(u: float):
		s.yaw = -.82 - u*1.18
		s.pitch = .07 - .37*u
		s.orbit(Vector2.ZERO))
	s.model.make_canopy()
	lab._install(true)
	lab.message_s = 0.
	await clip("Canópia",4.,func(u: float):
		s.yaw = -2.44+u*1.62
		s.orbit(Vector2.ZERO))
	if not lab.import_glb("res://art/plane/visitante.glb"): failed = true
	lab.message_s = 0.
	await clip("GLB",3.5,func(u: float):
		s.yaw = -2.44-u*1.66
		s.orbit(Vector2.ZERO))
	lab._glider()
	if lab.panel.kind!=3: failed = true
	s.vector_mode = 4
	s.reset_view(3)
	s.pitch = .22
	s.orbit(Vector2.ZERO)
	lab.message_s = 0.
	await clip("Planador",4.,func(u: float):
		lab._set_value(0,roundf(78.*sin(TAU*u))))
	lab._action("wide")
	await clip("Vista ampla",3.,func(u: float):
		s.yaw = -.82*u
		s.pitch = .22+.49*u
		s.orbit(Vector2.ZERO))
	lab._action("wide")
	lab._trainer()
	lab._tab(0)
	s.vector_mode = 0
	await clip("PT-SDV",2.5)
	lab.close()
	lab = null
	app.menu.library.open(app.menu,false)
	app.menu.accept()
	app.menu.library.finish(app.menu,true)
	if app.review.impact_tick<1:
		quit(4)
		return
	app.review._jump(app,app.review.impact_tick-240)
	app.review._action(app,14)
	app.recorder.playing = true
	await clip("Piloto",4.)
	app.review._action(app,15)
	await clip("Sensores",3.)
	app.menu.seat.nav(app.menu,1,0)
	await clip("Cabine",2.5)
	app.menu.back()
	app.review._jump(app,app.review.impact_tick-240)
	app.review._action(app,12)
	app.recorder.playing = true
	await clip("Dados do voo",4.)
	app.review._action(app,13)
	lab = app.tunnel
	await clip("Condição da caixa-preta",4.,func(u: float):
		lab.stage.yaw = -2.44+u*.84
		lab.stage.orbit(Vector2.ZERO))
	lab._action("sequence")
	if not lab.sequence.active:
		quit(17)
		return
	lab._sequence_action("seek",app.review.impact_tick-180)
	lab._sequence_action("rate")
	lab._sequence_action("pause")
	await clip("Rever sequência no túnel",6.,func(u: float):
		lab.stage.yaw = -2.42+.72*u
		lab.stage.pitch = .38+.47*u
		lab.stage.orbit(Vector2.ZERO))
	if lab.bench.bore_diameter<.49 or lab.sequence.tick!=app.review.impact_tick+180:
		quit(18)
		return
	lab._sequence_action("hold")
	lab.slot_folder = out if not out.is_empty() else "res://../.cache/film-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	lab._tab(0)
	lab._activate({"id":&"archive"})
	await clip("Guardar uma condição",3.)
	_key(KEY_ENTER)
	if lab.archive.visible or lab._slot_info(0).is_empty():
		quit(19)
		return
	lab.close()
	lab = null
	app.review._action(app,7)
	app.menu._nav(1,0)
	await clip("Exemplos",2.)
	app.menu.accept()
	app.menu.library.finish(app.menu,true)
	if app.menu.screen!="review" or app.review.telemetry.delta.mark<0:
		quit(9)
		return
	await clip("Mergulho",3.)
	app.review._action(app,16)
	if not app.review.study:
		quit(10)
		return
	app.review.study.poll(true)
	if app.review.telemetry.forces.get("phase")!="ready":
		quit(11)
		return
	await clip("Forças na manobra",4.)
	app.review._action(app,15)
	app.review._action(app,13)
	lab = app.tunnel
	lab._action("sequence")
	var minimum := app.recorder.tick
	lab._sequence_action("seek",minimum-600)
	lab.stage.reset_view(1)
	_key(KEY_I)
	lab._sequence_action("pause")
	await clip("Trajetória e ar relativo",5.)
	lab._sequence_action("pause")
	if not lab.sequence_ui.trajectory or lab.sequence.tick!=minimum or Vector2(lab.sequence.velocity.x,lab.sequence.velocity.z).length()>.03:
		quit(20)
		return
	await clip("Mínimo horizontal",2.5)
	lab._sequence_action("cancel")
	lab.close()
	lab = null
	app.recorder.rate = 2
	app.recorder.playing = true
	await clip("Recuperação",7.)
	app.review._action(app,7)
	app.menu._nav(1,0)
	app.menu.accept()
	app.menu.library.finish(app.menu,true)
	if app.menu.screen!="review" or not app.review.telemetry.pilot:
		quit(21)
		return
	app.review._jump(app,480)
	app.review._action(app,12)
	app.review._action(app,13)
	lab = app.tunnel
	lab._action("sequence")
	lab._sequence_action("pause")
	await clip("Da ruptura à chama",6.,func(u: float):
		lab.stage.yaw = -2.49+.47*u
		lab.stage.pitch = .21
		lab.stage.orbit(Vector2.ZERO))
	if lab.sequence.tick!=1200 or lab.bench.f.fire<=0.:
		quit(22)
		return
	lab._sequence_action("hold")
	lab._tab(3)
	lab._activate({"id":&"thermal"})
	lab.panel.cursor = 2
	lab.message_s = 0.
	await clip("Chama trazida do voo",2.)
	lab._activate({"id":&"valve"})
	lab._action("pause")
	await clip("Corte na bancada",4.)
	if not is_equal_approx(lab.bench.extinguished_s,229./120.) or app.sortie.f.time_s>4.01:
		quit(23)
		return
	lab.close()
	lab = null
	print("FILM_CHECK" if headless else "FILM"," frames=",count," fps=",FPS," ok=",not failed)
	quit(1 if failed else 0)


func _key(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = true
	lab.handle(e)
	e.pressed = false
	lab.handle(e)


func _wait_map() -> bool:
	# O prazo real protege contra travamento. A duração de cada trecho
	# depende só dos quadros gravados, nunca do tempo gasto na projeção.
	var deadline := Time.get_ticks_msec()+60_000
	while Time.get_ticks_msec()<deadline:
		lab.tick(0.)
		if lab.cut_ready and lab._volume_task<0 and lab._pair_task<0: return true
		if headless: OS.delay_msec(12)
		await frame
	printerr("FAIL tempo esgotado ao preparar o mapa")
	return false


func _finish_lines() -> void:
	# Na filmagem, um comando pode mudar a cada quadro. Esperar aqui
	# pelo grupo deste instante sem avançar o relógio, nem reduzir a
	# velocidade do jogo interativo. A montagem só troca entre tomadas.
	var stage := lab.stage
	var paths := stage.trails
	if paths._task<0: return
	paths._apply()
	paths.sync(lab.bench,0.,stage.view>=4,stage._pixel)
	if lab.panel.group==6 and not lab.cut: lab._probe_sample()


func clip(label: String, seconds: float, animate := Callable()) -> void:
	var frames := roundi(seconds*FPS)
	print("TAKE ",count," ",label)
	if lab:
		if animate.is_valid(): animate.call(0.)
		var deadline := Time.get_ticks_msec()+15_000
		while true:
			lab.tick(0.)
			await frame
			if lab.stage.trails._task<0 and (not lab.scan or lab.scan_done): break
			if Time.get_ticks_msec()>=deadline:
				printerr("FAIL tempo esgotado ao preparar ",label)
				failed = true
				return
			if headless: OS.delay_msec(1)
	for i in frames:
		if animate.is_valid(): animate.call(smoothstep(0.,1.,float(i)/(frames-1)))
		if lab:
			for j in 4: lab.physics(1./120.)
			lab.tick(1./FPS)
			_finish_lines()
		elif app.menu.screen=="review":
			app._process(1./FPS)
		# A simulação e a interface recebem todos os quadros. Sem imagem
		# basta devolver o controle à árvore a cada oito para drenar tarefas.
		if not headless or i%8==0: await frame
		if not headless:
			var img := root.get_texture().get_image()
			if img.save_jpg(out.path_join("%05d.jpg" % count),.97)!=OK:
				failed = true
				return
		count += 1
