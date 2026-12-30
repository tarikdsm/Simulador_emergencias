# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Exercita o menu e o SubViewport reais. Use -- --test --out=res://../.cache/...
const Main := preload("res://main.gd")
var app: Main
var out := ""
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if "--test" not in args or DisplayServer.get_name()=="headless" or out.is_empty():
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))!=OK:
		quit(3)
		return
	app = Main.new()
	root.add_child(app)
	app.menu.cursor = app.menu.HOME.find("Teste de vento")
	app.menu.queue_redraw()
	await capture("inicio")
	app.menu.accept()
	var lab := app.tunnel
	var b := lab.bench
	var s := lab.stage
	await capture("cruzeiro")
	lab._action("details")
	await capture("detalhes")
	app.pilot.prefer_pad = true
	lab._nav(0,-1)
	await capture("detalhes_controle")
	lab._nav(0,1)
	app.pilot.prefer_pad = false
	lab._action("details")
	lab._action("wide")
	await capture("ampla")
	lab._action("wide")
	lab.open_scan()
	await capture("analise_sem_base")
	lab._action("dismiss")
	lab.select(0)
	lab._tab(2)
	await capture("decolagem")
	lab.select(2)
	lab._action("vector")
	s.reset_view(1)
	await capture("pouso")
	s.reset_view()
	lab.select(4)
	lab._tab(1)
	await capture("cruzado")
	s.vector_mode = 0
	lab.select(5)
	await capture("furo")
	lab._tab(6)
	await capture("sonda")
	lab._action("wide")
	await capture("ampla_sonda")
	lab._action("wide")
	lab._action("slice")
	for i in 180:
		if lab.cut_ready: break
		await RenderingServer.frame_post_draw
	if not lab.cut_ready: failed = true
	await capture("corte")
	lab.cut_metric = 1
	lab._color_cut()
	await capture("vertical")
	lab._open_cut(2)
	for i in 180:
		if lab.cut_ready: break
		await RenderingServer.frame_post_draw
	if not lab.cut_ready: failed = true
	await capture("planta")
	lab._close_cut()
	lab._tab(4)
	s.reset_view(5)
	await capture("avesso")
	s.reset_view(0)
	await capture("asa")
	s.vector_mode = 4
	s.reset_view(3)
	await capture("cargas")
	s.reset_view()
	s.vector_mode = 0
	lab._activate(lab.panel.items[5])
	await capture("analise")
	lab._action("dismiss")
	lab.select(1)
	lab._tab(3)
	lab.panel.thermal = true
	lab._record_series(out)
	lab.message_s = 0.
	b.rupture_line()
	for i in 195: app._physics_process(1./120.)
	lab.panel.rebuild()
	await capture("vazamento")
	lab._action("wide")
	await capture("ampla_motor")
	lab._action("wide")
	lab._record_series(out)
	lab.message_s = 0.
	lab.panel.thermal = false
	b.set_drive(b.SINGLE_JET)
	b.throttle = 1.
	b.equilibrate()
	lab.panel.rebuild()
	s.reset_view()
	s.yaw = .96
	s.pitch = -.21
	s.orbit(Vector2.ZERO)
	await capture("turbojato")
	lab._tab(6)
	lab.panel.probe.place(b,-1)
	lab.panel.rebuild()
	await capture("sonda_motor")
	lab._tab(3)
	s.reset_view()
	b.set_drive(b.TWIN_JET)
	b.throttle_r = .13
	b.throttle = .93
	b.equilibrate()
	lab.panel.rebuild()
	lab._action("flow")
	await capture("turbinas")
	lab._activate(lab.panel.items[-1])
	lab._set_value(4,10.)
	await capture("parametros")
	lab._activate(lab.panel.items[-1])
	lab._activate(lab.panel.items[-2])
	lab._set_value(2,.58)
	lab._set_value(4,15.)
	await capture("posicao")
	lab._activate(lab.panel.items[-1])
	lab._action("flow")
	lab._action("flow")
	s.model.make_canopy()
	lab._install(true)
	lab.message_s = 0.
	await capture("paraquedas")
	lab._glider()
	if lab.panel.kind==3:
		lab.message_s = 0.
		lab._set_value(0,80.)
		lab._set_value(1,25.)
		lab._set_value(2,45.)
		lab._set_value(3,25.)
		s.yaw = -.66
		s.pitch = .36
		s.orbit(Vector2.ZERO)
		await capture("planador")
		s.vector_mode = 4
		s.reset_view(3)
		await capture("cargas_planador")
		s.vector_mode = 1
		s.yaw = -.66
		s.pitch = .36
		s.orbit(Vector2.ZERO)
		lab._tab(5)
		lab._activate({"id":&"dimensions"})
		await capture("referencias")
	else: failed = true
	if lab.import_glb("res://art/plane/visitante.glb"):
		lab.message_s = 0.
		await capture("glb")
		lab._activate(lab.panel.items[-1])
		await capture("eixos")
		lab._action("back")
	else: failed = true
	lab.manual = true
	await capture("ajuda")
	lab.close()
	await capture("volta")
	if "--voo" in args:
		app.sortie.free_air = {"h":850.,"g":5.,"p":82000.,"t":287.15}
		app.menu.show_page("free",9)
		await capture("atmosfera")
		app.sortie.free_air = {"h":-500.,"g":25.,"p":12000.,"t":180.}
		app.sortie.origin = 1
		app.menu.queue_redraw()
		await capture("rarefeito")
		app.sortie.origin = 0
		app.sortie.free_air = {}
		app.depart(0)
		await capture("solo")
		app.controls.act(&"camera",app)
		await capture("cabine")
		app.depart(3)
		await capture("voo")
		app.depart(6)
		for i in 645: app._physics_process(1./120.)
		await capture("incendio")
		app.pause_game()
		app.menu.show_page("report")
		await capture("relatorio")
		app.home()
		app.menu.library.open(app.menu,false)
		app.menu.accept()
		app.menu.library.finish(app.menu,true)
		if app.menu.screen!="review" or app.review.impact_tick<1:
			printerr("Exemplo da caixa-preta indisponível")
			quit(4)
			return
		app.review._jump(app,app.review.impact_tick+180)
		app.review._action(app,12)
		await capture("dados")
		app.review._action(app,13)
		await capture("amostra")
		app.tunnel.close()
		app.review._action(app,7)
		app.pilot.prefer_pad = true
		await capture("exemplo")
		for name_ in ["mergulho","fumaca","queda"]:
			app.menu._nav(1,0)
			await capture("lista_"+name_)
			app.menu.accept()
			app.menu.library.finish(app.menu,true)
			if app.menu.screen!="review":
				quit(5)
				return
			await capture(name_)
			if name_=="mergulho":
				app.review._action(app,16)
				if not app.review.study:
					quit(6)
					return
				app.review.study.poll(true)
				if app.review.telemetry.forces.get("phase")!="ready":
					quit(7)
					return
				app.menu.queue_redraw()
				await capture("forcas_mergulho")
				app.review._action(app,15)
			app.review._action(app,7)
	print("TUNNEL_VISUAL ok=",not failed)
	quit(1 if failed else 0)


func capture(tag: String) -> void:
	for i in 16: await RenderingServer.frame_post_draw
	if app.tunnel:
		for i in 120:
			if app.tunnel.stage.trails._task<0: break
			await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.save_png(out.path_join(tag+".png"))!=OK: failed = true
	print(tag," ",img.get_size())
