# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Local recorder slots. The envelope allows previewing titles without
## decoding snapshots. Files carry data only, never nodes or object code.

const Recorder := preload("res://play/recorder.gd")
const Sortie := preload("res://play/sortie.gd")
const Checkpoint := preload("res://play/checkpoint.gd")
const DIRECTORY := "user://voos"
const DEMO := "res://art/flights/pedra.sdv"
const DEMOS := [DEMO,"res://art/flights/mergulho.sdv","res://art/flights/fumaca.sdv","res://art/flights/queda.sdv"]
enum Demo { LANDING, DIVE, SMOKE, CRASH }
const DIVE_REFERENCE := 7*Recorder.HZ
const DIVE_MINIMUM := 1349
const EXAMPLE := -1
const SLOTS := 6
const FORMAT := 1
const PHYSICS := "pt-sdv/5"
const MAGIC := 0x31564453
const HEADER_SIZE := 28
const MAX_INFO := 4096
const MAX_PLAIN := 32*1024*1024
const MAX_PACKED := 12*1024*1024
const RING := Recorder.RING
# Counts grow independently during a storm. The bounds match hazards.gd.
const HAIL_LIMITS := {&"hail_dents_l":14,&"hail_dents_r":14,&"hail_glass":5,&"hail_recent":6}
const SCENE := [&"mission",&"origin",&"sky",&"custom_height",&"custom_speed",&"custom_failure",
	&"custom_delay",&"remaining_l",&"wind_offset",&"random_seed",&"random_failures",&"free_stone",&"meteor_mass",&"free_air"]
const PLAN := [&"active",&"title",&"goal",&"key",&"touch_and_go"]
var directory := DIRECTORY
var demo := Demo.LANDING
var write_enabled := true
var error := ""


func path_for(slot: int) -> String:
	return DEMOS[demo] if slot==EXAMPLE else directory.path_join("caixa_%02d.sdv" % (slot+1))


static func settings(s: Sortie) -> Dictionary:
	var config := {}
	for key in SCENE: config[key] = s.get(key)
	config.plan = {}
	for key in PLAN: config.plan[key] = s.cases.get(key)
	return config.duplicate(true)


static func apply_settings(s: Sortie,config: Dictionary) -> void:
	for key in SCENE: s.set(key,config[key])
	for key in PLAN: s.cases.set(key,config.plan[key])


static func preview(rec: Recorder) -> Dictionary:
	var s := rec._s
	# A avaliação do ocupante pode continuar depois de fechar a janela
	# gravada. A prévia pertence ao último passo presente no arquivo.
	var row := rec.trace.values(rec.end)
	var state := int(row[Recorder.OccupantTrace.STATE])
	var cause := int(row[Recorder.OccupantTrace.CAUSE])
	var label: String = Sortie.Flight.Occupant.STATUS[state]
	if cause>0: label += "  ·  "+Sortie.Flight.Occupant.CAUSES[cause]
	var at := s.meteor.collision_s
	var incident := ""
	for ev in s.events:
		if ev.t*rec.HZ<rec.start or ev.t*rec.HZ>rec.end: continue
		if incident.is_empty() or absf(ev.t-at)<.04: incident = ev.what
	if rec._crash>=rec.start and incident.is_empty(): incident = "Impacto"
	return {"title":s.title(),"duration":(rec.end-rec.start)*rec.DT,"stamp":Time.get_datetime_string_from_system(false,true),
		"incident":incident,"result":s.final_state,"pilot":label,"model":PHYSICS,"meteor":at>=rec.start*rec.DT and at<rec.end*rec.DT}


func _fail(reason: String) -> bool:
	error = reason
	return false


func _header(file: FileAccess) -> Dictionary:
	if not file or file.get_length()<HEADER_SIZE or file.get_32()!=MAGIC: return {}
	if file.get_32()!=FORMAT: return {}
	var size := file.get_32()
	var label_sum := file.get_32()
	var plain := file.get_32()
	var packed := file.get_32()
	var checksum := file.get_32()
	if size<=0 or size>MAX_INFO or plain<=0 or plain>MAX_PLAIN or packed<=0 or packed>MAX_PACKED: return {}
	if file.get_length()!=HEADER_SIZE+size+packed: return {}
	var bytes := file.get_buffer(size)
	if hash(bytes)!=label_sum: return {}
	var data: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not data is Dictionary or not data.get("model") is String or data.model!=PHYSICS: return {}
	for key in ["title","stamp","incident","result"]:
		if not data.get(key) is String or data[key].length()>128: return {}
	if data.has("pilot") and (not data.pilot is String or data.pilot.length()>64): return {}
	if not data.get("meteor") is bool or typeof(data.get("duration")) not in [TYPE_FLOAT,TYPE_INT]: return {}
	if data.duration<=0. or data.duration>=Recorder.LONG_RING*Recorder.DT: return {}
	return {"info":data,"plain":plain,"packed":packed,"sum":checksum}


func describe(slot: int) -> Dictionary:
	if slot<EXAMPLE or slot>=SLOTS or not FileAccess.file_exists(path_for(slot)): return {}
	var file := FileAccess.open(path_for(slot),FileAccess.READ)
	var header := _header(file)
	return header.get("info",{"unavailable":true})


## Os quadros completos são imutáveis. Isolar o índice e todos os dados
## que podem mudar quando a prática é retomada ou o voo é reiniciado.
static func _content(rec: Recorder) -> Dictionary:
	return {"layout":rec._frame._fields.duplicate(true),"scene":settings(rec._s),
		"first":rec.start,"last":rec.end,"crash":rec._crash,"marks":rec.marks.duplicate(true),
		"frames":rec._checkpoints.duplicate(),"initial":rec._initial.duplicate(true),
		"samples":rec.command_block(),"actions":rec._events.duplicate(true),
		"occupant_hz":Recorder.HZ,"occupant":rec.trace.block(rec.start,rec.end),
		"contacts":[rec.contacts.ticks.duplicate(),rec.contacts.codes.duplicate()]}


static func _pack(rec: Recorder) -> PackedByteArray:
	return var_to_bytes(_content(rec))


func save(slot: int,rec: Recorder,replace := false,stamp := "") -> bool:
	var request := {}
	return _prepare(request,slot,rec,replace,stamp) and _publish(request)


func _prepare(request: Dictionary,slot: int,rec: Recorder,replace: bool,stamp: String) -> bool:
	error = ""
	if not write_enabled or slot<0 or slot>=SLOTS: return _fail("Gravação indisponível.")
	if rec.end<=rec.start: return _fail("Voo sem dados para salvar.")
	var path := ProjectSettings.globalize_path(path_for(slot))
	if not replace and FileAccess.file_exists(path): return _fail("Já existe um voo neste espaço.")
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir())!=OK: return _fail("Pasta de voos indisponível.")
	var info := preview(rec)
	if not stamp.is_empty(): info.stamp = stamp
	request.path = path
	request.previous = _existing(path) if replace else {}
	request.label = JSON.stringify(info).to_utf8_buffer()
	request.data = _content(rec)
	return true


func _existing(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var current := FileAccess.open(path,FileAccess.READ)
	return {"header":_header(current),"stamp":FileAccess.get_modified_time(path),
		"length":current.get_length() if current else -1}


func _publish(request: Dictionary,allowed := Callable()) -> bool:
	if allowed.is_valid() and not allowed.call(false): return false
	var path: String = request.path
	var label: PackedByteArray = request.label
	var raw := var_to_bytes(request.data)
	if allowed.is_valid() and not allowed.call(false): return false
	if raw.size()>MAX_PLAIN or label.size()>MAX_INFO: return _fail("Gravação maior que o limite local.")
	var payload := raw.compress(FileAccess.COMPRESSION_ZSTD)
	if payload.is_empty() or payload.size()>MAX_PACKED: return _fail("Não foi possível compactar o voo.")
	# Write and check a sibling first. An incomplete save leaves the last
	# successful flight available, including on a full disk.
	if allowed.is_valid() and not allowed.call(false): return false
	var temp := path+".%d-%d.tmp" % [OS.get_process_id(),Time.get_ticks_usec()]
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if not file: return _fail("Não foi possível criar o arquivo.")
	for n in [MAGIC,FORMAT,label.size(),hash(label),raw.size(),payload.size(),hash(payload)]:
		file.store_32(n)
	file.store_buffer(label)
	file.store_buffer(payload)
	file.flush()
	var ok := file.get_error()==OK and file.get_length()==HEADER_SIZE+label.size()+payload.size()
	file.close()
	if ok:
		file = FileAccess.open(temp,FileAccess.READ)
		var h := _header(file)
		ok = not h.is_empty() and hash(file.get_buffer(h.packed))==h.sum
		if file: file.close()
	var changed: bool = request.previous!=_existing(path)
	if not ok or changed or (allowed.is_valid() and not allowed.call(true)) or DirAccess.rename_absolute(temp,path)!=OK:
		if FileAccess.file_exists(temp): DirAccess.remove_absolute(temp)
		if changed: return _fail("O espaço mudou. Confira o voo antes de salvar novamente.")
		return _fail("Não foi possível concluir a gravação.")
	return true


static func _valid_scene(config: Dictionary,s: Sortie) -> bool:
	if not config.get("plan") is Dictionary: return false
	for key in SCENE:
		if typeof(config.get(key))!=typeof(s.get(key)): return false
		if typeof(config[key])==TYPE_FLOAT and not is_finite(config[key]): return false
	for key in PLAN:
		if typeof(config.plan.get(key))!=typeof(s.cases.get(key)): return false
	if config.mission<Sortie.CASE or config.mission>=Sortie.MISSION.size(): return false
	if config.mission==Sortie.CASE and not s.cases.valid(config.plan.active): return false
	if config.sky<0 or config.sky>=Sortie.WEATHER.size() or config.origin<0 or config.origin>=Sortie.LOCATIONS.size(): return false
	if config.custom_failure< -1 or config.custom_failure>=Sortie.FAULTS.size(): return false
	if not config.free_stone.is_empty() and not Sortie.Meteor.valid_preset(config.free_stone): return false
	if not Sortie.Flight.Air.valid(config.free_air): return false
	return true


## A janela longa só é válida após o
## minuto inicial de acompanhamento, com evidência nos próprios sensores.
static func _extended(data: Dictionary) -> bool:
	return data.crash>=0 and data.last-data.crash>Recorder.AFTER_CRASH


static func _valid(data: Dictionary,s: Sortie) -> bool:
	if not data.get("scene") is Dictionary or not _valid_scene(data.scene,s): return false
	for name in ["first","last","crash"]:
		if not data.get(name) is int: return false
	if data.first<0 or data.first%Recorder.HZ!=0 or data.last<=data.first: return false
	if data.crash!= -1 and (data.crash<data.first or data.crash>data.last): return false
	var extended := _extended(data)
	var limit := Recorder.LONG_RING if extended else RING
	if data.last-data.first>=limit: return false
	if not data.get("occupant_hz") is int or data.occupant_hz!=Recorder.HZ: return false
	if not Recorder.OccupantTrace.valid(data.get("occupant"),data.last-data.first+1): return false
	if data.has("contacts") and not Recorder.ContactTrace.valid(data.contacts,data.first,data.last): return false
	if extended:
		if data.last-data.crash>Recorder.FOLLOW_UP: return false
		var decision: int = data.crash-data.first+Recorder.AFTER_CRASH
		if decision>=RING or not Recorder.OccupantTrace.evolving(data.occupant,decision): return false
	if not data.get("samples") is PackedFloat64Array or not data.get("initial") is Dictionary: return false
	if data.samples.size()!=(data.last-maxi(data.first-1,0))*Recorder.CHANNELS: return false
	var samples: PackedFloat64Array = data.samples
	for value: float in samples:
		if not is_finite(value): return false
	if not data.get("actions") is Dictionary: return false
	for t in data.actions:
		if not t is int or t<data.first or t>data.last or not data.actions[t] is Array: return false
		for fault in data.actions[t]:
			if not fault in Sortie.FAULTS: return false
	if not data.get("marks") is Array or data.marks.size()!=1+(data.last-data.first)/Recorder.HZ: return false
	for i in data.marks.size():
		var mark = data.marks[i]
		if not mark is Dictionary or not mark.get("tick") is int or mark.tick!=data.first+i*Recorder.HZ: return false
		if not mark.get("height") is float or not mark.get("ias") is float: return false
		if not is_finite(mark.height) or not is_finite(mark.ias): return false
	var frame := Checkpoint.new()
	frame.attach(s)
	if not data.get("layout") is Array or data.layout!=frame._fields or not data.get("frames") is Dictionary: return false
	if data.frames.size()!=1+(data.last-data.first)/Recorder.SNAPSHOT_STRIDE: return false
	return _valid_frames(data,frame,s)


static func _valid_frames(data: Dictionary, frame: Checkpoint, s: Sortie) -> bool:
	var shape := frame.capture()
	var hail_row := frame._objects.find(s.env.hazards)
	var seat_row := frame._objects.find(s.f.occupant)
	var seat := Sortie.Flight.Occupant.new()
	var sample := Recorder.OccupantTrace.new(1,Recorder.HZ)
	var series: PackedFloat32Array = data.occupant
	var fields: Array[StringName] = []
	fields.assign(frame._fields[seat_row])
	# O arranjo é fixo entre os instantes. Examinar os tipos esperados uma vez.
	var vectors: Array[PackedInt32Array] = []
	var types: Array[PackedInt32Array] = []
	for i in shape.size():
		var model: Array = shape[i]
		var tags := PackedInt32Array()
		var columns := PackedInt32Array()
		for j in model.size():
			var kind := typeof(model[j])
			tags.append(kind)
			if kind==TYPE_PACKED_VECTOR4_ARRAY and i!=seat_row: columns.append(j)
		vectors.append(columns)
		types.append(tags)
	for k: int in data.frames.size():
		var delta := k*Recorder.SNAPSHOT_STRIDE
		var state = data.frames.get(data.first+delta)
		if not state is Array or state.size()!=shape.size(): return false
		for i in shape.size():
			if not state[i] is Array: return false
			var row: Array = state[i]
			var tags := types[i]
			if row.size()!=tags.size(): return false
			for j in tags.size():
				if typeof(row[j])!=tags[j]: return false
			for j: int in vectors[i]:
				var key: StringName = frame._fields[i][j]
				var values: PackedVector4Array = row[j]
				if i==hail_row and HAIL_LIMITS.has(key):
					if values.size()>HAIL_LIMITS[key]: return false
					for mark in values:
						if not mark.is_finite(): return false
				elif values.size()!=shape[i][j].size(): return false
		var pose: Array = state[seat_row]
		for j in fields.size():
			var value: Variant = pose[j]
			if not Sortie.Flight.Occupant.valid_field(fields[j],value): return false
			seat.set(fields[j],value)
		# Reusar o mesmo empacotamento da gravação, inclusive o arredondamento
		# para 32 bits. A série e o estado precisam contar o mesmo voo.
		sample.begin(seat)
		var pos := delta*Recorder.OccupantTrace.CHANNELS
		if sample.values(0)!=series.slice(pos,pos+Recorder.OccupantTrace.CHANNELS): return false
	return true


func _read_error(reason: String) -> Dictionary:
	error = reason
	return {}


func read_packet(slot: int) -> Dictionary:
	error = ""
	if slot<EXAMPLE or slot>=SLOTS: return _read_error("Voo desconhecido.")
	var file := FileAccess.open(path_for(slot),FileAccess.READ)
	var header := _header(file)
	if header.is_empty(): return _read_error("Arquivo ausente ou de outra versão.")
	var payload := file.get_buffer(header.packed)
	file.close()
	if hash(payload)!=header.sum: return _read_error("O arquivo está incompleto ou foi alterado.")
	return {"header":header,"payload":payload}


## Conferir os mesmos bytes após uma leitura em segundo plano. O arquivo
## pode ter sido alterado ou truncado enquanto a simulação era reconstruída.
func same_packet(slot: int,packet: Dictionary) -> bool:
	var file := FileAccess.open(path_for(slot),FileAccess.READ)
	var header := _header(file)
	if header.is_empty() or header!=packet.header: return false
	var payload: PackedByteArray = packet.payload
	return file.get_buffer(header.packed)==payload


func decode_packet(packet: Dictionary,s: Sortie,interrupted := Callable()) -> Dictionary:
	if packet.is_empty(): return {}
	var payload: PackedByteArray = packet.payload
	var raw := payload.decompress(packet.header.plain,FileAccess.COMPRESSION_ZSTD)
	if raw.size()!=packet.header.plain: return _read_error("Não foi possível ler a gravação.")
	if interrupted.is_valid() and interrupted.call(): return {}
	var data: Variant = bytes_to_var(raw)
	if interrupted.is_valid() and interrupted.call(): return {}
	if not data is Dictionary or not _valid(data,s): return _read_error("A gravação não corresponde a esta versão.")
	return data


func restore(slot: int,rec: Recorder,s: Sortie) -> bool:
	var data := decode_packet(read_packet(slot),s)
	if data.is_empty(): return false
	install(data,rec,s)
	return true


## Só alterar o voo em uso após validar a gravação inteira.
static func install(data: Dictionary,rec: Recorder,s: Sortie,final: Array = []) -> void:
	apply_settings(s,data.scene)
	s.begin(s.mission)
	rec.begin(s,data.initial)
	rec.start = data.first
	rec.end = data.last
	rec._crash = data.crash
	rec.marks.assign(data.marks)
	rec._checkpoints = data.frames
	rec._events = data.actions
	if data.has("contacts"):
		rec.contacts.ticks = data.contacts[0]
		rec.contacts.codes = data.contacts[1]
	rec.install_samples(data.samples,data.occupant,_extended(data))
	rec.practice = true
	if final.is_empty():
		rec.seek(rec.end)
	else:
		# A cópia de trabalho já reproduziu o trecho após o último quadro.
		rec._frame.restore(final)
		rec.tick = rec.end
		rec.current = rec._read(rec.end-1)
		rec._seek_tick = rec.tick
		rec._advance = 0.
