# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Local recorder slots. The envelope allows previewing titles without
## decoding snapshots. Files carry data only, never nodes or object code.

const Recorder := preload("res://play/recorder.gd")
const Sortie := preload("res://play/sortie.gd")
const Checkpoint := preload("res://play/checkpoint.gd")
const DIRECTORY := "user://voos"
const DEMO := "res://art/flights/pedra.sdv"
const EXAMPLE := -1
const SLOTS := 6
const FORMAT := 1
const PHYSICS := "pt-sdv/2"
const MAGIC := 0x31564453
const HEADER_SIZE := 28
const MAX_INFO := 4096
const MAX_PLAIN := 32*1024*1024
const MAX_PACKED := 12*1024*1024
const RING := Recorder.CAPACITY+Recorder.HZ
# Counts grow independently during a storm. The bounds match hazards.gd.
const HAIL_LIMITS := {&"hail_dents_l":14,&"hail_dents_r":14,&"hail_glass":5,&"hail_recent":6}
const SCENE := [&"mission",&"origin",&"sky",&"custom_height",&"custom_speed",&"custom_failure",
	&"custom_delay",&"remaining_l",&"wind_offset",&"random_seed",&"random_failures",&"free_stone",&"meteor_mass"]
const PLAN := [&"active",&"title",&"goal",&"key",&"touch_and_go"]
var directory := DIRECTORY
var write_enabled := true
var error := ""


func path_for(slot: int) -> String:
	return DEMO if slot==EXAMPLE else directory.path_join("caixa_%02d.sdv" % (slot+1))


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
	var at := s.meteor.collision_s
	var incident := ""
	for ev in s.events:
		if ev.t*rec.HZ<rec.start or ev.t*rec.HZ>rec.end: continue
		if incident.is_empty() or absf(ev.t-at)<.04: incident = ev.what
	if rec._crash>=rec.start and incident.is_empty(): incident = "Impacto"
	return {"title":s.title(),"duration":(rec.end-rec.start)*rec.DT,"stamp":Time.get_datetime_string_from_system(false,true),
		"incident":incident,"result":s.final_state,"model":PHYSICS,"meteor":at>=rec.start*rec.DT and at<rec.end*rec.DT}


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
	if not data is Dictionary or data.get("model")!=PHYSICS: return {}
	for key in ["title","stamp","incident","result"]:
		if not data.get(key) is String or data[key].length()>128: return {}
	if not data.get("meteor") is bool or typeof(data.get("duration")) not in [TYPE_FLOAT,TYPE_INT]: return {}
	if data.duration<=0. or data.duration>=121.: return {}
	return {"info":data,"plain":plain,"packed":packed,"sum":checksum}


func describe(slot: int) -> Dictionary:
	if slot<EXAMPLE or slot>=SLOTS or not FileAccess.file_exists(path_for(slot)): return {}
	var file := FileAccess.open(path_for(slot),FileAccess.READ)
	var header := _header(file)
	return header.get("info",{"unavailable":true})


## Pack only the recorded commands. When the time window rolls over, the
## command just before start is needed to resume at the first visible tick.
static func _commands(rec: Recorder) -> PackedFloat64Array:
	var first := maxi(rec.start-1,0)
	var offset := first%RING
	var size := rec.end-first
	var n := rec.CHANNELS
	var result := rec._samples.slice(offset*n,mini(offset+size,RING)*n)
	if offset+size>RING: result.append_array(rec._samples.slice(0,(offset+size-RING)*n))
	return result


static func _pack(rec: Recorder) -> PackedByteArray:
	return var_to_bytes({"layout":rec._frame._fields,"scene":settings(rec._s),
		"first":rec.start,"last":rec.end,"crash":rec._crash,"marks":rec.marks,
		"frames":rec._checkpoints,"initial":rec._initial,"samples":_commands(rec),"actions":rec._events})


func save(slot: int,rec: Recorder,replace := false,stamp := "") -> bool:
	error = ""
	if not write_enabled or slot<0 or slot>=SLOTS: return _fail("Gravação indisponível.")
	if rec.end<=rec.start: return _fail("Voo sem dados para salvar.")
	var path := ProjectSettings.globalize_path(path_for(slot))
	if not replace and FileAccess.file_exists(path): return _fail("Já existe um voo neste espaço.")
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir())!=OK: return _fail("Pasta de voos indisponível.")
	var info := preview(rec)
	if not stamp.is_empty(): info.stamp = stamp
	var label := JSON.stringify(info).to_utf8_buffer()
	var raw := _pack(rec)
	if raw.size()>MAX_PLAIN or label.size()>MAX_INFO: return _fail("Gravação maior que o limite local.")
	var payload := raw.compress(FileAccess.COMPRESSION_ZSTD)
	if payload.is_empty() or payload.size()>MAX_PACKED: return _fail("Não foi possível compactar o voo.")
	# Write and check a sibling first. An incomplete save leaves the last
	# successful flight available, including on a full disk.
	var temp := path+".tmp"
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
	if not ok or DirAccess.rename_absolute(temp,path)!=OK:
		if FileAccess.file_exists(temp): DirAccess.remove_absolute(temp)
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
	return true


static func _valid(data: Dictionary,s: Sortie) -> bool:
	if not data.get("scene") is Dictionary or not _valid_scene(data.scene,s): return false
	for name in ["first","last","crash"]:
		if not data.get(name) is int: return false
	if data.first<0 or data.first%Recorder.HZ!=0 or data.last<=data.first or data.last-data.first>=RING: return false
	if data.crash!= -1 and (data.crash<data.first or data.crash>data.last): return false
	if not data.get("samples") is PackedFloat64Array or not data.get("initial") is Dictionary: return false
	if data.samples.size()!=(data.last-maxi(data.first-1,0))*Recorder.CHANNELS: return false
	for value in data.samples:
		if not is_finite(value): return false
	if not data.get("actions") is Dictionary: return false
	for t in data.actions:
		if not t is int or t<data.first or t>data.last or not data.actions[t] is Array: return false
		for fault in data.actions[t]:
			if not fault in Sortie.FAULTS: return false
	if not data.get("marks") is Array or data.marks.size()!=1+(data.last-data.first)/Recorder.HZ: return false
	for i in data.marks.size():
		var mark = data.marks[i]
		if not mark is Dictionary or mark.get("tick")!=data.first+i*Recorder.HZ: return false
		if not mark.get("height") is float or not mark.get("ias") is float: return false
	var frame := Checkpoint.new()
	frame.attach(s)
	if data.get("layout")!=frame._fields or not data.get("frames") is Dictionary: return false
	if data.frames.size()!=1+(data.last-data.first)/Recorder.SNAPSHOT_STRIDE: return false
	var shape := frame.capture()
	var hail_row := frame._objects.find(s.env.hazards)
	for t in range(data.first,data.last+1,Recorder.SNAPSHOT_STRIDE):
		var state = data.frames.get(t)
		if not state is Array or state.size()!=shape.size(): return false
		for i in shape.size():
			var row = state[i]
			var model: Array = shape[i]
			if not row is Array or row.size()!=model.size(): return false
			for j in row.size():
				if typeof(row[j])!=typeof(model[j]): return false
				if typeof(row[j])!=TYPE_PACKED_VECTOR4_ARRAY: continue
				var field: StringName = frame._fields[i][j]
				var values: PackedVector4Array = row[j]
				if i==hail_row and HAIL_LIMITS.has(field):
					if values.size()>HAIL_LIMITS[field]: return false
					for mark in values:
						if not mark.is_finite(): return false
				elif values.size()!=model[j].size(): return false
	return true


func restore(slot: int,rec: Recorder,s: Sortie) -> bool:
	error = ""
	if slot<EXAMPLE or slot>=SLOTS: return _fail("Voo desconhecido.")
	var file := FileAccess.open(path_for(slot),FileAccess.READ)
	var header := _header(file)
	if header.is_empty(): return _fail("Arquivo ausente ou de outra versão.")
	var payload := file.get_buffer(header.packed)
	file.close()
	if hash(payload)!=header.sum: return _fail("O arquivo está incompleto ou foi alterado.")
	var raw := payload.decompress(header.plain,FileAccess.COMPRESSION_ZSTD)
	if raw.size()!=header.plain: return _fail("Não foi possível ler a gravação.")
	var data: Variant = bytes_to_var(raw)
	if not data is Dictionary or not _valid(data,s): return _fail("A gravação não corresponde a esta versão.")
	# Nothing in the current session is changed until validation succeeds.
	apply_settings(s,data.scene)
	s.begin(s.mission)
	rec.begin(s,data.initial)
	rec.start = data.first
	rec.end = data.last
	rec._crash = data.crash
	rec.marks.assign(data.marks)
	rec._checkpoints = data.frames
	rec._events = data.actions
	var index := (maxi(rec.start-1,0)%RING)*rec.CHANNELS
	var total := RING*rec.CHANNELS
	rec._samples.fill(0.)
	var block: PackedFloat64Array = data.samples
	for n in block.size():
		rec._samples[index] = block[n]
		index += 1
		if index==total: index = 0
	rec.practice = true
	rec.seek(rec.end)
	return true
