extends RefCounted
## Os planos salvos contêm apenas dados. Condições especiais pertencem aos estudos internos.

const VERSION := 1
const Meteor := preload("res://sim/meteor.gd")
const SLOT_COUNT := 4
const EDITABLE_EVENTS := 3
const DIRECTORY := "user://cenarios"
const GO_AROUND_POWER := .30
const GO_AROUND_NOTICE := "Pouca resposta à manete após o toque"
const PLACES := [Vector2(0,4400),Vector2(-740,3270),Vector2(-1420,-2840),
		Vector2(2120,3080),Vector2(-3650,3770),Vector2(680,6080),Vector2(2120,1600)]
const ORIGINS := ["Sul da pista 36","Rio das Antas","Lago da Pedra","Vale leste","Oeste da serra","Fazenda Santana",
		"Final na grama"]
const TRANSIENT := {
	&"power_5":"Potência limitada a 5%", &"rough":"Motor irregular", &"dry_line":"Alimentação interrompida",
	&"return_flow":"Alimentação restabelecida"
}
const REPORTS := [
	{"title":"Campo à vista", "source":"AAIB   /   D-EFUC   /   2012",
	"summary":"Um voo fotográfico perdeu quase toda a potência. A hélice continuou girando. A tripulação escolheu uma lavoura e encontrou solo macio.",
	"difference":"Aqui, o motor do treinador fica limitado a 5% na serra brasileira. O modelo de motor, a altura sobre o terreno e o campo de pouso são adaptações.",
	"goal":"Escolha um campo ou pista e pare sem danos críticos.",
	"plan":{"version":1,"origin":1,"height":450,"speed":92,"heading":4,"fuel":89,"weather":0,
	"wind":0,"events":[[9,"power_5"]]}},
	{"title":"O motor voltou", "source":"ATSB   /   AO-2026-072",
	"summary":"Um Cessna 172P perdeu força, recuperou o motor e voltou a perdê-lo. Sem combustível, os pilotos pousaram em um pasto.",
	"difference":"Os intervalos foram encurtados. Terreno, altitude, variante do avião e mecanismo da interrupção são próprios desta simulação.",
	"goal":"A potência pode voltar por pouco tempo. Preserve altura e escolha uma área de pouso.",
	"plan":{"version":1,"origin":5,"height":485,"speed":89,"heading":354,"fuel":1.3,"weather":0,
	"wind":0,"events":[[6,"rough"],[14,"dry_line"],[36,"return_flow"],[58,"empty"]]}},
	{"title":"Após o toque", "source":"CENIPA   /   PT-IZO   /   24 JUN 2020",
	"summary":"Na Fazenda Irohy (SP), os pilotos relataram pouca aceleração na arremetida. Ao tentar parar, o avião ultrapassou a pista de grama. Ambos saíram ilesos.",
	"difference":"O CENIPA não determinou a causa da perda de potência relatada. Pare o PT-SDV na pista de grama. Você pode pousar direto ou interromper a arremetida após o toque.",
	"goal":"Pouse na grama. Depois do toque, teste a arremetida ou pare direto na pista.",
	"touch_and_go":true,
	"plan":{"version":1,"origin":6,"height":190,"speed":64,"heading":0,"fuel":98,"weather":0,
	"wind":0,"events":[]}}
]
var choices: Array = []
var slots: Array[Dictionary] = []
var active: Dictionary = {}
var title := ""
var goal := ""
var key := ""
var next_event := 0
var supply_off := false
var limit := 1.0
var restricted := false
var touch_and_go := false
var write_enabled := true
var directory := DIRECTORY


func _init(standard: Array) -> void:
	choices = standard.duplicate()
	choices.append_array(TRANSIENT.keys())
	for i in SLOT_COUNT:
		slots.append({})


func load_slots() -> void:
	if not write_enabled: return
	for i in SLOT_COUNT:
		var path := path_for(i)
		if not FileAccess.file_exists(path): continue
		var file := FileAccess.open(path,FileAccess.READ)
		if file == null or file.get_length() > 8192: continue
		var parsed = JSON.parse_string(file.get_as_text())
		if valid(parsed) and parsed.events.size() <= EDITABLE_EVENTS:
			slots[i] = _editable(parsed)


func path_for(slot: int) -> String:
	return directory.path_join("voo_%d.json" % (slot+1))


func valid(plan: Variant) -> bool:
	if not plan is Dictionary: return false
	if plan.has("meteor") and not Meteor.valid_preset(plan.meteor): return false
	var bounds := {"version":[VERSION,VERSION],"origin":[0,PLACES.size()-1],"height":[75,2500],
			"speed":[54,130],"heading":[0,359],"weather":[0,5],"wind":[-12,12],"fuel":[0,200.6]}
	for field in bounds:
		var v = plan.get(field)
		if typeof(v) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(v): return false
		if v < bounds[field][0] or v > bounds[field][1]: return false
		if field in ["origin","weather"] and int(v) != v: return false
	if not plan.get("events") is Array or plan.events.size()>30: return false
	for event in plan.events:
		if not event is Array or event.size()!=2: return false
		if typeof(event[0]) not in [TYPE_FLOAT,TYPE_INT]: return false
		if not is_finite(event[0]) or event[0]<0 or event[0]>1800: return false
		if not event[1] is String or (event[1]!="" and not choices.has(StringName(event[1]))): return false
	return true


func _editable(plan: Dictionary) -> Dictionary:
	var p := plan.duplicate(true)
	p.origin = int(p.origin)
	p.weather = int(p.weather)
	while p.events.size()<EDITABLE_EVENTS: p.events.append([30.*(p.events.size()+1),""])
	return p


func edit(slot: int) -> Dictionary:
	if not slots[slot].is_empty(): return _editable(slots[slot])
	return _editable({"version":VERSION,"origin":0,"height":400,"speed":76,"heading":0,
		"weather":0,"wind":0,"fuel":125.,"events":[[8.,"partial"],[30.,"engine"]]})


func save(slot: int,plan: Dictionary) -> bool:
	if slot<0 or slot>=SLOT_COUNT or not valid(plan) or plan.events.size()!=EDITABLE_EVENTS: return false
	if write_enabled:
		var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
		if err != OK: return false
		var file := FileAccess.open(path_for(slot),FileAccess.WRITE)
		if file == null: return false
		file.store_string(JSON.stringify(plan,"  ") + "\n")
		file.flush()
		if file.get_error() != OK: return false
	slots[slot] = _editable(plan)
	return true


func select(index: int) -> void:
	touch_and_go = false
	if index < REPORTS.size():
		var record: Dictionary = REPORTS[index]
		touch_and_go = record.get("touch_and_go",false)
		title = record.title
		goal = record.goal
		active = record.plan.duplicate(true)
		key = "report-%d" % index
	else:
		var slot := index-REPORTS.size()
		title = "Cenário %02d" % (slot+1)
		goal = "Resolva a sequência de falhas e pare em segurança."
		active = edit(slot)
		key = "case-%d" % slot
	# Simultaneous changes run in the order shown in the editor.
	var queue: Array = active.events
	for i in range(1,queue.size()):
		var event: Array = queue[i]
		var j := i
		while j>0 and queue[j-1][0]>event[0]:
			queue[j] = queue[j-1]
			j -= 1
		queue[j] = event


func start(f,env) -> void:
	next_event = 0
	limit = 1.
	supply_off = false
	restricted = false
	env.select_sky(int(active.weather))
	env.wind_offset = Vector3(active.wind,0.,0.)
	var p: Vector2 = PLACES[int(active.origin)]
	var spawn := Vector3(p.x, env.ground(p.x,p.y)+active.height,p.y)
	f.reset(spawn,active.speed,active.heading,380. if touch_and_go else 0.,30 if touch_and_go else 0,active.fuel)


func rollout_tip(attempted: bool) -> String:
	if attempted: return "Potência insuficiente. Reduza a manete, freie e pare na pista de grama."
	return "Avance a manete para tentar arremeter ou reduza e freie para parar na pista."


func _rollout(sortie, demand: float) -> void:
	# Sintoma do relato, sem supor uma causa. A manete continua sob controle do jogador.
	var f = sortie.f
	if demand <= GO_AROUND_POWER:
		limit = 1.
	elif sortie.final_state.is_empty() and f.on_ground and f.touchdowns > 0 \
			and f.engine_running and demand > f.throttle:
		limit = GO_AROUND_POWER
		if not sortie.first_event:
			sortie.first_event = true
			sortie.events.append({"t":sortie.elapsed, "what":GO_AROUND_NOTICE})


func tick(sortie,command: Dictionary) -> Dictionary:
	if touch_and_go: _rollout(sortie,command.get("throttle",sortie.f.throttle))
	while next_event < active.events.size() and active.events[next_event][0] <= sortie.elapsed+.000001:
		var id := StringName(active.events[next_event][1])
		next_event += 1
		if id.is_empty(): continue
		if TRANSIENT.has(id):
			sortie.events.append({"t":sortie.elapsed, "what":TRANSIENT[id]})
			sortie.first_event = true
			match id:
				&"power_5": limit = .05
				&"rough": restricted = true
				&"dry_line": supply_off = true
				&"return_flow":
					supply_off = false
					limit = 1.
					restricted = false
		else:
			sortie.trigger(id)
	if supply_off or limit < 1. or restricted:
		# Apply delivery limits independently of the pilot's selected lever position.
		var altered := command.duplicate()
		var cap := limit
		if restricted: cap = minf(cap,.29+.12*sin(sortie.elapsed*6.91))
		altered.power_limit = cap
		if supply_off: altered.supply = false
		return altered
	return command
