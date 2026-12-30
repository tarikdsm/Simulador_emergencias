extends RefCounted
## Comandos a 120 Hz e quatro estados por segundo. O anel habitual de
## dois minutos só cresce se o acidente exigir acompanhamento.
## A revisão usa o mesmo modelo e repete até 29 passos por busca.
const Sortie = preload("res://play/sortie.gd")
const Checkpoint = preload("res://play/checkpoint.gd")
const OccupantTrace := preload("res://play/occupant_trace.gd")
const ContactTrace := preload("res://play/contact_trace.gd")
const HZ := 120
const SNAPSHOT_STRIDE := HZ >> 2
const DT := 1./HZ
const CAPACITY := HZ*120
const AFTER_CRASH := 60*HZ
const FOLLOW_UP := 180*HZ
const RING := CAPACITY+HZ
const LONG_RING := RING+FOLLOW_UP-AFTER_CRASH
const CHANNELS := 9
const RATES := [.25,.5,1.,2.]
var trace := OccupantTrace.new(RING,HZ)
var contacts := ContactTrace.new()
var _ring := RING
var _origin := 0
var start := 0
var end := 0
var tick := 0
var rate := 2
var playing := false
var practice := false
var marks: Array[Dictionary] = []
var current := {}
# Preserves brief contacts when a drawn frame spans several simulation steps.
# Do not emit these while rebuilding an arbitrary point on the timeline.
var advanced_events: Array[Dictionary] = []
var _samples := PackedFloat64Array()
var _checkpoints := {}
var _events := {}
var _frame := Checkpoint.new()
var _s: Sortie
var _live: Array = []
var _advance := 0.
var _seek_tick := -1
var _crash := -1
var _initial := {}


func begin(session: Sortie,command: Dictionary) -> void:
	advanced_events.clear()
	_s = session
	start = 0
	end = 0
	_crash = -1
	practice = false
	playing = false
	_live.clear()
	_checkpoints.clear()
	_events.clear()
	marks.clear()
	_initial = command.duplicate()
	_ring = RING
	_origin = 0
	_samples.resize(_ring*CHANNELS)
	_frame.attach(session)
	trace.begin(session.f.occupant,_ring)
	contacts.clear()
	_save_frame()


func _save_frame() -> void:
	_checkpoints[end] = _frame.capture()
	# Keep graph sampling and eviction aligned to whole seconds.
	if end % HZ != 0: return
	marks.append({"tick":end,"height":_s.f.agl_m,"ias":_s.f.ias_kt})
	if end-start>=_ring: _drop_second()


func _drop_second() -> void:
	for at in range(start,start+HZ,SNAPSHOT_STRIDE):
		_checkpoints.erase(at)
	marks.pop_front()
	start += HZ
	_seed_pulse()
	contacts.discard_before(start)
	for when in _events.keys():
		if when < start: _events.erase(when)


## Inclui o comando imediatamente anterior ao primeiro estado visível.
## Assim a prática pode começar mesmo depois da volta do anel.
func command_block() -> PackedFloat64Array:
	return command_slice(maxi(start-1,0),end)


## Cópia independente desde first até o comando anterior a limit.
## Sem alocar o restante do anel, mesmo se o intervalo der a volta.
func command_slice(first: int,limit: int) -> PackedFloat64Array:
	if first<maxi(start-1,0) or limit>end or limit<=first: return PackedFloat64Array()
	var offset := (first-_origin)%_ring
	var size := limit-first
	var result := _samples.slice(offset*CHANNELS,mini(offset+size,_ring)*CHANNELS)
	if offset+size>_ring: result.append_array(_samples.slice(0,(offset+size-_ring)*CHANNELS))
	return result


## O bloco do arquivo já está em ordem temporal. A origem conserva
## os índices absolutos sem copiar cada comando para outro endereço.
func install_samples(commands: PackedFloat64Array, rows: PackedFloat32Array, extended: bool) -> void:
	_origin = maxi(start-1,0)
	_ring = LONG_RING if extended else RING
	_samples = commands.duplicate()
	_samples.resize(_ring*CHANNELS)
	trace.install(start,end,rows,_ring)
	_seed_pulse()


func _seed_pulse() -> void:
	# A janela do primeiro passo pode começar antes do histórico visível.
	# Extrair apenas os valores gravados, sem mover o cursor da revisão.
	var row := _frame._objects.find(_s.f.occupant)
	var fields := _frame._fields[row]
	var data: Array = _checkpoints[start][row]
	trace.seed_pulse(start,data[fields.find(&"_head")],data[fields.find(&"_chest")])


func _resize(next: int) -> void:
	var first := maxi(start-1,0)
	if first!=_origin:
		_samples = command_block()
		_origin = first
	_ring = next
	_samples.resize(_ring*CHANNELS)
	trace.resize_window(start,end,_ring)


func manual(fault: StringName) -> void:
	if not _events.has(end): _events[end] = []
	_events[end].append(fault)


func record(c: Dictionary) -> void:
	if _crash>=0 and end-_crash>=(FOLLOW_UP if _ring==LONG_RING else AFTER_CRASH): return
	var index := ((end-_origin)%_ring)*CHANNELS
	_samples[index] = c.pitch
	_samples[index+1] = c.roll
	_samples[index+2] = c.yaw
	_samples[index+3] = c.throttle
	_samples[index+4] = c.brake
	_samples[index+5] = c.flaps
	_samples[index+6] = c.trim
	_samples[index+7] = c.mixture
	_samples[index+8] = int(c.assisted) + 2*int(c.fuel) + 4*int(c.ignition) + 8*int(c.pump) \
			+ 16*int(c.pitot_heat) + 32*int(c.starter) + 64*int(c.auto_rudder)
	end += 1
	if _s.f.crashed and _crash < 0: _crash = end
	if end % SNAPSHOT_STRIDE == 0: _save_frame()
	if not _s.f.events.is_empty(): contacts.add(end,_s.f.events)
	trace.record(start,end,_s.f.occupant)
	# No primeiro minuto ainda vale o anel normal. Só então reservar
	# espaço para manter a colisão e um eventual desfecho tardio.
	if _crash>=0 and end-_crash==AFTER_CRASH and OccupantTrace.evolving(trace.block(end-1,end),1):
		_resize(LONG_RING)


func _read(at: int) -> Dictionary:
	if at < 0: return _initial.duplicate()
	var i := ((at-_origin)%_ring)*CHANNELS
	var bits := int(_samples[i+8])
	return {"pitch":_samples[i],"roll":_samples[i+1],"yaw":_samples[i+2],
		"throttle":_samples[i+3],"brake":_samples[i+4],"flaps":_samples[i+5],
		"trim":_samples[i+6],"mixture":_samples[i+7],"assisted":bool(bits&1),
		"fuel":bool(bits&2),"ignition":bool(bits&4),"pump":bool(bits&8),
		"pitot_heat":bool(bits&16),"starter":bool(bits&32),"auto_rudder":bool(bits&64)}


func context_tick(at: int) -> int:
	if at<start or at>end: return -1
	var i := contacts.previous(at,HZ*3/2)
	return contacts.ticks[i] if i>=0 else -1


func context_at(at: int) -> String:
	if at<start or at>end: return ""
	return contacts.label(contacts.previous(at,HZ*3/2))


func contact_ticks() -> PackedInt32Array:
	return contacts.ticks.duplicate()


func default_tick() -> int:
	return maxi(start,(_crash if _crash>=0 else end)-10*HZ)


func open(at := -1) -> void:
	_live = _frame.capture()
	playing = false
	rate = 2
	seek(at if at>=0 else default_tick())


func velocity_history() -> PackedVector3Array:
	# Extrair apenas sob demanda na caixa-preta. Nunca restaurar
	# um quadro nem repassar comandos para desenhar o gráfico.
	var row := _frame._objects.find(_s.f)
	var fields := _frame._fields[row]
	var column := fields.find(&"velocity")
	var centre := fields.find(&"cg_local")
	var rotation := fields.find(&"basis")
	var spin := fields.find(&"omega")
	var curve := PackedVector3Array()
	for at in range(start,end+1,SNAPSHOT_STRIDE):
		var state: Array = _checkpoints[at][row]
		var v: Vector3 = state[column]
		var cg: Vector3 = state[centre]
		if cg!=Vector3.ZERO:
			var r: Basis = state[rotation]
			var w: Vector3 = state[spin]
			v += r*w.cross(cg)
		curve.append(Vector3((at-start)*DT,Vector2(v.x,v.z).length(),v.y))
	return curve


func seek(target: int) -> void:
	_seek(target,false)


## Reaproveita apenas buscas consecutivas no mesmo intervalo de 0,25 s.
## Após reproduzir, reconstruir primeiro a partir do estado gravado.
func scrub(target: int) -> void:
	_seek(target,tick==_seek_tick and not _live.is_empty())


func _seek(target: int,reuse: bool) -> void:
	advanced_events.clear()
	_advance = 0.
	var wanted := clampi(target,start,end)
	var base := wanted - wanted%SNAPSHOT_STRIDE
	if not reuse or tick<base or tick>wanted:
		tick = base
		_frame.restore(_checkpoints[tick])
		current = _read(tick-1)
	while tick < wanted: _step()
	_seek_tick = tick


func _step() -> void:
	if _events.has(tick):
		for fault in _events[tick]: _s.trigger(fault)
	current = _read(tick)
	_s.step(DT,current)
	tick += 1


func advance(dt: float) -> void:
	advanced_events.clear()
	if not playing: return
	_advance += dt*HZ*RATES[rate]
	var count := mini(floori(_advance),end-tick)
	_advance -= count
	for _i in count:
		_step()
		if not _s.f.events.is_empty(): advanced_events.append_array(_s.f.events)
	if tick >= end: playing = false


func exit() -> void:
	advanced_events.clear()
	playing = false
	_frame.restore(_live)
	_live.clear()


func take_over() -> Dictionary:
	advanced_events.clear()
	playing = false
	practice = true
	_live.clear()
	end = tick
	trace.truncate(end)
	contacts.truncate(end)
	if _ring==LONG_RING:
		while end-start>=RING: _drop_second()
		_resize(RING)
	_crash = -1
	for at in _checkpoints.keys():
		if at > end: _checkpoints.erase(at)
	for at in _events.keys():
		if at >= end: _events.erase(at)
	while marks.size() and marks[-1].tick > end: marks.pop_back()
	return current.duplicate()
