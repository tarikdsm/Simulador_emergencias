# SPDX-License-Identifier: GPL-3.0-only
extends "res://tests/tunnel_play.gd"
## Abrir o voo distribuído, comparar dois cortes e retornar ao mesmo
## instante, inclusive após salvar numa posição de teste fora do perfil.
const Files := preload("res://play/archive.gd")
var folder := ""
var shots := false


func _shot(label: String) -> void:
	await _render()
	if not shots: return
	for i in 6: await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK,label)


func _run() -> void:
	folder = "res://../.cache/cofre-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
			shots = DisplayServer.get_name()!="headless"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.pilot.pad = PAD
	var menu := app.menu
	menu.library.open(menu,false)
	menu._nav(1,0)
	menu._nav(1,0)
	menu.accept()
	menu.library.finish(menu,true)
	_check(menu.screen=="review" and menu.library.files.demo==Files.Demo.SMOKE,"exemplo de fumaça")
	if menu.screen!="review":
		quit(1)
		return
	var rec := app.recorder
	_key(KEY_T)
	_check(app.review.telemetry.active,"abrir Dados do voo")
	var original_ignition := -1
	for at in [600,601,636,638,1200,36*120]:
		app.review._jump(app,at)
		var source := app.sortie.f
		var checkpoint := rec._frame.capture()
		if source.fire>0. and original_ignition<0: original_ignition = at
		if at==1200: await _shot("origem")
		_tap(JOY_BUTTON_BACK)
		ui = app.tunnel
		_check(ui!=null and ui.from_review and ui.paused,"abrir pelo controle")
		if not ui: break
		ui.slot_folder = folder
		var b := ui.bench
		_check(b.f!=source and b.f.position==Vector3.ZERO and b.f.omega==Vector3.ZERO,"suporte em repouso")
		_check(b.motor_origin_s==source.time_s and b.elapsed==0.,"origem do relógio")
		_check(b.f.ignition_s==source.ignition_s and b.f.exhaust_k==source.exhaust_k and b.f.film_kg==source.film_kg,"histórico térmico")
		_check(b.f.fire==source.fire and b.f.line_flow_lps==source.line_flow_lps and b.f.damage.engine==source.damage.engine,"linha em "+str(at))
		_check(b.carried_line==(source.line_source!=&""),"não antecipar a ruptura")
		var entry := b.snapshot()
		var slot: int = at%3
		_check(ui._save_slot(slot).is_empty(),"gravar instante do voo")
		if at==636:
			_check(b.f.ignition_s>0. and b.f.fire==0.,"antes de inflamar")
			for i in 20:
				b.step(DT)
				if b.f.fire>0.: break
			_check(is_equal_approx(b.flame_s,2.*DT),"primeira chama no mesmo passo da gravação")
			_check(ui._restore_slot(slot)=="" and b.snapshot()==entry,"recuar antes da ignição")
			b.valve = false
			for i in 180: b.step(DT)
			_check(b.f.fire==0. and b.flame_s<0.,"evitar o incêndio com o corte")
		if at==1200:
			_check(b.carried_line and b.flame_s==0. and b.f.fire>0.,"incêndio já em curso")
			ui._tab(3)
			ui._activate({"id":&"thermal"})
			ui.message_s = 0.
			for i in 50: app._process(1./60.)
			await _shot("linha_voo")
			ui._activate({"id":&"valve"})
			_check(not b.valve,"válvula fechada pela interface")
			_key(KEY_SPACE)
			var dry_at := -1
			var damage := 0.
			for i in 1440:
				ui.physics(DT)
				if dry_at<0 and b.f.EngineBay.active_fraction(b.f)==0.:
					dry_at = i+1
					damage = b.f.damage.engine
					_check(b.f.fire>0. and b.f.film_kg==0.,"fumaça sem queima")
					_key(KEY_SPACE)
					await _shot("fumaca_residual")
					if shots:
						_check(not ui.stage._fire.flames.emitting and ui.stage._fire.smoke.emitting and ui.stage._fire.firelight.light_energy==0.,"só fumaça")
					_key(KEY_SPACE)
				if b.extinguished_s>=0.: break
			_check(dry_at==34 and b.f.damage.engine==damage,"avaria cessa ao secar")
			_check(b.f.fire==0. and is_equal_approx(b.extinguished_s,229.*DT) and b.f.line_flow_lps==0.,"fim da dissipação")
			print("CORTE t=10.000 s  chama=",entry.fire,"  filme_kg=",entry.film_kg,"  sem_queima_s=",dry_at*DT,"  dissipacao_s=",b.extinguished_s)
			_key(KEY_SPACE)
			for i in 50: app._process(1./60.)
			await _shot("corte")
		_check(ui._restore_slot(slot)=="" and ui.paused and b.snapshot()==entry,"restaurar no ponto exato")
		_key(KEY_ESCAPE)
		_check(not app.tunnel and menu.screen=="review" and rec.tick==at,"voltar ao instante original")
		_check(rec._frame.capture()==checkpoint,"preservar cofre, piloto e caixa-preta")
		await process_frame
	_check(original_ignition==638,"ignição original")
	app.queue_free()
	await process_frame
	print("TUNNEL_REPLAY checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))
