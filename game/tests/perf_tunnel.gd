# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Mede separadamente o passo fixo, a reconstrução das linhas e o quadro.
## Rodar com --test para manter o perfil e a caixa-preta do piloto intocados.

const Tunnel := preload("res://sim/tunnel.gd")
const Flow := preload("res://sim/flow_field.gd")
const Probe := preload("res://sim/flow_probe.gd")
const LabModel := preload("res://aircraft/lab_model.gd")
const MeshAero := preload("res://sim/mesh_aero.gd")
const Canopy := preload("res://aircraft/lab_model_canopy.gd")
const LabSkin := preload("res://aircraft/lab_skin.gd")
const Trails := preload("res://aircraft/lab_trails.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const Samples := preload("res://bench/samples.gd")
const HZ := 120
const DT := 1.0 / HZ
const NAMES := [&"takeoff",&"cruise",&"landing",&"stall",&"crosswind",&"hole",
	&"jets",&"canopy",&"glb"]
var _failures := 0
var _report := {}
var _profile := false


func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args() or Engine.physics_ticks_per_second != HZ:
		printerr("Use -- --test no projeto configurado a 120 Hz.")
		quit(2)
		return
	_profile = "--profile" in OS.get_cmdline_user_args()
	_report = {"cpu":OS.get_processor_name(),"godot":Engine.get_version_info().string,
		"physics_hz":HZ,"phases":{}}
	if DisplayServer.get_name() == "headless":
		_cpu.call_deferred()
	elif "--gpu" in OS.get_cmdline_user_args():
		_gpu.call_deferred()
	else:
		printerr("Escolha --headless ou -- --test --gpu.")
		quit(2)


func _check(ok: bool, message: String) -> void:
	if ok: return
	_failures += 1
	if _failures <= 8: printerr("FAIL ",message)


func _finish() -> void:
	_report.failures = _failures
	print("AUDIT_TUNNEL ", JSON.stringify(_report))
	quit(int(_failures > 0))


func _prepare(bench: Tunnel, id: int) -> void:
	bench.preset(id if id <= 5 else 1)
	var label: StringName = NAMES[id]
	if label == &"jets":
		bench.set_drive(Tunnel.TWIN_JET)
		bench.throttle_r = .22
		bench.gust = 6.
		bench.gas_mode = Tunnel.PT
		bench.evaluate()
	elif label == &"canopy" or label == &"glb":
		var model := LabModel.new()
		if label == &"canopy":
			model.make_canopy()
		else:
			model.load_glb("res://art/plane/visitante.glb")
		_check(model.error.is_empty() and model.solver.panel_count > 0,"malha inválida " + label)
		bench.mount(model.solver,model.mass_kg,model.cg_local,model.diameter)
		model.free()
		if label == &"canopy":
			bench.speed = 7.
			bench.incidence = 1.48
		bench.gust = 1.
		bench.equilibrate()


func _state(bench: Tunnel) -> PackedByteArray:
	var f := bench.f
	return var_to_bytes([bench.wind,bench.force,bench.moment,bench.points,f.time_s,
		f.air_local,f.rho,f.position,f.velocity,f.rpm,f.exhaust_k,f.perforation,f.hole_flow_m3s])


# A geração assíncrona deve usar a amostra original até o fim, mesmo
# quando o usuário move o controle antes de terminar o traçado.
func _snapshot(bench: Tunnel, label: StringName, plane: Trainer, skin: LabSkin) -> void:
	if label == &"jets":
		bench.jets[0].axis = Vector3.FORWARD.rotated(Vector3.RIGHT,.18)
		bench.jets[1].axis = Vector3.FORWARD.rotated(Vector3.RIGHT,-.12)
		bench.jets[0].area_m2 = .011
	elif label == &"hole":
		bench.f.rotor.configure(125000.,1.76,1.25)
		bench.aileron = .52
		bench.elevator = -.38
		bench.rudder = .74
		bench.flap_angle = deg_to_rad(15.)
	bench.equilibrate()
	var reference := Flow.new()
	reference.configure(bench)
	var job := Trails.Curves.new()
	job.scale = bench.diameter / 11.
	job.speed = bench.wind.length()
	job.dense = label in [&"hole",&"jets",&"canopy"]
	job.field.configure(bench)
	if not bench.generic:
		plane.sync(bench.f,DT,false)
		job.skin = skin
		job.states = skin.poses(plane)
		reference.guide = skin.assemble(job.states)
	reference.generate(job.dense)
	var lanes := Trails.Curves.LANES
	var task := WorkerThreadPool.add_group_task(job.build,lanes,lanes,false,"Ensaio de linhas")
	bench.azimuth += .35
	bench.evaluate()
	WorkerThreadPool.wait_for_group_task_completion(task)
	var field := job.field
	_check(field.paths == reference.paths and field.kinds == reference.kinds,
		"campo alterado depois da amostragem em " + label)
	_check(job.arrays.size() == 3,"faixas incompletas em " + label)
	for i in job.arrays.size():
		_check(job.arrays[i] == job._pack(i),"faixa divergente em " + label)
	_check(not field.paths.is_empty() and field.paths.size() == field.kinds.size(),
		"linhas ausentes em " + label)
	if label == &"hole": _check(Flow.LEAK in field.kinds,"linha de vazão ausente")
	if label == &"jets": _check(Flow.WAKE in field.kinds,"esteira ausente")
	for path in field.paths:
		for v in path:
			if not v.is_finite() or v.w < 0.:
				_check(false,"linha inválida em " + label)
				return


func _profile_points(bench: Tunnel, flow: Flow, probe: Probe) -> void:
	var original := probe.axis
	for axis in 3:
		probe.axis = axis
		probe.sample(bench,flow.guide)
		var minimum := INF
		var maximum := 0.
		for i in Probe.COUNT:
			if not probe.visible[i]:
				_check(probe.samples[i] == Vector3.ZERO,"leitura em ponto oculto")
				continue
			var expected := flow.velocity(probe.position(i))
			_check(probe.samples[i] == expected,"amostra diferente do campo")
			minimum = minf(minimum,expected.length())
			maximum = maxf(maximum,expected.length())
		_check(probe.maximum == maximum and probe.available == is_finite(minimum) and
			probe.minimum == (minimum if probe.available else 0.),"extremos do perfil")
		if bench.bore_diameter > 0.:
			_check(probe.velocity.distance_to(flow.bore_velocity) < .001,"centro da abertura")
	probe.axis = original


func _check_mount(trails: Trails, bench: Tunnel) -> void:
	if trails.field:
		_check(trails._model == bench.generic and
			(trails.field._generic != null) == (bench.generic != null),"linhas de outra montagem")
	else:
		for strip in trails._strips: _check(strip.mesh == null,"faixa antiga ainda em cena")


func _switches() -> void:
	var bench := Tunnel.new()
	var trails := Trails.new()
	root.add_child(trails)
	for id in [5,7,8,5]:
		if id == 5 and bench.generic: bench.mount()
		_prepare(bench,id)
		bench.gust = 0.
		bench.equilibrate()
		for i in 600:
			trails.sync(bench,1./60.,false,.02)
			_check_mount(trails,bench)
			if trails._task < 0: break
			await process_frame
		_check(trails.field and trails.field._wind == bench.wind and
			trails._signature == trails._key(bench),"campo não convergiu após troca")
		if bench.generic: _check(trails.current_skin(bench) != null,"superfície atual ausente")
		# A próxima montagem chega enquanto a mudança de vento está pendente.
		bench.azimuth += .35
		bench.evaluate()
		_check(trails.current_skin(bench) == null,"superfície de outra direção")
		trails.sync(bench,1./60.,false,.02)
	trails.free()


# Velocidade normal média, em fração do vento, ponderada pela área.
# A esfera mede o hemisfério frontal. A calota inclui as duas faces
# possíveis do tecido sem confundir a carga com a superfície da vela.
func _wall_fraction(faces: PackedVector3Array, canopy: bool) -> float:
	var solver := MeshAero.new()
	var u := Vector3.UP if canopy else Vector3.BACK
	var area := PI*Canopy.RADIUS*Canopy.RADIUS if canopy else 0.
	_check(solver.configure(faces,area,Canopy.SKIRT if canopy else INF),"parede de referência")
	solver.evaluate(u*7.,1.225)
	var field: MeshAero = solver.flow_copy()
	solver.evaluate(Vector3.RIGHT*5.,1.)
	var residual := 0.
	var total := 0.
	for i in range(0,faces.size(),3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		var center := (a+b+c)/3.
		if canopy and center.y < Canopy.SKIRT: continue
		if not canopy and center.dot(u) > .00001: continue
		var cross := (b-a).cross(c-a)
		var weight := .5*cross.length()
		var n := cross.normalized()
		if weight < .000001 or absf(n.dot(u)) < .04: continue
		var velocity := u + field.flow_offset(center-u*.00001)/7.
		residual += weight*absf(n.dot(velocity))
		total += weight
	return residual/total if total>0. else INF


func _wall_profiles() -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 64
	sphere.rings = 31
	var canopy := Canopy.new().make()
	var ball := _wall_fraction(sphere.get_faces(),false)
	var cloth := _wall_fraction(canopy.mesh.get_faces(),true)
	canopy.free()
	_report.normal_fraction = {"sphere":ball,"canopy":cloth}
	_check(ball<.04 and cloth<.025,"componente normal excessiva junto à malha")
	var flat := MeshAero.new()
	_check(flat.configure(PackedVector3Array([Vector3(-1,-1,0),Vector3(1,-1,0),Vector3(1,1,0),
		Vector3(-1,-1,0),Vector3(1,1,0),Vector3(-1,1,0)])),"placa para vento rasante")
	for angle in [89.9,90.,90.1]:
		flat.evaluate(Vector3.BACK.rotated(Vector3.UP,deg_to_rad(angle))*7.,1.225)
		for x in [-1.01,-.999,0.,.999,1.01]:
			var delta := flat.flow_offset(Vector3(x,.08,0.))
			_check(delta.length()/7.<.005,"salto de velocidade no bordo em vento rasante")


# A linha sustentadora calcula as cargas. Mudar o vento várias vezes
# antes da consulta deve entregar a mesma projeção da balança de pressão.
func _projection_on_read() -> void:
	var model := LabModel.new()
	if not model.load_glb("res://art/plane/planador.glb") or not model.lifting:
		_check(false,"planador sem linha sustentadora")
		model.free()
		return
	var bench := Tunnel.new()
	var mesh := model.solver
	bench.mount(mesh,model.mass_kg,model.cg_local,model.diameter,model.lifting)
	model.free()
	var reference: MeshAero = mesh.probe_copy()
	for angle in [.21,.11,.1100009,.1100018,.1100027]:
		bench.azimuth = angle
		bench.evaluate()
		reference.evaluate(bench.wind,bench.rho)
	_check(mesh._projection_pending,"projeção recalculada sem consulta")
	var before := _state(bench)
	var flow: MeshAero = mesh.flow_copy()
	_check(not mesh._projection_pending and flow._direction == reference._direction and
		flow._front == reference._front and flow._bend == reference._bend,"direção ou desvio defasado")
	_check(bench.snapshot().projected_m2 == reference.projected_area and before == _state(bench),
		"leitura alterou as cargas do planador")
	for wind in [Vector3(1.,2.,30.),Vector3.ZERO,Vector3.LEFT*7.]:
		mesh.evaluate(wind,1.18,true)
		reference.evaluate(wind,1.18)
		_check(mesh.projected_area == reference.projected_area and
			mesh.flow_offset(Vector3.ZERO) == reference.flow_offset(Vector3.ZERO),"projeção sob demanda")
		mesh.evaluate(wind,1.18)
		_check(mesh.force == reference.force and mesh.moment == reference.moment and
			mesh.points == reference.points,"retorno ao cálculo por pressão")


func _cpu() -> void:
	var ticks := 2400 if _profile else 360
	var sweeps := 32 if _profile else 3
	_report.rendered = false
	_report.warmup_steps = HZ
	var plane := Trainer.new()
	root.add_child(plane)
	var skin := LabSkin.new()
	skin.extract(plane)
	for id in NAMES.size():
		var label: StringName = NAMES[id]
		var bench := Tunnel.new()
		var flow := Flow.new()
		_prepare(bench,id)
		var anchor := bench.f.position
		for i in HZ: bench.step(DT)
		var ticks_us := PackedFloat64Array()
		ticks_us.resize(ticks)
		for i in ticks:
			var start := Time.get_ticks_usec()
			bench.step(DT)
			ticks_us[i] = Time.get_ticks_usec() - start
		_check(bench.force.is_finite() and bench.moment.is_finite() and not bench.points.is_empty(),
			"balança inválida em " + label)
		_check(bench.f.position == anchor,"suporte deslocado em " + label)
		if label == &"hole":
			_check(bench.f.hole_flow_m3s > 0.0,"sem vazão pela asa")
		elif label == &"jets":
			_check(bench.jets.size() == 2 and bench.thrust > 0.0,"turbinas sem empuxo")
		var ref := Tunnel.new()
		_prepare(ref,id)
		for i in HZ + ticks: ref.step(DT)
		_check(_state(bench) == _state(ref), "resultado não repetível em " + label)
		var phase := {"step_us":Samples.stats(ticks_us)}
		var directions := PackedFloat64Array()
		var snapshots := PackedFloat64Array()
		var probes := PackedFloat64Array()
		var probe := Probe.new()
		probe.place(bench,-1 if label == &"jets" else 0)
		plane.sync(bench.f,DT,false)
		var surface := skin.assemble(skin.poses(plane))
		for dense in [false,true]:
			var name_ := "dense_us" if dense else "normal_us"
			var rebuilt := PackedFloat64Array()
			rebuilt.resize(sweeps)
			for i in range(-1,sweeps):
				bench.azimuth = ref.azimuth + .25 * sin(TAU * i / sweeps)
				var turn := Time.get_ticks_usec()
				bench.evaluate()
				var cost := Time.get_ticks_usec() - turn
				var before := _state(bench)
				var start := Time.get_ticks_usec()
				flow.configure(bench)
				var sampled := Time.get_ticks_usec() - start
				if not bench.generic: flow.guide = surface
				flow.generate(dense)
				var duration := Time.get_ticks_usec() - start
				start = Time.get_ticks_usec()
				probe.sample(bench,surface)
				var probe_cost := Time.get_ticks_usec() - start
				if i < 0 and not dense: _profile_points(bench,flow,probe)
				_check(probe.samples.size() == Probe.COUNT and probe.velocity.is_finite(),
					"perfil de velocidade inválido em " + label)
				if label == &"hole":
					_check(probe.velocity.distance_to(flow.bore_velocity) < .001,"sonda na abertura")
				_check(_state(bench) == before,"leitura do escoamento alterou o modelo em " + label)
				if i >= 0:
					rebuilt[i] = duration
					directions.append(cost)
					snapshots.append(sampled)
					probes.append(probe_cost)
			phase[name_] = Samples.stats(rebuilt)
		phase.direction_us = Samples.stats(directions)
		phase.snapshot_us = Samples.stats(snapshots)
		phase.probe_us = Samples.stats(probes)
		_snapshot(bench,label,plane,skin)
		_report.phases[label] = phase
	plane.free()
	_wall_profiles()
	_projection_on_read()
	await _switches()
	_finish()


func _gpu() -> void:
	# --fixed-fps 60 fixa a sequência de entradas, sem limitar o relógio de
	# parede. São dois passos do modelo a cada uma das imagens de ensaio.
	var app = load("res://main.gd").new()
	root.add_child(app)
	for i in 8: await process_frame
	var initial_3d := root.disable_3d
	if not app.has_method("open_tunnel"):
		_check(false,"túnel indisponível no menu")
		_finish()
		return
	var opening := Time.get_ticks_usec()
	app.open_tunnel()
	await RenderingServer.frame_post_draw
	_report.open_ms = (Time.get_ticks_usec() - opening) * .001
	_report.rendered = true
	_report.gpu = RenderingServer.get_video_adapter_name()
	_report.renderer = RenderingServer.get_current_rendering_method()
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	_report.window_px = [root.size.x,root.size.y]
	_report.quality = app.cfg.quality
	_report.warmup_frames = 300 if _profile else 90
	var lab = app.tunnel
	var stage = lab.stage
	var bench: Tunnel = lab.bench
	_check(root.disable_3d,"mundo externo ainda em renderização")
	_report.stage_px = [lab.vp.size.x,lab.vp.size.y]
	var viewport: RID = stage.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport,true)
	var count := 480 if _profile else 120
	for label in [&"fixed",&"orbit",&"hole",&"probe",&"controls",&"dense",&"canopy"]:
		var sample := Samples.new()
		var close_up: bool = label in [&"hole",&"probe"]
		stage.trails.dense = label == &"dense"
		if label == &"canopy":
			var model: LabModel = stage.model
			model.make_canopy()
			lab._install(true)
			bench.speed = 7.
			bench.incidence = 1.48
			bench.equilibrate()
		elif label == &"dense":
			_prepare(bench,6)
		else:
			lab.select(5 if close_up else 1)
		lab._tab(6 if label == &"probe" else (4 if close_up else 0))
		stage.reset_view(4 if close_up else 0)
		var azimuth := bench.azimuth
		var wind_index := -1
		var probe_index := -1
		var probe: Probe = lab.panel.probe
		var span := Vector2(INF,-INF)
		for i in lab.panel.items.size():
			if lab.panel.items[i].id == &"azimuth": wind_index = i
			if lab.panel.items[i].id == &"px": probe_index = i
		if not close_up: _check(wind_index >= 0,"controle de azimute ausente")
		if label == &"probe": _check(probe_index >= 0,"controle da sonda ausente")
		for i in _report.warmup_frames:
			await RenderingServer.frame_post_draw
			if label == &"canopy": _check_mount(stage.trails,bench)
		if label == &"canopy":
			var mounted: Flow = stage.trails.field
			_check(mounted and mounted._generic and mounted._wind == bench.wind and
				stage.trails._model == bench.generic and stage.trails._signature == stage.trails._key(bench),
				"campo desatualizado na montagem da canópia")
		var start_time := bench.f.time_s
		var updates: int = stage.trails._updates
		var start := Time.get_ticks_usec()
		var last := start
		for i in count:
			var phase := TAU * (i+1) / count
			if label == &"orbit" or label == &"hole":
				stage.orbit(Vector2(TAU / count,.25 * (sin(phase) - sin(phase - TAU / count))))
			elif label == &"probe" and probe_index >= 0:
				lab._set_value(probe_index,bench.bore_center.x + .20 * sin(2.0 * phase))
				span.x = minf(span.x,probe.point.x)
				span.y = maxf(span.y,probe.point.x)
			elif label in [&"controls",&"dense",&"canopy"] and wind_index >= 0:
				lab._set_value(wind_index,rad_to_deg(azimuth + .35 * sin(2.0 * phase)))
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			sample.sample_viewport(viewport,(now-last)*.001,(now-start)*.000001)
			last = now
		var row := sample.summary(true)
		if label == &"probe":
			row.probe_motion_m = span.y-span.x
			_check(row.probe_motion_m > .39 and probe.samples.size() == Probe.COUNT and
				probe.visible[Probe.HALF] and probe.speed > 0. and probe.velocity.is_finite() and
				is_equal_approx(probe.pressure,.5*bench.rho*probe.velocity.length_squared()),
				"travessia da sonda sobre a abertura")
		row.simulation_s = bench.f.time_s - start_time
		row.flow_updates = stage.trails._updates - updates
		_check(absf(row.simulation_s - count/60.) < DT,"passo alterado em " + label)
		_check(row.draw_calls.max > 0.0 and row.frame_ms.count == count,"quadro inválido em " + label)
		_check(stage.trails.field != null and not stage.trails.field.paths.is_empty(),
			"escoamento ausente em " + label)
		if label in [&"controls",&"dense",&"canopy"]:
			_check(row.flow_updates > 0,"escoamento congelado em " + label)
		else:
			_check(row.flow_updates <= 1,"linhas recalculadas sem alteração em " + label)
		_report.phases[label] = row
	# Voltar ao treinador com uma leitura da canópia ainda em trânsito.
	lab.select(5)
	for i in 300:
		await RenderingServer.frame_post_draw
		_check_mount(stage.trails,bench)
		if stage.trails._model == null and stage.trails._signature == stage.trails._key(bench): break
	var latest: Flow = stage.trails.field
	_check(latest and not latest._generic and latest._wind == bench.wind and
		Flow.LEAK in latest.kinds and stage.trails._signature == stage.trails._key(bench),
		"resultado antigo depois de reinstalar a asa perfurada")
	app.close_tunnel()
	for i in 3: await process_frame
	_check(app.tunnel == null and app.menu.screen == "home","retorno ao menu")
	_check(root.disable_3d == initial_3d,"renderização externa não restaurada")
	_finish()
