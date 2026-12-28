# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Comandos reais, sons conectados ao mixer, evento de dano e inspeção.

const Main := preload("res://main.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const DT := 1./120.
var g: Main
var checks := 0
var failures := 0


func _initialize() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()


func check(value: bool, reason: String) -> void:
	checks += 1
	if not value:
		printerr("FAIL ",reason)
		failures += 1


func _step(n: int,frame := 2) -> void:
	for i in n:
		g._physics_process(DT)
		if (i+1)%frame==0: g._process(DT*frame)


func _run() -> void:
	var buses := AudioServer.bus_count
	g = Main.new()
	g.pilot = Pad.new()
	root.add_child(g)
	g.set_process_input(false)
	g.set_physics_process(false)
	g.set_process(false)
	g.cfg.start_cockpit = true
	g.depart(g.sortie.METEOR)
	var s := g.sortie
	var f := s.f
	var stone := s.meteor
	var a := g.sound.wing
	g.sound.volume = .73
	check(AudioServer.bus_count==buses+2 and a.shear.bus==a.edge.bus,"asa em canal espacial")
	check(a.jolt.bus==&"Master" and a.edge.bus!=a.jolt.bus,"choque na estrutura central")
	check(g.sound.engine.bus not in [a.edge.bus, a.jolt.bus],"motor separado da asa e do choque")
	check(AudioServer.get_bus_index(g.sound.engine.bus)>0 and AudioServer.get_bus_index(a.edge.bus)>0,"canais disponíveis")
	_step(598,6)
	check(not a._whoosh and not a._impact and not a.edge.playing,"sem antecipação")
	_step(36)
	check(a._whoosh and a.flyby.playing and not a._impact,"passagem antes do impacto")
	check(a.pan.pan<-.5 and a.filter.cutoff_hz<4000.,"cabine à esquerda")
	await create_timer(.035).timeout
	_step(12)
	check(f.perforation.w>.24 and a.shear.playing and a.jolt.playing,"impacto sincronizado")
	check(g.camera.shake>.5 and not g.sound.impact.playing,"vibração sem duplo som")
	check(a._impact and a.buffet.playing and a.edge.playing,"escoamento")
	check(a.shear.volume_db<a.jolt.volume_db,"estrutura predomina na cabine")
	var attack := a.jolt.pitch_scale
	var cabin := a.buffet.volume_db
	await create_timer(.055).timeout
	g.pause_game()
	g._process(.1)
	check(a.shear.stream_paused and a.jolt.stream_paused,"pausa")
	g.resume()
	g.camera.reset(false)
	_step(32,4)
	check(not a.shear.stream_paused and a.filter.cutoff_hz>12000.,"ar livre")
	check(a.buffet.volume_db>cabin and a.pan.pan<0.,"vento na asa esquerda")
	_step(314,4)
	var old := f.position
	var when := stone.collision_s
	g.pause_game()
	g.review.open(g)
	var key := InputEventJoypadButton.new()
	key.button_index = JOY_BUTTON_LEFT_STICK
	key.pressed = true
	g.review.handle(key,g)
	check(g.review.inspecting and g.recorder.playing and g.recorder.rate==0,"L3 em câmera lenta")
	check(f.time_s<when and not a.jolt.playing and not a._impact,"rearmar impacto")
	var passage_view := g.review.penetration
	check(passage_view.entry_s<passage_view.middle_s and passage_view.middle_s<passage_view.exit_s,"ordem das chapas")
	check(passage_view.layers.x>.001 and passage_view.layers.x<.0026,"tempo entre chapas")
	print("CROSSING entry=%.7f middle=%.7f exit=%.7f delay_ms=%.4f ratio=%.4f" %
		[passage_view.entry_s,passage_view.middle_s,passage_view.exit_s,passage_view.layers.x*1000.,passage_view.layers.y])
	var partial := 0
	var prior := -1.
	var slowest := .25
	var steps := 0
	var passage := -1
	var strike := -1
	while g.recorder.tick<=g.review.impact_tick+2 and steps<170:
		g._process(1./30.)
		if a._whoosh and passage<0: passage = steps
		if a._impact and strike<0: strike = steps
		if passage_view.opening():
			var cut := g.plane._damage._puncture
			check(cut._active and cut._last_age>prior and is_equal_approx(cut._last_age,passage_view.age),"avanço fracionário")
			prior = cut._last_age
			if passage_view.age<passage_view.layers.x: partial += 1
		slowest = minf(g.review.effective_rate,slowest)
		steps+=1
	check(partial>=1 and partial<=4,"abertura de entrada antes da saída")
	check(g.plane.parts.blades.visible,"pás na passagem em câmera lenta")
	check(passage>=0 and strike-passage>=6 and strike-passage<=9,"som e pedra sincronizados durante a rampa")
	check(slowest<=.026 and steps>90 and steps<165,"rampa de tempo no impacto")
	check(when==stone.collision_s and a.shear.playing and a.jolt.pitch_scale<attack,"novo choque em 0,25×")
	var center := f.position+f.basis*stone.hole_centre
	var delta := center-g.camera.position
	check(delta.length()<3.1 and delta.normalized().dot(-g.camera.basis.z)>.98,"enquadramento da asa")
	await create_timer(.05).timeout
	g.review.handle(key,g)
	check(g.review.underside and g.recorder.playing and g.recorder.tick<g.review.impact_tick,"L3 alterna para o intradorso")
	g.review._jump(g,g.review.impact_tick+5)
	g._process(1./60.)
	delta = g.camera.position-(f.position+f.basis*stone.hole_centre)
	check(delta.length()<2.9 and delta.dot(f.basis.y)<-.6,"câmera por baixo")
	g.review.handle(key,g)
	check(not g.review.underside and g.review.inspecting,"L3 volta a olhar de cima")
	g.review._jump(g,g.recorder.end-41)
	g.recorder.playing = true
	g._process(.1)
	check(a.edge.playing and not a.shear.playing and not a.jolt.playing,"saltar para depois do evento")
	g.review._action(g,5)
	check(not g.review.inspecting and not g.camera.cockpit and g.camera.fov>45.,"voltar à câmera externa")
	g.review._action(g,7)
	check(old==f.position and g.menu.screen=="pause","retorno sem alterar o voo")
	g.resume()
	g.sound.volume = 0.
	_step(55,5)
	for ch in [a.jolt,a.shear,a.edge,a.buffet,a.hail,a.flyby]: check(not ch.playing,"silenciar")
	g.depart(0)
	g.controls.act(&"failures",g)
	g.controls.fault = s.FAULTS.find(&"meteor")
	g.controls.act(&"engage",g)
	g.controls.act(&"failures",g)
	g.controls.act(&"engage",g)
	check(g.recorder._events[0].size()==1 and g.controls.toast.contains("indisponível"),"duplicata manual")
	g.home()
	check(not a.buffet.playing and not a._impact and not a._whoosh,"limpar")
	g.queue_free()
	await create_timer(.22).timeout
	check(AudioServer.bus_count==buses,"liberação do barramento")
	print("METEOR_SOUND checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))
