# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Controle virtual e vento espacial do voo livre. Ver docs/controle-rajadas.md.
const Sortie := preload("res://play/sortie.gd")
const Commands := preload("res://play/commands.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const View := preload("res://play/view.gd")
const DT := 1. / 120.
var checks := 0
var failures := 0


func _init() -> void:
	_route(56., 0)
	_route(56., 2)
	_route(66., 2)
	_route(66., 2, true)
	_camera()
	print("CONTROL_GUST checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _input(pad: Pad, t: float, turn: bool) -> void:
	# Valores brutos de um analógico. A curva e a zona morta ficam em Pilot.
	var stick := Vector2.ZERO
	var ramp := smoothstep(1., 1.4, t)
	if turn:
		if t < 9.5:
			stick = Vector2(.72 * (1. - 2. * smoothstep(5., 5.6, t)), .68) * ramp
	else:
		if t < 6.:
			stick.y = (-.72 + 1.72 * smoothstep(3.3, 3.65, t)) * ramp
		pad.trigger = int(t >= 3.2 and t < 5.6)
	pad.analog = (stick * 127.).round() / 127.


func _route(kt: float, sky: int, turn := false) -> void:
	var s := Sortie.new(Sortie.Region.new())
	s.cases.write_enabled = false
	s.origin = 3 if turn else 1
	s.custom_speed = kt
	s.custom_height = 450.
	s.sky = sky
	s.wind_offset = 12. if turn else 0.
	s.random_failures = false
	s.begin(0)
	var f := s.f
	var pad := Pad.new()
	pad.set_assistance(2)
	pad.reset(f)
	var label := "%d KIAS, tempo %d, curva %s" % [kt, sky, turn]
	var released := 1140 if turn else 720
	var horizontal := INF
	var horizontal_air := 0.
	var descent := 0.
	var peak := -INF
	var error := 0.
	var rate := 0.
	var entries := 0
	var last := -1
	for i in (1860 if turn else 1680):
		if i % 12 == 0:
			_input(pad, float(i) / 120., turn)
		var prior := f.cg_velocity()
		var basis := f.basis
		var elevator := f.elevator
		var was := f.stalled
		s.step(DT, pad.sample(DT))
		# Ao ar livre, sem carga excêntrica ou separação, só a aerodinâmica,
		# a hélice e a gravidade aceleram o centro de massa.
		var v := f.cg_velocity()
		var expected := (basis * f._aero.force / f.mass + Vector3.DOWN * f.gravity) * DT
		error = maxf(error, (v - prior - expected).length())
		rate = maxf(rate, absf(f.elevator - elevator) / DT)
		peak = maxf(peak, rad_to_deg(f._aero.peak_alpha))
		descent = minf(descent, v.y)
		var h := Vector2(v.x, v.z).length()
		if h < horizontal:
			horizontal = h
			var air := v - f.wind
			horizontal_air = Vector2(air.x, air.z).length()
		if f.stalled:
			if not was: entries += 1
			last = i
	print("  %s, mín. H=%.3f, H ar=%.3f m/s, estóis=%d, excesso local=%+.3f°, resíduo=%.8f" %
			[label, horizontal, horizontal_air, entries, peak, error])
	_check(not f.crashed and not f.on_ground and f.failures.is_empty(), label + " sem acidente")
	_check(rate < 2.701 and error < .00001, label + " atuador e fechamento do impulso")
	_check(last < released and not f.stalled, label + " recuperação antes de aliviar")
	if turn:
		_check(horizontal > 12. and horizontal < 15. and horizontal_air > 30., "vento contra a trajetória")
		_check(descent < -4. and descent > -7. and f.velocity.y > 0., "descida e retomada")
	else:
		_check(horizontal > 30., label + " movimento horizontal")
	if sky == 2 and kt == 56.:
		# O assistente não garante que a asa permaneça abaixo da incidência crítica.
		_check(entries in [1, 2] and peak > 0. and peak < 1.5, label + " rajada com manche ao batente")
	else:
		_check(entries == 0 and peak < -.25, label + " margem de incidência")


func _camera() -> void:
	var cam := View.new()
	for hz: int in [30, 60, 120]:
		var dt := 1. / hz
		cam.reset(false)
		for i in roundi(1.2 * hz):
			cam.orbit(Vector2.RIGHT, Vector2.ZERO, 1., dt)
		_check(absf(cam.look.x + 3.072) < .0001, "órbita manual a %d Hz" % hz)
		var held := cam.look
		for i in hz: cam.orbit(Vector2.ZERO, Vector2.ZERO, 1., dt)
		_check(cam.look == held, "espera de retorno a %d Hz" % hz)
		var fastest := 0.
		var start := 0.
		for i in 2 * hz:
			var previous := cam.look
			cam.orbit(Vector2.ZERO, Vector2.ZERO, 1., dt)
			var rate := previous.distance_to(cam.look) / dt
			if i * dt < .38: start = maxf(start, rate)
			fastest = maxf(fastest, rate)
		_check(start < deg_to_rad(90.) and fastest > deg_to_rad(180.), "rampa a %d Hz" % hz)
		_check(fastest <= deg_to_rad(240.1) and cam.look.length() < .01, "retorno a %d Hz" % hz)
		cam.reset(true)
		cam.orbit(Vector2.LEFT, Vector2.ZERO, 1., dt)
		held = cam.look
		for i in 3 * hz: cam.orbit(Vector2.ZERO, Vector2.ZERO, 1., dt)
		_check(cam.look == held, "cabine mantém o olhar a %d Hz" % hz)
	_cancel(cam)
	cam.free()


func _cancel(cam: View) -> void:
	var commands := Commands.new()
	var app := {"pilot":Pad.new(), "sortie":Sortie.new(Sortie.Region.new()), "camera":cam}
	var r3 := InputEventJoypadButton.new()
	r3.button_index = JOY_BUTTON_RIGHT_STICK
	r3.pressed = true
	var key := InputEventKey.new()
	key.keycode = KEY_V
	key.pressed = true
	var dt := 1. / 60.
	for event in [null, r3, key]:
		cam.reset(false)
		for i in 60: cam.orbit(Vector2.RIGHT, Vector2.ZERO, 1., dt)
		for i in 96: cam.orbit(Vector2.ZERO, Vector2.ZERO, 1., dt)
		var mid := cam.look
		_check(mid.x > -2.5 and mid.x < -1., "retorno em curso")
		if event:
			commands.handle(event, app)
			_check(cam.look == Vector2.ZERO, "R3 ou V centraliza imediatamente")
		else:
			cam.orbit(Vector2.RIGHT, Vector2.ZERO, 1., dt)
			_check(absf(cam.look.x - mid.x + 2.56 * dt) < .00001, "analógico interrompe o retorno")
		var target := cam.look
		for i in 60: cam.orbit(Vector2.ZERO, Vector2.ZERO, 1., dt)
		_check(cam.look == target, "sem retorno residual")
