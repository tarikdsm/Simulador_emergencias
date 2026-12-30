# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Valida carta, instrumentos e o isolamento entre apresentação e simulação a 120 Hz.

const Region = preload("res://world/region.gd")
const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Settings = preload("res://play/settings.gd")
const Commands = preload("res://play/commands.gd")
const Hud = preload("res://ui/hud.gd")
const Chart = preload("res://ui/hud_chart.gd")
const DT := 1. / 120.

var _failures := 0
var _total := 0
var _pilot := Pilot.new()
var _prefs := Settings.new()
var _hud := Hud.new()
var _sortie := Sortie.new(Region.new())


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_total += 1
	if not ok:
		printerr(message)
		_failures += 1


func _run() -> void:
	_prefs.write_enabled = false
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_navigation()
	_displays()
	_trajectory()
	_crash_tip()
	_shortcuts()
	_isolation()
	print("HUD    %d verificações    %d falhas" % [_total, _failures])
	quit(1 if _failures else 0)


func _navigation() -> void:
	for i in 8:
		var direction := Vector2.UP.rotated(i * TAU / 8.)
		_check(Chart.course(direction) == 45 * i, "Rumo incorreto em %s" % direction)
	_check(Chart.threshold(Vector2(0,4400), 0) == Vector2(0,600), "Cabeceira 36")
	_check(Chart.threshold(Vector2(0,-4400), 0) == Vector2(0,-600), "Cabeceira 18")
	_check(Chart.on_strip(Vector2(-3650,1955), 1), "Saída pela pista de terra")
	_check(Chart.on_strip(Vector2(2120,57), 2), "Saída pela pista de grama")
	_check(not Chart.on_strip(Vector2(20,0), 0), "Fora do asfalto")
	_check(Chart.bounds_for(Vector2.ZERO) == Chart.bounds_for(Vector2(-1510,-3260)),
			"Mudança de escala no circuito")
	for x in range(-16384,16385,2048):
		for z in range(-16384,16385,2048):
			var here := Vector2(x, z)
			var bounds := Chart.bounds_for(here)
			var inner := bounds.grow(-30. * bounds.size.x / Chart.EXTENT.x)
			_check(inner.has_point(here), "Avião cortado em %s" % here)
			for i in Chart.CENTERS.size():
				_check(inner.has_point(Chart.threshold(here, i)), "Cabeceira cortada em %s" % here)


func _displays() -> void:
	_sortie.begin(4)
	var f := _sortie.f
	_pilot.reset(f)
	_check(_hud.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD toma o foco")
	_hud.refresh(_sortie, _pilot, _prefs, true, &"", 0, "")
	_check(not _hud._outside and not _hud._chart.visible, "Cabine obstruída")
	_prefs.hud = false
	_hud.refresh(_sortie, _pilot, _prefs, false, &"", 0, "")
	_check(not _hud._outside, "HUD não respeita configuração")
	_hud.refresh(_sortie, _pilot, _prefs, true, &"map", 0, "")
	_check(_hud._chart.visible and not _hud._outside, "Mapa na cabine sem HUD")
	var texture := _hud._chart._elevation
	_check(texture != null, "Carta sem textura")
	_prefs.hud = true
	f.ias_kt = 68.
	f.cas_kt = 98.
	f.agl_m = 304.8
	f.heading_deg = 359.9
	f.flap_target = 30.
	f.flaps = 5.
	_hud.refresh(_sortie, _pilot, _prefs, false, &"", 0, "")
	_check(_hud._outside and not _hud._chart.visible, "Vista externa obstruída")
	_check(_hud._readings.x == 68 and _hud._readings.y == 1000, "IAS ou AGL divergente")
	_check(_hud._readings.w == 0, "Rumo não normalizado")
	_check(_hud._flaps == 5, "Indicador adiantado em relação aos flaps")
	_sortie.begin(0)
	_pilot.reset(f)
	_pilot.command.throttle = 1.
	for i in 240:
		_sortie.step(DT, _pilot.command)
	_sortie.trigger(&"engine")
	for i in 180:
		_sortie.step(DT, _pilot.command)
	_hud.refresh(_sortie, _pilot, _prefs, false, &"map", 0, "")
	_check(_hud._lever == 100 and _hud._readings.z == 0, "Pane não aparece na potência")
	_check(texture == _hud._chart._elevation, "Textura recriada ao reabrir a carta")


func _trajectory() -> void:
	_sortie.begin(4)
	var f := _sortie.f
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 52.
	camera.position = Vector3(250.,350.,2500.)
	f.basis = Basis.IDENTITY
	f.velocity = Vector3(3.,-4.,-40.)
	f.cg_local = Vector3.BACK
	f.omega = Vector3(-1.,1.,0.)
	var update := func() -> void: _hud.refresh(_sortie,_pilot,_prefs,false,&"",0,"",camera)
	update.call()
	_check(_prefs.hud_mode()==1 and not _hud._trajectory,"HUD essencial por padrão")
	_prefs.set_hud_mode(2)
	update.call()
	var mark := _hud._path_mark
	_check(_hud._trajectory and _hud._motion==Vector2i(402,-30),"Velocidade horizontal e vertical do CG")
	_check(_hud._nose_mark.distance_to(_hud.size*.5)<.1,"Projeção do nariz")
	_check(mark.x>_hud._nose_mark.x and mark.y>_hud._nose_mark.y,"Deriva para a direita e descida")
	_check(camera.project_ray_normal(mark).distance_to(f.cg_velocity().normalized())<1.e-5,"Raio na direção da velocidade")
	f.wind = Vector3(-19.,5.,33.)
	camera.position += Vector3(14.,-.5,7.)
	update.call()
	_check(_hud._path_mark.distance_to(mark)<.01,"A trajetória independe da posição do olho e da velocidade do ar")
	for overlay in [&"map",&"help",&"faults",&"systems"]:
		_hud.refresh(_sortie,_pilot,_prefs,false,overlay,0,"",camera)
		_check(not _hud._trajectory and not _hud._path_mark.is_finite(),"Painel sem marcadores")
	_hud.refresh(_sortie,_pilot,_prefs,true,&"",0,"",camera)
	_check(not _hud._trajectory and not _hud._outside,"Cabine sem marcadores")
	_prefs.hud = false
	update.call()
	_check(not _hud._trajectory and _prefs.trajectory,"Ocultar preserva o modo escolhido")
	_prefs.hud = true
	camera.rotation.y = PI
	update.call()
	_check(not _hud._path_mark.is_finite() and not _hud._nose_mark.is_finite(),"Símbolos atrás da câmera")
	camera.rotation.y = 0.
	f.cg_local = Vector3.ZERO
	f.velocity = Vector3(40.,0.,-1.)
	update.call()
	_check(not _hud._path_mark.is_finite() and _hud._nose_mark.is_finite(),"Trajetória fora da tela")
	f.velocity = Vector3.DOWN*30.
	update.call()
	_check(_hud._trajectory and _hud._motion==Vector2i(0,-300),"Queda vertical mantém a velocidade de descida")
	f.velocity = Vector3.FORWARD*4.
	update.call()
	_check(not _hud._trajectory,"Baixa velocidade")
	f.velocity = Vector3.FORWARD*45.
	for condition in ["on_ground","in_water","crashed","impact"]:
		var before = f.get(condition)
		f.set(condition,.7 if condition=="impact" else true)
		update.call()
		_check(not _hud._trajectory and not _hud._nose_mark.is_finite(),"Suprimir na condição "+condition)
		f.set(condition,before)
	_prefs.set_hud_mode(1)
	camera.free()


func _crash_tip() -> void:
	for pad in [false,true]:
		_sortie.begin(1)
		_prefs.hud = true
		_pilot.prefer_pad = pad
		_hud.refresh(_sortie,_pilot,_prefs,false,&"",0,"")
		_check(_hud._toast=="","Sem dica de acidente durante o voo")
		_sortie.f.crashed = true
		_hud.refresh(_sortie,_pilot,_prefs,false,&"",0,"Aviso do piloto")
		_check(_hud._toast=="Aviso do piloto","O aviso do piloto tem prioridade")
		_hud.refresh(_sortie,_pilot,_prefs,false,&"help",0,"")
		_check(_hud._toast=="","Uma só dica na ajuda")
		_hud.refresh(_sortie,_pilot,_prefs,false,&"",0,"")
		var tip := _hud._toast
		_check(("Options" in tip and "Touchpad" in tip) if pad else ("Esc" in tip and "use P" in tip),"Rota para o relatório")
		_check(_hud._text_width(tip,22)<=932.,"Dica na faixa existente")
		var lines := Hud.REGULAR.get_multiline_string_size(tip,HORIZONTAL_ALIGNMENT_LEFT,Hud.HELP_SIZE.x-48.,23)
		_check(lines.y<=3*Hud.REGULAR.get_height(23),"Dica na área de ajuda")
		if pad:
			_prefs.hud = false
			_hud.refresh(_sortie,_pilot,_prefs,false,&"",0,"")
			_check(_hud._toast=="","HUD desligada")
			_prefs.hud = true
		else: _sortie.elapsed += 5.
		_hud.refresh(_sortie,_pilot,_prefs,false,&"",0,"")
		_check(_hud._toast=="","Dica recolhida sem repetição")
	_pilot.prefer_pad = false


func _isolation() -> void:
	var reference := Sortie.new(Region.new())
	var overlays := [&"", &"map", &"help", &"systems", &"faults"]
	var camera := Camera3D.new()
	root.add_child(camera)
	_prefs.set_hud_mode(2)
	_sortie.begin(7)
	reference.begin(7)
	_pilot.reset(reference.f)
	var command := _pilot.command.duplicate()
	for i in 960:
		reference.step(DT, command)
		_sortie.step(DT, _pilot.command)
		if i % 4 == 0:
			_hud.refresh(_sortie, _pilot, _prefs, i % 8 == 0, overlays[i % 5], i % 15, "",camera)
	camera.free()
	_check(_pilot.command == command, "Os comandos do piloto mudaram")
	_check(_sortie.f.position == reference.f.position and _sortie.f.basis == reference.f.basis,
			"Trajetórias divergentes com HUD ativo")
	_check(_sortie.f.velocity == reference.f.velocity and _sortie.f.omega == reference.f.omega,
			"Velocidade ou rotação divergente")
	_check(_sortie.f.failures.has(&"pitot") and _sortie.events == reference.events,
			"Pane não ocorreu no mesmo instante")
	_check(_sortie.elapsed == reference.elapsed and not _sortie.pause_clock, "Relógio interrompido")


func _shortcuts() -> void:
	var app := {"pilot":_pilot, "sortie":_sortie, "cfg":_prefs}
	for gamepad in [false, true]:
		var controls := Commands.new()
		_sortie.begin(0)
		_pilot.reset(_sortie.f)
		_pilot.prefer_pad = gamepad
		_prefs.set_hud_mode(2)
		var keys := [KEY_H, KEY_H, KEY_TAB, KEY_TAB, KEY_F1, KEY_F1, KEY_L, KEY_I, KEY_B, KEY_L, KEY_I]
		var buttons := [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_LEFT_STICK,
				JOY_BUTTON_BACK, JOY_BUTTON_BACK, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_TOUCHPAD,
				JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
				JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP]
		var expected := [&"", &"", &"map", &"", &"help", &"", &"systems", &"systems", &"faults", &"faults", &""]
		for i in expected.size():
			if gamepad:
				var button := InputEventJoypadButton.new()
				button.button_index = buttons[i]
				button.pressed = true
				controls.handle(button, app)
			else:
				var key := InputEventKey.new()
				key.keycode = keys[i]
				key.pressed = true
				controls.handle(key, app)
			_hud.refresh(_sortie, _pilot, _prefs, false, controls.overlay, controls.fault, controls.toast)
			_check(_hud._overlay == expected[i], "Sobreposição incorreta no comando %d" % i)
			if i<2:
				_check(_prefs.trajectory and _prefs.hud==(i==1),"H e L3 preservam a opção de trajetória")
		_check(_pilot.command.pump, "A seleção da bomba não respondeu")
		_check(_sortie.f.failures.has(&"partial"), "O seletor aplicou outra pane")
		_check(_hud._toast == Sortie.NAMES[&"partial"], "Confirmação da pane incorreta")
		_sortie.begin(1)
		controls.act(&"failures", app)
		_check(controls.overlay == &"" and _sortie.events.is_empty(), "Painel de panes em missão")
		_prefs.set_hud_mode(1)
