extends RefCounted
## Session logic never pauses the aircraft. Debriefs can be consulted on request.
const Region = preload("res://world/region.gd")
const Flight = preload("res://sim/flight.gd")
const Meteor = preload("res://sim/meteor.gd")
const Cases = preload("res://play/cases.gd")
const CASE := -1
const LAKE := 10
const DIRT := 11
const ABORT := 12
const METEOR := 13
const HAIL := 14
const MICROBURST := 15
const ABORT_SPEED := 44.
const LAKE_FPM := 500.
const LOCATIONS := ["Pista 36", "Lago da Pedra", "Final da 36", "Passo da Serra", "Pista de terra", "Pista de grama", "Pátio • motor desligado"]
const FREE_XZ := [Vector2(0,561),Vector2(-1510,-3260),Vector2(0,4400),Vector2(2890,-2550),
	Vector2(-3650,1955),Vector2(2120,57),Vector2(111,150)]
const FREE_COURSE_DEG := [0.,155.,0.,233.,0.,0.,270.]
const WEATHER := ["Céu aberto", "Vento cruzado", "Tempestade", "Fim de tarde", "Neblina matinal", "Noite de lua"]
const MISSION := [
	["Voo livre", "Escolha o ponto de partida e o tempo. Você decide se haverá alguma falha.", "LIVRE"],
	["Primeiro circuito", "Decole da pista 36, ganhe 100 m de altura e volte para pousar no aeródromo.", "TREINO"],
	["O último litro", "O tanque está quase vazio. Aproveite a altura para alcançar a pista 36 em planeio.", "INICIAL"],
	["Silêncio no vale", "O motor vai parar na aproximação. Planeje a descida e pouse sem tração na pista 36.", "INICIAL"],
	["Bomba de combustível", "A bomba mecânica vai falhar no vale. Recupere o motor e volte à pista.", "INTERMEDIÁRIO"],
	["Chuva na final", "Uma frente de chuva cobre o vale. Compense o vento lateral e faça um pouso na pista 36.", "AVANÇADO"],
	["Fumaça no capô", "Uma linha de combustível vai romper sobre o escape quente. Isole o vazamento e escolha onde pousar.", "AVANÇADO"],
	["Indicação congelada", "O tubo de pitot fica obstruído. Recupere a indicação de velocidade e pouse na pista 36.", "INTERMEDIÁRIO"],
	["Asa avariada", "Um choque com uma ave compromete a asa esquerda. Controle a assimetria e procure terreno plano.", "AVANÇADO"],
	["Freio assimétrico", "Uma falha hidráulica deixa a roda esquerda sem freio. Pare na pista mantendo o controle direcional.", "AVANÇADO"],
	["Entre duas margens", "O motor para sobre o Lago da Pedra. Faça uma amerissagem com as asas niveladas e descida de até 500 pés/min no toque.", "AVANÇADO"],
	["Flaps travados", "Os flaps vão travar na aproximação à pista de terra. Ajuste a potência para vencer a encosta e pare nos 880 m disponíveis.", "AVANÇADO"],
	["Decolagem interrompida", "Acelere na pista de grama. Quando o motor falhar, reduza a manete e freie até parar na pista, sem sair do chão.", "INICIAL"],
	["Pedra no céu", "Um meteorito cruza sua trajetória. Compense a perda de sustentação na asa esquerda e pare na pista 36.", "EXÓTICO    /    AVANÇADO"],
	["Granizo na asa", "Uma faixa de granizo cruza a final. O gelo pode atingir as asas e o para-brisa. Corrija a inclinação e pare na pista 36.", "TEMPO SEVERO    /    AVANÇADO"],
	["Microexplosão", "Uma corrente descendente se espalha pelo vale. O vento muda de frente para cauda. Recupere altura e pouse na pista 36.", "TEMPO SEVERO    /    AVANÇADO"]
]
const FAULTS := [&"engine",&"partial",&"pump",&"fuel_leak",&"empty",&"fire",&"alternator",&"pitot",
		&"flaps",&"elevator",&"aileron",&"brake_l",&"brake_r",&"bird",&"storm",&"meteor",
		&"hail",&"microburst"]
const NAMES := {
	&"engine":"Motor inoperante", &"partial":"Potência parcial", &"pump":"Bomba mecânica",
	&"fuel_leak":"Vazamento no tanque", &"empty":"Pane seca", &"fire":"Ruptura da linha do motor",
	&"alternator":"Alternador", &"pitot":"Pitot obstruído", &"flaps":"Flaps presos",
	&"elevator":"Profundor travado", &"aileron":"Aileron danificado", &"brake_l":"Freio esquerdo",
	&"brake_r":"Freio direito", &"bird":"Choque com ave", &"storm":"Tempestade", &"meteor":"Meteorito",
	&"hail":"Granizo", &"microburst":"Microexplosão"
}
const EVENT_BY_MISSION := [&"",&"",&"empty",&"engine",&"pump",&"",&"fire",&"pitot",&"bird",&"brake_l",
	&"engine",&"flaps",&"engine",&"meteor",&"hail",&"microburst"]
var f: Flight
var meteor := Meteor.new()
var meteor_mass := Meteor.MASS
var free_stone := {}
var cases := Cases.new(FAULTS)
var env: Region
var mission := 0
var origin := 0
var sky := 0
var random_failures := false
var random_seed := 16009
var elapsed := 0.0
var air_time := 0.0
var scheduled := 0.0
var maximum_agl := 0.0
var distance_m := 0.0
var events: Array[Dictionary] = []
var final_state := ""
var detail := ""
var stopped := 0.0
var pause_clock := false
var rng := RandomNumberGenerator.new()
var flown := false
var first_event := false
var planned_fired := false
var boundary := false
var remaining_l := 200.6
var custom_delay := 15.0
var custom_failure := -1
var custom_speed := 88.0
var custom_height := 450.0
var wind_offset := 0.0
var free_air := {}


func _init(region: Region) -> void:
	env = region
	f = Flight.new(region)


func begin(id: int) -> void:
	mission = id
	rng.seed = random_seed
	elapsed = 0
	air_time = 0
	distance_m = 0
	maximum_agl = 0
	stopped = 0
	final_state = ""
	detail = ""
	first_event = false
	planned_fired = false
	pause_clock = false
	flown = false
	boundary = false
	events.clear()
	meteor.reset()
	env.hazards.reset()
	env.clock = 0.0
	env.seed_phase = 0.0
	env.select_sky(sky if mission == 0 else {5:2, DIRT:4, ABORT:3}.get(mission,0))
	env.wind_offset = Vector3(wind_offset if mission == 0 else 0.0,0,0)
	f.configure_air(free_air if mission == 0 else {})
	scheduled = 5.0
	match id:
		CASE: cases.start(f,env)
		0:
			scheduled = custom_delay if custom_failure >= 0 else rng.randf_range(27.,74.)
			f.reset(free_position(),custom_speed if origin in [1,2,3] else 0.,
				FREE_COURSE_DEG[clampi(origin,0,FREE_COURSE_DEG.size()-1)],0.,0,remaining_l)
			if origin==6:
				f.engine_running = false
				f.power = 0.
				f.rpm = 0.
				f.fuel_flow_lph = 0.
				f.volts = 24.6
		1: f.reset(Vector3(0,0,561))
		2: f.reset(Vector3(0,env.ground(0,4400)+400,4400),70.,0.,0.,0.,.03135)
		3: f.reset(Vector3(0,env.ground(0,4400)+400,4400),70.)
		4: f.reset(Vector3(-1670,445,2415),88.,35.)
		5: f.reset(Vector3(0,env.ground(0,2400)+100,2400),69.,-10.2,390.,20)
		6: f.reset(Vector3(65,410,3230),76.,359.)
		7: f.reset(Vector3(0,335,3850),86.,0.,385.)
		8: f.reset(Vector3(-50,355,3010),74.,1.)
		9: f.reset(Vector3(0,104,1780),67.,0.,495.,20)
		LAKE: f.reset(Vector3(-1510.,77.,-2480.),65.,0.,320.)
		DIRT: f.reset(Vector3(Region.AUX_WEST.x,298.,3390.),70.,0.,840.,20)
		ABORT: f.reset(Vector3(Region.AUX_EAST.x,0.,57.))
		METEOR: f.reset(Vector3(0.,env.ground(0.,3650.)+365.,3650.),82.,0.,400.)
		HAIL: f.reset(Vector3(0.,env.ground(0.,3650.)+330.,3650.),84.,0.,400.)
		MICROBURST: f.reset(Vector3(0.,env.ground(0.,3250.)+205.,3250.),78.,0.,450.)
	flown = not f.on_ground
	maximum_agl = f.agl_m


func free_position() -> Vector3:
	var xz: Vector2 = FREE_XZ[clampi(origin,0,FREE_XZ.size()-1)]
	var height := custom_height if origin in [1,2,3] else Flight.Contacts.REST_HEIGHT
	return Vector3(xz.x,env.ground(xz.x,xz.y)+height,xz.y)


## Usar as condições no ponto de partida, que pode ficar a quilômetros
## da altitude da referência transferida do túnel. Não mover a simulação.
func free_preview() -> Dictionary:
	var h := f.elevation+free_position().y
	var p := Flight.Air.pressure(h,free_air)
	var t := Flight.Air.temperature(h,free_air)
	var rho := Flight.Air.density(h,free_air)
	var speed := Flight.Aero.true_speed(custom_speed,0.,rho) if origin in [1,2,3] else 0.
	var mach := speed/Flight.Air.sound_speed(t)
	return {"h":h,"p":p,"t":t,"rho":rho,"tas":speed,"mach":mach,
		"outside":p<12000. or p>180000. or t<180. or t>370. or mach>.3}


func trigger(fault: StringName, source := &"manual") -> void:
	if not fault in FAULTS: return
	if fault==&"meteor":
		var preset: Dictionary = cases.active.get("meteor",{}) if mission==CASE else free_stone if mission==0 else {}
		var offset := Meteor.aim_shift(preset) if not preset.is_empty() else Vector3.ZERO
		if meteor.launch(f,preset.get("mass",meteor_mass),offset): first_event = true
		return
	if fault in [&"hail",&"microburst"]:
		if not env.hazards.launch(f,fault): return
		events.append({"t":elapsed, "what":NAMES[fault]})
		first_event = true
		return
	first_event = true
	match fault:
		&"fire":
			if f.line_source != &"" or f.detached.engine: return
			f.fail(fault,&"scenario" if mission == CASE else source)
			return # A ruptura, a ignição e a extinção são eventos separados da física.
		&"bird":
			f.impact_external(&"wing_l",f.position + f.basis * Vector3(-4.68,.92,-.39),.31,&"bird")
		&"empty": f.fuel_l = 0.
		&"storm": env.weather = 2
		_: f.fail(fault)
	events.append({"t":elapsed, "what":NAMES[fault]})


func step(dt: float, command: Dictionary) -> void:
	if pause_clock: return
	env.clock = f.time_s
	if mission == CASE:
		command = cases.tick(self,command)
	elif mission > 0:
		var fault: StringName = EVENT_BY_MISSION[mission]
		if mission == ABORT:
			if not first_event and f.gs_kt >= ABORT_SPEED:
				trigger(fault)
		elif mission == 2 and f.fuel_l <= 0. and not first_event:
			trigger(&"empty")
		elif not first_event and elapsed >= scheduled and fault != &"" and mission != 2:
			trigger(fault,&"mission")
	elif not f.crashed:
		if custom_failure >= 0 and not planned_fired and air_time >= scheduled:
			trigger(FAULTS[custom_failure],&"scheduled")
			planned_fired = true
			scheduled += rng.randf_range(60.,165.)
		elif random_failures and air_time >= scheduled and (custom_failure < 0 or planned_fired):
			var available: Array = []
			for fault in FAULTS:
				if fault == &"fire" and (f.line_source != &"" or f.detached.engine): continue
				if fault == &"meteor" and (meteor.phase!=Meteor.READY or f.detached.wing_l): continue
				if fault in [&"hail",&"microburst"] and not env.hazards.can_trigger(fault): continue
				if fault in [&"empty",&"fuel_leak",&"fire"] and f.fuel_l<=0.: continue
				if fault in [&"engine",&"partial"] and not f.engine_running: continue
				if not f.failures.has(fault) and not (fault == &"storm" and env.weather == 2):
					available.append(fault)
			if not available.is_empty():
				trigger(available[rng.randi_range(0,available.size()-1)],&"random")
			scheduled += rng.randf_range(65.,160.)
	if env.hazards.hail_started_s>=0. or env.hazards.microburst_started_s>=0.:
		env.hazards.step(f,dt)
	if meteor.phase!=Meteor.READY and meteor.phase!=Meteor.LANDED:
		var falling := meteor.phase==Meteor.FALLING
		meteor.step(f,dt)
		if falling and meteor.phase!=Meteor.FALLING:
			var detail_text := "Meteorito passou ao lado"
			if meteor.diameter>0.: detail_text = "Asa perfurada   Ø %d cm" % roundi(100.*meteor.diameter)
			elif meteor.collision_s>=0.: detail_text = "Impacto na asa esquerda"
			events.append({"t":f.time_s,"what":detail_text})
	f.step(dt, command)
	for ev in f.events:
		if ev.type == &"failure" and ev.part == &"fuel_line":
			var origin_text: String = {&"mission":"Missão", &"manual":"Manual", &"scheduled":"Programada",
				&"random":"Sorteada", &"impact":"Impacto", &"scenario":"Cenário"}.get(ev.kind,"Avaria")
			events.append({"t":ev.at_s, "what":NAMES[&"fire"] + " · " + origin_text})
		elif ev.type == &"ignition":
			events.append({"t":ev.at_s, "what":"Combustível no escape a %d °C · Ignição" % roundi(f.exhaust_k - 273.15)})
		elif ev.type == &"extinction":
			events.append({"t":ev.at_s, "what":"Chamas extintas"})
	elapsed = f.time_s
	maximum_agl = maxf(maximum_agl, f.agl_m)
	if f.agl_m > 4. and not f.on_ground:
		air_time += dt
		flown = true
	distance_m += Vector2(f.velocity.x,f.velocity.z).length() * dt
	boundary = maxf(absf(f.position.x),absf(f.position.z)) > 13700.0
	if maxf(absf(f.position.x),absf(f.position.z)) >= Region.HALF:
		_wrap()
	if f.gs_kt < 1.6 and (f.on_ground or f.crashed or f.in_water):
		stopped += dt
	else:
		stopped = 0.0
	var qualifies := flown or (mission == ABORT and first_event)
	if (final_state.is_empty() and stopped > 1.35 and qualifies) or (f.crashed and final_state != "Acidente"):
		_evaluate()
	if not final_state.is_empty() and not f.on_ground and f.agl_m > 8. and not f.crashed:
		final_state = ""
		detail = ""


func _wrap() -> void:
	# Only recenter the horizontal world origin. Never boost altitude or speed.
	var before := f.position
	if f.position.x>=Region.HALF or f.position.x< -Region.HALF:
		f.position.x = wrapf(f.position.x,-Region.HALF,Region.HALF)
	if f.position.z>=Region.HALF or f.position.z< -Region.HALF:
		f.position.z = wrapf(f.position.z,-Region.HALF,Region.HALF)
	var shift := f.position-before
	if meteor.phase!=Meteor.READY:
		meteor.previous+=shift
		meteor.position+=shift
		if meteor.collision_s>=0.: meteor.contact+=shift
	if env.hazards.hail_started_s>=0.: env.hazards.hail_center+=shift
	if env.hazards.microburst_started_s>=0.: env.hazards.microburst_center+=shift


func at_runway() -> bool:
	return absf(f.position.x) <= 15. and absf(f.position.z) <= 600.


func _at_strip(center: Vector2, half_width: float, half_length: float) -> bool:
	return absf(f.position.x-center.x) <= half_width and absf(f.position.z-center.y) <= half_length


func score() -> float:
	return distance_m if mission == ABORT else f.worst_fpm


func _evaluate() -> void:
	if f.crashed:
		final_state = "Acidente"
		detail = "O avião sofreu danos críticos."
		return
	if f.in_water and mission != LAKE:
		final_state = "Amerissagem"
		detail = "O avião parou na água."
		return
	if f.detached.values().has(true):
		final_state = "Pouso com avarias"
		detail = "Uma peça se desprendeu. Confira os danos no relatório."
		return
	var on_dirt := _at_strip(Region.AUX_WEST,13.,440.)
	var on_grass := _at_strip(Region.AUX_EAST,14.,385.)
	var goal := "Pouso na pista" if at_runway() else "Pouso fora de pista"
	if on_dirt: goal = "Pouso na pista de terra"
	if on_grass: goal = "Pouso na pista de grama"
	var ok := true
	if mission == LAKE:
		ok = f.in_water and f.worst_fpm <= LAKE_FPM
		detail = "Amerissagem no Lago da Pedra." if ok else (
			"Toque na água acima de 500 pés/min." if f.in_water else "O objetivo era pousar na água.")
	elif mission == DIRT:
		ok = on_dirt
		detail = goal if ok else "O objetivo era parar na pista de terra."
	elif mission == ABORT:
		ok = on_grass and first_event and maximum_agl < 3. and f.touchdowns == 0 and f.throttle <= .05
		if ok: detail = "Parada na grama após %d m de corrida." % roundi(distance_m)
		elif not on_grass: detail = "O avião saiu da pista de grama."
		elif maximum_agl >= 3. or f.touchdowns: detail = "As rodas deixaram o solo."
		else: detail = "A manete não foi reduzida durante a parada."
	elif mission == CASE and cases.touch_and_go:
		ok = on_grass and f.touchdowns>0 and f.throttle<=.05
		if ok: detail = "Arremetida interrompida na grama." if first_event else "Pouso direto na pista de grama."
		elif not on_grass: detail = "O objetivo era parar na pista de grama."
		else: detail = "Reduza totalmente a manete para concluir a parada."
	elif mission in [1,4,5,7,9,METEOR,HAIL,MICROBURST] and not at_runway():
		ok = false
		detail = "O objetivo era parar na pista principal."
	elif mission == 1 and maximum_agl < 100.:
		ok = false
		detail = "O circuito pede pelo menos 100 m sobre o solo."
	elif mission == 4 and not f.engine_running:
		ok = false
		detail = "A alimentação do motor não foi recuperada."
	elif mission == 6 and (f.fire > 0. or f.line_flow_lps > 0.):
		ok = false
		detail = "O motor ainda está em chamas." if f.fire > 0.0 else "A linha ainda perde combustível."
	elif mission == 7 and f.failures.has(&"pitot"):
		ok = false
		detail = "O indicador de velocidade continua travado."
	elif mission in [2,3] and not at_runway():
		ok = false
		detail = "Pouso de precaução fora da pista principal."
	else:
		detail = goal
	final_state = ("Missão cumprida" if ok else "Objetivo pendente") if mission else goal


func title() -> String:
	return cases.title if mission == CASE else MISSION[mission][0]


func score_key() -> String:
	return cases.key if mission == CASE else str(mission)


func _taxi_tip() -> String:
	if not f.engine_running: return "Selecione Partida e segure o comando por 1 s para ligar o motor."
	var x := f.position.x
	var z := f.position.z
	var speed := "Táxi a %d kt. " % roundi(f.gs_kt)
	if at_runway():
		var north := absf(wrapf(f.heading_deg, -180., 180.)) < 5.
		var south := absf(f.heading_deg - 180.) < 5.
		if absf(x) < 5. and ((north and z >= 0.) or (south and z < 0.)): return ""
		if z > 450. and f.heading_deg > 240. and not north:
			return speed + "Vire à direita. Solte o leme pouco antes de 000° e alinhe com o eixo da 36."
		return "Aproxime-se do eixo branco da pista e alinhe o nariz antes de acelerar."
	# A cerca de 7 nós, comece a curva 15 m antes do encontro das faixas.
	if x > 45. and z > 130. and z < 170. and f.heading_deg > 190.:
		if x > 72.:
			return speed + "Mantenha 6 a 8 nós. Em %d m, vire à esquerda com o leme." % ceili(x - 72.)
		return speed + "Vire à esquerda. Solte o leme pouco antes da proa 180°."
	if absf(x - 57.) < 11. and z >= 145. and z < 488.:
		return speed + "Em %d m, vire à direita para a 36. Mantenha 6 a 8 nós na curva." % ceili(488. - z)
	if z >= 488. and z <= 514. and x > 15. and x < 68.:
		if f.heading_deg < 260.:
			return speed + "Vire à direita. Solte o leme pouco antes da proa 270°."
		return speed + "Ao cruzar a borda branca, vire à direita para a proa 000°."
	return "Siga as faixas amarelas até a pista. Use o leme para virar devagar."


func tip() -> String:
	if f.crashed: return "Abra o menu para ver os danos ou repetir o voo."
	if Flight.EngineBay.active_fraction(f)>0.:
		if not f.fuel: return "Combustível fechado. Ainda há chama no cofre. Prepare o pouso."
		return "Vazamento no escape quente. Corte o combustível e prepare o pouso."
	if f.fire>0. and not f.fuel: return "Sem nova queima. A fumaça se dissipa. Prepare o pouso."
	if f.line_flow_lps > 0.: return "Linha rompida no motor. Isole o vazamento de combustível."
	if not final_state.is_empty(): return final_state + ". " + detail
	if f.in_water: return "Aguarde a parada na água. Consulte o relatório de voo no menu de pausa."
	if f.stall_warning or f.stalled: return "Alivie o manche para baixar o nariz e recuperar velocidade."
	if f.failures.has(&"pump") and not f.pump: return "Selecione Bomba auxiliar e ligue-a. Verifique a potência."
	if f.failures.has(&"pitot"): return "Ligue o aquecimento do pitot. A indicação demora a voltar."
	if mission == 9: return "No solo, use o freio em toques curtos e corrija o desvio com o leme esquerdo."
	if mission == ABORT:
		if first_event: return "Reduza totalmente a manete. Segure o freio e mantenha o eixo com o leme."
		return "Acelere a fundo em linha reta. Interrompa a corrida quando o motor parar."
	if mission == LAKE: return "Mantenha as asas niveladas. Perto da água, puxe suavemente para reduzir a descida."
	if mission == CASE and cases.touch_and_go and f.on_ground: return cases.rollout_tip(first_event)
	if f.on_ground:
		if flown: return "Reduza a potência, freie e mantenha o rumo com o leme."
		if mission == 0 and origin == 6:
			var instruction := _taxi_tip()
			if not instruction.is_empty(): return instruction
		return "Acelere a fundo. Ao passar de 55 nós, puxe o manche e alivie quando sair do chão."
	if mission == DIRT: return "Procure a pista de terra à frente, além da encosta. Use a potência para controlar a descida."
	if f.perforation.w>0.:
		return "Compense a asa esquerda com o manche à direita. Observe a inclinação e ajuste a potência para a final."
	if env.hazards.microburst>.13:
		return "Acompanhe a velocidade e a altura. Aumente a potência para sair da descida. Volte para outra aproximação se precisar."
	if env.hazards.hail>.03:
		return "Mantenha as asas niveladas com pequenos comandos. Observe se o avião continua rolando depois da faixa de gelo."
	if first_event and mission == 4:
		if f.engine_running: return "Pressão recuperada. Mantenha a bomba auxiliar ligada e volte à pista."
		return "Verifique combustível, mistura e ignição. Com a bomba ligada, segure Partida."
	if first_event and mission == 6: return "Sem chamas. Mantenha o combustível fechado e escolha um local para pousar."
	if first_event and mission == 7: return "Velocímetro disponível. Continue a aproximação e pare na pista."
	if not f.engine_running: return "Para planar, procure manter 68 nós. Use flaps quando o pouso estiver garantido."
	if mission == CASE: return cases.goal
	if mission == 0:
		if origin in [0,4,5,6] and air_time < 35.:
			return "Alivie o manche e mantenha as asas niveladas na subida inicial."
		return "Use o mapa para localizar as pistas do vale. O painel de panes permite escolher uma falha."
	if mission == 1:
		if maximum_agl < 100.: return "Mantenha a subida até alcançar 100 m (328 pés) acima do solo."
		return "Altura atingida. Faça o circuito e volte para pousar na pista principal."
	if mission == 5: return "Corrija a deriva com o nariz contra o vento. Alinhe com o leme no fim da aproximação."
	if mission == 8: return "Mantenha perto de 80 nós, compense a asa esquerda e evite curvas apertadas."
	return MISSION[mission][1]
