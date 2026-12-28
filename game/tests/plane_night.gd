# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Iluminação do PT-SDV. Sem janela valida o estado. Com Vulkan grava PNG.

const Region := preload("res://world/region.gd")
const Landscape := preload("res://world/landscape.gd")
const Scenery := preload("res://world/scenery.gd")
const Forest := preload("res://world/forest.gd")
const Flight := preload("res://sim/flight.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const View := preload("res://play/view.gd")
const Samples := preload("res://bench/samples.gd")
const OUTPUT := "res://../tools/aircraft/preview/"
const VIEWS := ["day","day_panel","runway","panel","lower","off","dark","battery","final",
	"turn","taxi","broadside","rear","burst","short","storm","storm_panel","restored"]

var env := Region.new()
var f := Flight.new(env)
var a := Trainer.new()
var failures := PackedStringArray()
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(a)
	a.environment = env
	_checks()
	if DisplayServer.get_name() != "headless":
		await _capture(OS.get_cmdline_user_args())
	for msg in failures:
		push_error(msg)
	print("Luzes PT-SDV | %d verificações | %d erros" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)


func _checks() -> void:
	var n := a._night
	f.reset(Vector3(0.,0.,515.))
	a.global_transform = Transform3D(f.basis,f.position)
	var mass := f.mass
	var angle := f.prop_angle
	var eye := a.eye()
	for mode in [0,1,2,3,4]:
		env.select_sky(mode)
		a.sync(f,0.,true)
		_day("Céu %d" % mode)
	a.environment = preload("res://tests/sim_env.gd").new()
	a.sync(f,0.,true)
	_day("Ambiente de bancada")
	a.environment = null
	a.sync(f,0.,false)
	_day("Sem região")
	a.environment = env
	env.select_sky(5)
	f.time_s = .025
	a.sync(f,0.,true)
	_check(n.enabled and n.power == 1. and not a._headlight.visible,"Seleção da noite")
	_check(n._landing.visible and n._taxi.visible,"Dois fachos ativos na pista")
	_check(n._landing.spot_range > n._taxi.spot_range,"Alcance do farol de pouso")
	_check(n._landing.spot_angle < n._taxi.spot_angle,"Abertura do farol de pouso")
	_check(n._landing.basis.z.y > 0. and n._taxi.basis.z.y > 0.,"Fachos apontam para baixo")
	_check(n._landing.basis.z.x < 0. and n._taxi.basis.z.x < 0.,"Fachos convergem ao eixo")
	_check(n._port.node.visible and n._starboard.node.visible,"Luzes de navegação")
	_check(n._beacon.node.visible and n._rear.node.visible,"Deriva e cone de cauda")
	_check(n._cards.size() == 5,"Conjuntos de escalas e inscrições")
	for key in n._cards:
		var card: StandardMaterial3D = n._cards[key][0]
		_check(card != n._cards[key][1], "Material por aeronave " + key)
		_check(card.emission_enabled and card.emission_energy_multiplier > 0., "Luz interna " + key)
	for lamp in n._cabin:
		_check(lamp.visible and lamp.light_energy > 0.,"Iluminação indireta")
		_check(lamp.light_cull_mask & a.parts.Windows.layers == 0,"Luz refletindo no para-brisa")
		_check(lamp.light_cull_mask & a.parts.throttle.layers != 0,"Manete sem luz de cabine")
	var flash := n._port.pool.light_energy
	f.time_s = .12
	a.sync(f,0.,false)
	_check(n._port.pool.light_energy < flash * .25,"Pausa do pulso duplo")
	_check(n._port.pool.light_color.r > n._port.pool.light_color.g,"Vermelho a bombordo")
	_check(n._starboard.pool.light_color.g > n._starboard.pool.light_color.r,"Verde a boreste")
	f.time_s = .159
	a.sync(f,0.,false)
	_check(n._port.pool.light_energy == flash,"Segundo pulso")
	f.time_s -= .134
	a.sync(f,0.,false)
	_check(n._port.pool.light_energy == flash,"Retorno no relógio de replay")
	f.flex.wing_l[4] = Vector4(.01,.085,.031,.034)
	f.flex.wing_l[2] = Vector4(0.,.061,.01,0.)
	f.flex.wing_l[3] = f.flex.wing_l[2]
	a.sync(f,0.,false)
	_check(n._port.node.position.y > n._port.rest.y + .06,"Luz de ponta acompanha a asa")
	_check(n._landing.position.y > .92 and n._taxi.position.y > .92,"Fachos acompanham a asa")
	env.weather = 2
	f.agl_m = 350.
	a.sync(f,0.,false)
	_check(n.enabled and not n._landing.visible and not n._taxi.visible,"Tempestade noturna em altitude")
	_check(n._reflector.node.visible,"Lentes dos faróis em altitude")
	f.agl_m = 1.25

	var last := n._landing.light_energy
	for voltage in [24.6,21.,0.]:
		f.volts = voltage
		a.sync(f,0.,true)
		_check(n._landing.light_energy < last,"Redução de intensidade com a tensão")
		last = n._landing.light_energy
	_check(not n._landing.visible and not n._taxi.visible,"Faróis sem tensão")
	_check(a._screen.albedo_color == Color.BLACK,"Visores sem tensão")
	for card in n._cards.values():
		_check(card[0].emission_energy_multiplier == 0.,"Retroiluminação sem tensão")
	for lamp in n._cabin:
		_check(not lamp.visible,"Luz indireta sem tensão")
	for lamp in [n._beacon,n._port,n._starboard,n._rear,n._reflector]:
		_check(not lamp.node.visible,"Luz externa sem tensão")
	for group in a._lamps.values():
		for m in group.values():
			_check(m.get_shader_parameter(&"glow") == 0.,"Lente sem tensão")
	_check(f.mass == mass and f.prop_angle == angle,"Estado físico independente da iluminação")
	_check(a.eye() == eye,"Posição da câmera")
	f.volts = 28.
	f.strike(&"wing_l",a.global_transform * Vector3(-3.7,.9,-.55),1.,&"tree")
	a.sync(f,0.,false)
	_check(f.detached.wing_l and not n._landing.visible and not n._taxi.visible,"Perda dos faróis")
	_check(not n._port.node.visible and n._starboard.node.visible,"Perda só da luz esquerda")
	f.strike(&"tail",a.global_transform * Vector3(0.,1.39,5.34),1.,&"tree")
	f.strike(&"wing_r",a.global_transform * Vector3(4.,.9,-.55),1.,&"tree")
	a.sync(f,0.,false)
	_check(not n._starboard.node.visible and not n._rear.node.visible and not n._beacon.node.visible,
			"Perda da cauda e asa direita")
	f.reset(Vector3(0.,0.,515.))
	a.reset()
	a.sync(f,0.,false)
	_check(n._port.node.visible and n._landing.visible and n._beacon.node.visible,"Reinício à noite")
	# Start close to depletion, then let the 120 Hz simulation control bus voltage.
	f.fail(&"alternator")
	f.battery = .00055
	f.step(1./120.,{})
	a.sync(f,1./120.,true)
	_check(f.volts > 0. and n.power > 0. and n._landing.visible,"Alimentação pela bateria")
	for i in 30:
		f.step(1./120.,{})
	a.sync(f,.25,true)
	_check(f.volts == 0. and n.power == 0. and not n._landing.visible,"Bateria esgotada")
	_check(a._screen.albedo_color == Color.BLACK and f.engine_running,"Motor independente da bateria")
	f.reset(Vector3(0.,0.,515.))
	env.select_sky(0)
	a.sync(f,0.,false)
	_day("Retorno ao dia sem reinício")


func _day(label: String) -> void:
	var n := a._night
	_check(not n.enabled and a._headlight.visible,label + " farol diurno")
	_check(not n._landing.visible and not n._taxi.visible,label + " fachos noturnos")
	_check(not n._port.node.visible and not n._beacon.node.visible,label + " halos")
	_check(a._screen.albedo_color == Color.WHITE,label + " tela")
	for card in n._cards.values():
		_check(card[0].emission == card[1].emission,label + " cor diurna")
		_check(card[0].emission_energy_multiplier == card[1].emission_energy_multiplier,
				label + " intensidade diurna")


func _capture(args: PackedStringArray) -> void:
	var dir := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(dir)
	root.msaa_3d = Viewport.MSAA_2X
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	var camera := View.new()
	var terrain := Landscape.new()
	var scenery: Scenery
	var trees: Forest
	var full := "--quick" not in args
	root.add_child(camera)
	root.add_child(terrain)
	terrain.build(env)
	if full:
		scenery = Scenery.new()
		trees = Forest.new()
		root.add_child(scenery)
		root.add_child(trees)
		scenery.build(env,terrain.terrain_material.get_shader_parameter("elevation"),trees)
		trees.sun = terrain.sun
		trees.build(env)
	var all := true
	for id in VIEWS:
		if id in args:
			all = false
	var prefix := "night_"
	for id in VIEWS:
		if not all and id not in args:
			continue
		env.select_sky(0 if id in ["day","day_panel","restored"] else 5)
		if id in ["storm","storm_panel"]:
			env.weather = 2
		terrain.set_weather(env.weather,env.daylight)
		f.reset(Vector3(0.,0.,515.))
		if id in ["final","turn","storm"]:
			f.reset(Vector3(0.,env.ground(0.,4400.)+400.,4400.),70.)
		if id == "short":
			f.reset(Vector3(0.,6.8,662.),65.,0.,400.,20)
		if id in ["off","dark"]:
			f.battery = 0.
			f.volts = 0.
		if id == "battery":
			f.volts = 21.
			f.battery = .217
		if id == "turn":
			f.bank_deg = -24.
			f.basis *= Basis(Vector3.BACK, .419)
		f.time_s = .03 if id == "burst" else 1.408
		env.clock = f.time_s
		a.global_transform = Transform3D(f.basis,f.position)
		var cabin: bool = id not in ["taxi","broadside","rear","burst"]
		a.reset()
		a.sync(f,1./60.,cabin)
		camera.reset(cabin)
		camera.follow(f,a,env,0.)
		match id:
			"panel","day_panel","off","battery","storm_panel":
				_aim(camera,Vector3(-.04,.237,.098),Vector3(0.,.025,-.69),46.)
			"lower":
				_aim(camera,Vector3(-.146,.418,.04),Vector3(-.032,-.061,-.598),61.)
			"taxi":
				_aim(camera,Vector3(-6.34,2.28,-10.7),Vector3(0.,.04,.42),35.)
			"broadside":
				_aim(camera,Vector3(-2.5,.345,-1.08),Vector3(-.143,.15,-.049),32.)
			"rear","burst":
				_aim(camera,Vector3(1.42,3.47,13.1),Vector3(0.,.12,-2.48),37.)
		for tick in 14:
			terrain.update_view(camera.position,1)
			if full:
				scenery.update_view(camera.position,1)
				scenery.approach.observe(a.global_transform * Trainer.EYE)
				trees.update_view(camera.position,1)
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.save_png(dir.path_join(prefix+id+".png")) == OK, "PNG " + id)
		print(prefix,id," ",image.get_size())
		if "--perf" in args and id in ["runway","burst"]:
			await _measure(id,cabin)


func _aim(camera: Camera3D, eye: Vector3, aim: Vector3, lens: float) -> void:
	camera.position = a.global_transform * eye
	camera.look_at(a.global_transform * aim)
	camera.fov = lens


func _measure(id: String, cabin: bool) -> void:
	# Fixed night sky, runway lights and pose. Only switch the aircraft
	# lighting between the pre-existing day setup and its night setup.
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp,true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var pair := [Samples.new(),Samples.new()]
	for mode in [0,1,1,0]:
		a.environment = env if mode else null
		a.sync(f,0.,cabin)
		for i in 18:
			await process_frame
		var last := Time.get_ticks_usec()
		for i in 64:
			await process_frame
			var now := Time.get_ticks_usec()
			pair[mode].sample_viewport(vp,(now-last)*.001,i/60.)
			last = now
	a.environment = env
	a.sync(f,0.,cabin)
	for mode in 2:
		var m: Samples = pair[mode]
		print("%s | noite no PT-SDV %s | quadro %.3f ms | GPU %.3f ms | CPU %.3f ms | %.0f chamadas" %
				[id,bool(mode),Samples.stats(m.frames).p50,Samples.stats(m.gpu).get("p50",-1.),
				Samples.stats(m.cpu).get("p50",-1.),Samples.stats(m.calls).p50])
