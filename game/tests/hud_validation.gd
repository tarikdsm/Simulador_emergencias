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


func _isolation() -> void:
	var reference := Sortie.new(Region.new())
	var overlays := [&"", &"map", &"help", &"systems", &"faults"]
	_sortie.begin(7)
	reference.begin(7)
	_pilot.reset(reference.f)
	var command := _pilot.command.duplicate()
	for i in 960:
		reference.step(DT, command)
		_sortie.step(DT, _pilot.command)
		if i % 4 == 0:
			_hud.refresh(_sortie, _pilot, _prefs, i % 8 == 0, overlays[i % 5], i % 15, "")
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
		var keys := [KEY_TAB, KEY_TAB, KEY_F1, KEY_F1, KEY_L, KEY_I, KEY_B, KEY_L, KEY_I]
		var buttons := [JOY_BUTTON_BACK, JOY_BUTTON_BACK, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_TOUCHPAD,
				JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
				JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP]
		var expected := [&"map", &"", &"help", &"", &"systems", &"systems", &"faults", &"faults", &""]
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
		_check(_pilot.command.pump, "A seleção da bomba não respondeu")
		_check(_sortie.f.failures.has(&"partial"), "O seletor aplicou outra pane")
		_check(_hud._toast == Sortie.NAMES[&"partial"], "Confirmação da pane incorreta")
		_sortie.begin(1)
		controls.act(&"failures", app)
		_check(controls.overlay == &"" and _sortie.events.is_empty(), "Painel de panes em missão")
