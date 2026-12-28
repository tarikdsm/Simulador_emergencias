# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Exercita encontros completos e reposiciona o replay em instantes exatos.
const Route := preload("res://tests/weather_route.gd").Route

class Inspection extends Route:
	const HazardFX := preload("res://world/hazard_fx.gd")
	const Sortie := preload("res://play/sortie.gd")
	const Pilot := preload("res://play/pilot.gd")
	const Recorder := preload("res://play/recorder.gd")
	var visuals := HazardFX.new()
	var sortie := Sortie.new(region)
	var record := Recorder.new()
	var first_glass := -1
	var first_edge := -1
	var baseline: Material

	func _ready() -> void:
		output = ProjectSettings.globalize_path("res://../.cache/hazards")
		super._ready()

	func _check(condition: bool, label: String) -> void:
		if condition: return
		printerr("FAIL ",label)
		failed = true

	func _record(mission: int, seconds: int) -> void:
		sortie.begin(mission)
		f = sortie.f
		plane.reset()
		var pilot := Pilot.new()
		pilot.reset(f)
		record.begin(sortie,pilot.command)
		var h := region.hazards
		first_edge = -1
		first_glass = -1
		for i in seconds*Recorder.HZ:
			sortie.step(Recorder.DT,pilot.command)
			record.record(pilot.command)
			if h.hail_glass.size() > 0 and first_glass < 0: first_glass = i+1
			if first_edge < 0 and h.hail_point.x < -1.8 and h.hail_point.x > -4. and h.hail_point.z < -.56:
				first_edge = i+1
		print("Missão ",mission,"  Choques ",h.hail_hits,"  Marcas ",h.hail_dents_l.size(),"/",h.hail_dents_r.size(),"/",h.hail_glass.size(),"  Primeiro vidro ",first_glass,"  Bordo ",first_edge)
		record.open()

	func _pose(tick: int, cockpit: bool, daylight := 0, preset := "") -> void:
		record.seek(tick)
		view.reset(cockpit)
		# O salto é instantâneo. A tela de navegação normalmente se atualiza
		# a 10 Hz e ainda mostraria o instante anterior da gravação.
		if cockpit: plane._instruments.reset()
		_frame(f.time_s,daylight)
		get_viewport().use_taa = not cockpit and quality > 0
		var center := region.hazards.microburst_center
		match preset:
			"wing":
				var target := plane.global_transform * Vector3(-3.,.89,-.55)
				view.look_at_from_position(target + f.basis*Vector3(-.44,.68,-2.23),target)
			"span":
				var target := plane.global_transform * Vector3(-3.69,.94,-.13)
				view.look_at_from_position(target + f.basis*Vector3(-.57,2.67,-1.64),target)
			"side":
				view.look_at_from_position(center+Vector3(1750.,197.,1450.),center+Vector3(0.,412.,0.))
			"ground":
				var p := center+Vector3(326.,0.,-451.)
				p.y = region.ground(p.x,p.z)+10.
				view.look_at_from_position(p,center+Vector3(0.,54.,0.))
		if preset != "":
			terrain.update_view(view.position,quality)
			scenery.update_view(view.position,quality)
			forest.update_view(view.position,quality)
		visuals.sync(f,region,view,cockpit,false,.25 if preset=="wing" else 1.)
		fx.update(view,f,region,0.,false,false,visuals.local_rain)

	func _review() -> void:
		add_child(visuals)
		visuals.bind(plane,terrain)
		var args := OS.get_cmdline_user_args()
		baseline = visuals._left._base
		if "--burst-only" not in args: await _hail()
		if "--hail-only" not in args: await _burst()
		visuals.sync(f,region,view,false,true,1.)
		_check(not visuals.visible and not visuals._glass.active and not visuals._left.active
				and visuals.local_rain==0.,"limpar no menu")
		print("HAZARD_VISUALS ", "FAIL" if failed else "PASS")
		get_tree().quit(int(failed))

	func _hail() -> void:
		_record(Sortie.HAIL,42)
		_pose(4*120,false)
		_check(not visuals.visible and not visuals._glass.active,"céu anterior ao granizo")
		await _shot("hail_before")
		_pose(12*120,false)
		_check(visuals._ice.visible and visuals._hail.visible,"campo de gelo")
		await _shot("hail_external")
		_pose(12*120,true)
		await _shot("hail_cockpit")
		if first_glass > 0:
			_pose(first_glass+3,true)
			await _shot("hail_strike")
		_pose(first_edge+2,false,0,"wing")
		_check(visuals._chips.visible,"ricochete a partir do impacto gravado")
		var at_impact := _signature()
		await _shot("hail_chips")
		_pose(41*120,false,0,"wing")
		_check(not visuals._ice.visible and visuals._left.active and visuals._glass.active,"avaria residual")
		await _shot("hail_dents")
		_pose(41*120,true)
		_check(visuals._glass.layer.get_shader_parameter(&"count")==region.hazards.hail_glass.size(),"contagem de fissuras")
		await _shot("hail_glass")
		await _check_glass()
		if "--extra" in OS.get_cmdline_user_args():
			_pose(12*120,true,3)
			await _shot("hail_night")
			region.weather = 2
			_frame(f.time_s,3)
			visuals.sync(f,region,view,true,false,1.)
			fx.update(view,f,region,0.,false,false,visuals.local_rain)
			_check(fx.rain.visible and not visuals._rain.visible and visuals._ice.visible
					and visuals._glass.active,"chuva de fundo sem duplicar gotas")
			await _shot("hail_storm")
			_pose(41*120,false,0,"span")
			f.perforation = Vector4(-4.12,.910195,.11,.25)
			f.perforation_s = f.time_s-1.
			plane.sync(f,0.,false)
			visuals.sync(f,region,view,false,false,1.)
			_check(plane.parts.wing_l.get_active_material(visuals._left._slot)==visuals._left._coating,"mossas e furo simultâneos")
			await _shot("hail_hole")
		_pose(4*120,false)
		_check(not visuals.visible and visuals._glass._base.next_pass==null,"vidro após recuar")
		_check(plane.parts.wing_l.get_active_material(visuals._left._slot)==baseline,"esmalte restaurado")
		_pose(first_edge+2,false,0,"wing")
		_check(at_impact == _signature(),"mesmas mossas, fissuras e posições de ricochete ao voltar")
		record.exit()

	func _signature() -> PackedByteArray:
		var active: int = visuals._chips.material_override.get_shader_parameter(&"count")
		return var_to_bytes([visuals._recent.slice(0,active),visuals._left._saved,visuals._right._saved,
				visuals._glass._saved,visuals.local_rain])

	func _check_glass() -> void:
		# Mantenha todas as peças, a câmera e a iluminação no mesmo instante.
		# Remova apenas a passagem das fissuras para medir o que ela cobriu.
		var vp := get_viewport()
		var fractured := vp.get_texture().get_image()
		visuals._glass.clear()
		for i in 3: await RenderingServer.frame_post_draw
		var base := vp.get_texture().get_image()
		var w := base.get_width()
		var h := base.get_height()
		var changed := 0
		var panel := 0
		for y in range(0,h,2):
			for x in range(0,w,2):
				if absf(base.get_pixel(x,y).get_luminance()-fractured.get_pixel(x,y).get_luminance()) < .045: continue
				if y < h*.58: changed += 1
				if y > h*.67 and x > w*.38: panel += 1
		print("Fissuras na janela ",changed,"  Painel ",panel)
		_check(changed > 8 and panel==0,"fissuras no para-brisa, instrumentos livres")
		visuals.sync(f,region,view,true,false,1.)

	func _burst() -> void:
		_record(Sortie.MICROBURST,38)
		_pose(16*120,false)
		_check(visuals._burst.visible and visuals._spray.visible and not visuals._ice.visible,"coluna de chuva")
		await _shot("burst_approach")
		_pose(23*120,true)
		_check(visuals.local_rain > .1 and fx._wet_window.visible,"água apenas na zona de chuva")
		await _shot("burst_cockpit")
		_pose(26*120,false,0,"side")
		await _shot("burst_side")
		_pose(26*120,false,0,"ground")
		await _shot("burst_ground")
		_pose(28*120,false)
		await _shot("burst_center")
		if "--extra" in OS.get_cmdline_user_args():
			_pose(23*120,true,3)
			await _shot("burst_night")
			_pose(26*120,false,3,"side")
			await _shot("burst_side_night")
		_pose(4*120,true)
		_check(not visuals.visible and not visuals._glass.active,"recuar antes da microexplosão")
		record.exit()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args or "--inspect" not in args or DisplayServer.get_name()=="headless":
		printerr("Use renderização e -- --test --inspect")
		quit(2)
		return
	root.add_child.call_deferred(Inspection.new())
