extends RefCounted
## Session logic never pauses the aircraft. Debriefs can be consulted on request.
const Region = preload("res://world/region.gd")
const Flight = preload("res://sim/flight.gd")
const LOCATIONS := ["Pista 36", "Lago da Pedra", "Final da 36", "Passo da Serra", "Pista de terra", "Pista de grama"]
const WEATHER := ["Céu aberto", "Vento cruzado", "Tempestade"]
const MISSION := [
	["Voo livre", "Escolha o ponto de partida e o tempo. Você decide se haverá alguma falha.", "LIVRE"],
	["Primeiro circuito", "Decole da pista 36, ganhe 100 m de altura e volte para pousar no aeródromo.", "TREINO"],
	["O último litro", "O tanque está quase vazio. Aproveite a altura para alcançar a pista 36 em planeio.", "INICIAL"],
	["Silêncio no vale", "O motor vai parar na aproximação. Planeje a descida e pouse sem tração.", "INICIAL"],
	["Bomba de combustível", "A bomba mecânica vai falhar sobre o rio. Recupere o motor e volte à pista.", "INTERMEDIÁRIO"],
	["Chuva na final", "Uma frente de chuva cobre o vale. Compense o vento lateral e faça um pouso na pista 36.", "AVANÇADO"],
	["Fumaça no capô", "Há um incêndio no motor. Corte a alimentação do fogo e escolha onde pousar.", "AVANÇADO"],
	["Indicação congelada", "O tubo de pitot fica obstruído. Recupere a indicação de velocidade e complete o pouso.", "INTERMEDIÁRIO"],
	["Asa avariada", "Um choque com uma ave compromete a asa esquerda. Controle a assimetria e procure terreno plano.", "AVANÇADO"],
	["Freio assimétrico", "Uma falha hidráulica deixa a roda esquerda sem freio. Pare na pista mantendo o controle direcional.", "AVANÇADO"]
]
const FAULTS := [&"engine",&"partial",&"pump",&"fuel_leak",&"empty",&"fire",&"alternator",&"pitot",
		&"flaps",&"elevator",&"aileron",&"brake_l",&"brake_r",&"bird",&"storm"]
const NAMES := {
	&"engine":"Motor inoperante", &"partial":"Potência parcial", &"pump":"Bomba mecânica",
	&"fuel_leak":"Vazamento de combustível", &"empty":"Pane seca", &"fire":"Fogo no motor",
	&"alternator":"Alternador", &"pitot":"Pitot obstruído", &"flaps":"Flaps presos",
	&"elevator":"Profundor travado", &"aileron":"Aileron danificado", &"brake_l":"Freio esquerdo",
	&"brake_r":"Freio direito", &"bird":"Choque com ave", &"storm":"Tempestade"
}
const EVENT_BY_MISSION := [&"",&"",&"empty",&"engine",&"pump",&"",&"fire",&"pitot",&"bird",&"brake_l"]
var f: Flight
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
var boundary := false
var remaining_l := 200.6
var custom_delay := 15.0
var custom_failure := -1
var custom_speed := 88.0
var custom_height := 450.0
var wind_offset := 0.0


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
	pause_clock = false
	flown = false
	boundary = false
	events.clear()
	env.clock = 0.0
	env.seed_phase = 0.0
	env.weather = sky if mission == 0 else (2 if mission == 5 else 0)
	env.wind_offset = Vector3(wind_offset if mission == 0 else 0.0,0,0)
	scheduled = 5.0
	match id:
		0:
			scheduled = custom_delay if custom_failure >= 0 else rng.randf_range(27.,74.)
			match origin:
				1: _above(-1510, -3260,custom_height,custom_speed,155.0)
				2: _above(0,4400,custom_height,custom_speed,0.0)
				3: _above(2890,-2550,custom_height,custom_speed,233.0)
				4: f.reset(Vector3(-3650,0,1955),0.,0.,0.,0,remaining_l)
				5: f.reset(Vector3(2120,0,57),0.,0.,0.,0,remaining_l)
				_: f.reset(Vector3(0,0,561),0.,0.,0.,0,remaining_l)
		1: f.reset(Vector3(0,0,561))
		2: f.reset(Vector3(0,env.ground(0,4400)+400,4400),70.,0.,0.,0.,.03135)
		3: f.reset(Vector3(0,env.ground(0,4400)+400,4400),70.)
		4: f.reset(Vector3(-1670,445,2415),88.,35.)
		5: f.reset(Vector3(0,env.ground(0,2400)+100,2400),69.,-10.2,390.,20)
		6: f.reset(Vector3(65,410,3230),76.,359.)
		7: f.reset(Vector3(0,335,3850),86.,0.,385.)
		8: f.reset(Vector3(-50,355,3010),74.,1.)
		9: f.reset(Vector3(0,104,1780),67.,0.,495.,20)
	flown = not f.on_ground
	maximum_agl = f.agl_m


func _above(x: float,z: float, height: float, kt: float, dir: float) -> void:
	f.reset(Vector3(x, env.ground(x,z)+height,z),kt,dir,0.,0,remaining_l)


func trigger(fault: StringName) -> void:
	if not fault in FAULTS: return
	first_event = true
	match fault:
		&"bird":
			f.strike(&"wing_l",f.position + f.basis * Vector3(-4.68,.92,-.39),.31,&"bird")
		&"empty": f.fuel_l = 0.
		&"storm": env.weather = 2
		_: f.fail(fault)
	events.append({"t":elapsed, "what":NAMES[fault]})


func step(dt: float, command: Dictionary) -> void:
	if pause_clock: return
	env.clock = f.time_s
	if mission > 0:
		var fault: StringName = EVENT_BY_MISSION[mission]
		if mission == 2 and f.fuel_l <= 0. and not first_event:
			trigger(&"empty")
		elif not first_event and elapsed >= scheduled and fault != &"" and mission != 2:
			trigger(fault)
	elif not f.crashed:
		if custom_failure >= 0 and not first_event and air_time >= scheduled:
			trigger(FAULTS[custom_failure])
			scheduled += rng.randf_range(60.,165.)
		elif random_failures and air_time >= scheduled and (custom_failure < 0 or first_event):
			var available: Array = []
			for fault in FAULTS:
				if not f.failures.has(fault) and not (fault == &"storm" and env.weather == 2):
					available.append(fault)
			if not available.is_empty():
				trigger(available[rng.randi_range(0,available.size()-1)])
			scheduled += rng.randf_range(65.,160.)
	f.step(dt, command)
	elapsed = f.time_s
	maximum_agl = maxf(maximum_agl, f.agl_m)
	if f.agl_m > 4. and not f.on_ground:
		air_time += dt
		flown = true
	distance_m += Vector2(f.velocity.x,f.velocity.z).length() * dt
	boundary = maxf(absf(f.position.x),absf(f.position.z)) > 13700.0
	if maxf(absf(f.position.x),absf(f.position.z)) > Region.HALF - 32.:
		# Continuous, periodic boundary, with a clearance check on the other side.
		_wrap()
	if f.gs_kt < 1.6 and (f.on_ground or f.crashed or f.in_water):
		stopped += dt
	else:
		stopped = 0.0
	if final_state.is_empty() and ((stopped > 1.35 and (flown or f.crashed)) or f.crashed):
		_evaluate()
	if not final_state.is_empty() and not f.on_ground and f.agl_m > 8. and not f.crashed:
		final_state = ""
		detail = ""


func _wrap() -> void:
	var old := f.agl_m
	if absf(f.position.x) > Region.HALF-32.:
		f.position.x *= -.99
	if absf(f.position.z) > Region.HALF-32.:
		f.position.z *= -.99
	f.position.y = maxf(f.position.y,env.ground(f.position.x,f.position.z)+maxf(90.,old))
	events.append({"t":elapsed, "what":"Travessia do limite do mapa"})


func at_runway() -> bool:
	return absf(f.position.x) <= 15. and absf(f.position.z) <= 600.


func _evaluate() -> void:
	if f.crashed:
		final_state = "Acidente"
		detail = "O avião sofreu danos críticos."
		return
	if f.in_water:
		final_state = "Amerissagem"
		detail = "O avião parou na água."
		return
	var goal := "Pouso na pista" if at_runway() else "Pouso fora de pista"
	var ok := true
	if mission in [1,4,5,7,9] and not at_runway():
		ok = false
		detail = "O objetivo era parar na pista principal."
	elif mission == 1 and maximum_agl < 100.:
		ok = false
		detail = "O circuito pede pelo menos 100 m sobre o solo."
	elif mission == 4 and not f.engine_running:
		ok = false
		detail = "A alimentação do motor não foi recuperada."
	elif mission == 6 and f.fire > 0.:
		ok = false
		detail = "O motor ainda está em chamas."
	elif mission == 7 and f.failures.has(&"pitot"):
		ok = false
		detail = "O indicador de velocidade continua travado."
	elif mission in [2,3] and not at_runway():
		ok = false
		detail = "Pouso de precaução fora do aeródromo."
	else:
		detail = goal
	final_state = ("Missão cumprida" if ok else "Objetivo pendente") if mission else goal


func tip() -> String:
	if f.crashed: return "Abra o menu para ver os danos ou repetir o voo."
	if f.fire > 0.: return "Selecione Combustível e feche a válvula. Prepare um pouso sem motor."
	if not final_state.is_empty(): return final_state + ". " + detail
	if f.stall_warning or f.stalled: return "Alivie o manche para baixar o nariz e recuperar velocidade."
	if f.failures.has(&"pump") and not f.pump: return "Selecione Bomba auxiliar e ligue-a. Verifique a potência."
	if f.failures.has(&"pitot"): return "Ligue o aquecimento do pitot. A indicação demora a voltar."
	if f.on_ground:
		if flown: return "Reduza a potência, freie e mantenha o rumo com o leme."
		return "Acelere a fundo. Ao passar de 55 nós, puxe o manche e alivie quando sair do chão."
	if not f.engine_running: return "Para planar, procure manter 68 nós. Use flaps quando o pouso estiver garantido."
	if first_event and mission == 4: return "Pressão recuperada. Mantenha a bomba auxiliar ligada e volte à pista."
	if first_event and mission == 6: return "Chamas apagadas. Mantenha o combustível fechado e escolha um local para pousar."
	if first_event and mission == 7: return "Velocímetro disponível. Continue a aproximação e pare na pista."
	if mission == 5: return "Corrija a deriva com o nariz contra o vento. Alinhe com o leme no fim da aproximação."
	if mission == 9: return "Aplique o freio aos poucos e corrija o desvio com leme esquerdo."
	if mission == 8: return "Contrarie a tendência de rolar e evite curvas apertadas."
	return MISSION[mission][1]
