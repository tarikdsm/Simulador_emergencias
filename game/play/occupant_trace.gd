# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Telemetria do ocupante. A caixa-preta conserva cada amostra de voo,
## inclusive a anterior ao primeiro comando. Consultar ou exportar uma
## série não reposiciona o cursor da gravação nem repete a simulação.
const Seat := preload("res://sim/occupant.gd")
const CHANNELS := 54
const RADIATION := 28
const OVERLOAD := 36
const COLD := 40
const STATE := 44
const CAUSE := 45
const BURNS := 46
const EVENTS := 47
const THERMAL := 48
const PULSE_FIELDS := ["pulso_impacto","pulso_regiao","pulso_janela_ms"]
const REGIONS := ["cabeca","pescoco","torax","pelve","pe_esquerdo","pe_direito"]
const EXTRA := ["cabine_pa","cabine_k","oxigenio_pa","fumaca_mg_m3","radiacao_w_m2",
	"pescoco_fx_n","pescoco_fy_n","pescoco_fz_n","pescoco_momento_nm","indice_cabeca","torax_25ms_g",
	"trauma","sobrecarga","privacao_o2","dose_fumaca","imersao_s","dose_frio","exposicao_s",
	"inconsciente_s","desmaios","estado_id","causa_id","mascara_queimaduras","mascara_eventos"]

var status := ""
var path := ""
var _hz: int
var _capacity: int
var _first := 0
var _last := -1
var _origin := 0
var _data := PackedFloat32Array()
var _task := -1
var _job: Export
var _previous_flight := false
var _seed_at := -1
var _seed_head := Vector4.ZERO
var _seed_chest := Vector3.ZERO


func _init(capacity: int, hz: int) -> void:
	_capacity = capacity
	_hz = hz


func begin(seat: Seat, capacity := 0) -> void:
	# A cópia em segundo plano pertence ao voo que iniciou a escrita.
	# Não esperar pela tarefa nem publicar seu resultado no novo relatório.
	_previous_flight = _task>=0
	status = "Concluindo a exportação do voo anterior…" if _previous_flight else ""
	path = ""
	if capacity>0: _capacity = capacity
	_data.resize(_capacity*CHANNELS)
	_origin = 0
	seed_pulse(0,seat._head,seat._chest)
	record(0,0,seat)


## O primeiro marco conserva as janelas mesmo quando o início da série
## avança. Copiar dois vetores não adota o estado vivo do piloto.
func seed_pulse(at: int, head: Vector4, chest: Vector3) -> void:
	_seed_at = at
	_seed_head = head
	_seed_chest = chest


func record(first: int, at: int, seat: Seat) -> void:
	_first = first
	_last = at
	var dst := ((at-_origin)%_capacity)*CHANNELS
	for i in Seat.COUNT:
		var a := seat.sensors[i]
		var k := dst+4*i
		_data[k] = a.x
		_data[k+1] = a.y
		_data[k+2] = a.z
		_data[k+3] = a.w
		_data[dst+THERMAL+i] = seat.peaks[i].w
	_data[dst+24] = seat.cabin_pa
	_data[dst+25] = seat.cabin_k
	_data[dst+26] = seat.oxygen_pa
	_data[dst+27] = seat.smoke_mg_m3
	_data[dst+RADIATION] = seat.heat_w_m2
	_data[dst+29] = seat.neck_force_n.x
	_data[dst+30] = seat.neck_force_n.y
	_data[dst+31] = seat.neck_force_n.z
	_data[dst+32] = seat.neck_moment_nm
	_data[dst+33] = seat.head_index
	_data[dst+34] = seat.chest_25
	_data[dst+35] = seat.trauma
	_data[dst+OVERLOAD] = seat.overload
	_data[dst+37] = seat.deprivation
	_data[dst+38] = seat.fumes
	_data[dst+39] = seat.immersion
	_data[dst+COLD] = seat.cold
	_data[dst+41] = seat.exposure_s
	_data[dst+42] = seat.blackout_s
	_data[dst+43] = seat.blackout_count
	_data[dst+STATE] = seat.state
	_data[dst+CAUSE] = seat.cause
	_data[dst+BURNS] = seat.burn_mask
	_data[dst+EVENTS] = seat._recorded


func truncate(at: int) -> void:
	_last = at


func values(at: int) -> PackedFloat32Array:
	if at<_first or at>_last: return PackedFloat32Array()
	var pos := ((at-_origin)%_capacity)*CHANNELS
	return _data.slice(pos,pos+CHANNELS)


func load_g(at: int, region: int) -> float:
	if region<0 or region>=Seat.COUNT or at<_first or at>_last: return 0.
	var pos := ((at-_origin)%_capacity)*CHANNELS+4*region
	return Vector3(_data[pos],_data[pos+1],_data[pos+2]).length()


## Uma cópia contígua em ordem temporal, mesmo após a volta do anel.
func block(first: int, last: int) -> PackedFloat32Array:
	if first<_first or last>_last or first>last: return PackedFloat32Array()
	var src := ((first-_origin)%_capacity)*CHANNELS
	var end := src+(last-first+1)*CHANNELS
	var result := _data.slice(src,mini(end,_data.size()))
	if end>_data.size(): result.append_array(_data.slice(0,end-_data.size()))
	return result


## Chamado só depois de validar o arquivo inteiro. A primeira amostra
## lida ocupa a posição zero e continua servindo de origem após ramificar.
func install(first: int, last: int, rows: PackedFloat32Array, capacity := 0) -> void:
	if capacity>0: _capacity = capacity
	_seed_at = -1
	_origin = first
	_first = first
	_last = last
	_data = rows.duplicate()
	_data.resize(_capacity*CHANNELS)


func resize_window(first: int, last: int, capacity: int) -> void:
	if first!=_origin:
		_data = block(first,last)
		_origin = first
	_first = first
	_last = last
	_capacity = capacity
	_data.resize(_capacity*CHANNELS)


## No fim do primeiro minuto, seguir um ocupante inconsciente ou com
## exposição ativa. Comparar as doses já calculadas evita replicar os
## limiares da simulação e ignora lesões antigas que não evoluem.
static func evolving(rows: PackedFloat32Array, index: int) -> bool:
	if index<=0 or (index+1)*CHANNELS>rows.size(): return false
	var p := index*CHANNELS
	if rows[p+STATE]==Seat.State.DEAD: return false
	if rows[p+STATE]==Seat.State.UNCONSCIOUS or rows[p+RADIATION]>0.: return true
	for i in range(OVERLOAD,COLD+1): # carga, privação, fumaça, imersão, frio
		if rows[p+i]>rows[p+i-CHANNELS]: return true
	for i in range(THERMAL,CHANNELS): # doses térmicas
		if rows[p+i]>rows[p+i-CHANNELS]: return true
	return false


static func valid(rows: Variant, count: int) -> bool:
	if count<=0 or not rows is PackedFloat32Array or rows.size()!=count*CHANNELS: return false
	var data: PackedFloat32Array = rows
	for n: float in data:
		if not is_finite(n): return false
	for p in range(0,data.size(),CHANNELS):
		for i in Seat.COUNT:
			if data[p+4*i+3]<=0. or data[p+THERMAL+i]<0.: return false
		if data[p+24]<0. or data[p+25]<=0. or data[p+26]<0. or data[p+26]>data[p+24]: return false
		if data[p+27]<0. or data[p+RADIATION]<0.: return false
		for i in range(p+32,p+48):
			if data[i]<0.: return false
		for i in range(p+43,p+48):
			if data[i]!=floorf(data[i]): return false
		if data[p+STATE]>=Seat.STATUS.size() or data[p+CAUSE]>=Seat.CAUSES.size(): return false
		if data[p+BURNS]>=(1<<Seat.COUNT) or data[p+EVENTS]>=(1<<Seat.EVENTS.size()): return false
	return true


class Export:
	var folder := ""
	var path := ""
	var error := ""
	var first: int
	var hz: int
	var rows: PackedFloat32Array
	var origin: int
	var seeded := false
	var head := Vector4.ZERO
	var chest := Vector3.ZERO

	func _g(pos: int, region: int) -> float:
		var n := pos + region * 4
		return Vector3(rows[n], rows[n+1], rows[n+2]).length()

	func run() -> void:
		_write()
		# O relatório pode continuar fechado após o fim da tarefa.
		rows = PackedFloat32Array()

	func _write() -> void:
		if FileAccess.file_exists(folder) or DirAccess.make_dir_recursive_absolute(folder)!=OK:
			error = "Não foi possível criar a pasta de ensaios."
			return
		var stem := "piloto-"+Time.get_datetime_string_from_system().replace(":","-")
		stem += "-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
		var target := folder.path_join(stem+".csv")
		var tmp := target+".tmp"
		if FileAccess.file_exists(target) or FileAccess.file_exists(tmp):
			error = "Já existe um arquivo com este nome."
			return
		var file := FileAccess.open(tmp,FileAccess.WRITE)
		if not file:
			error = "Não foi possível abrir o arquivo de ensaio."
			return
		var keys := PackedStringArray(["tick","instante_s"])
		for name_ in REGIONS:
			for suffix in ["_x_g","_y_g","_z_g","_k"]: keys.append(name_+suffix)
		keys.append_array(PackedStringArray(EXTRA))
		for name_ in REGIONS: keys.append(name_+"_dose_termica")
		keys.append_array(PackedStringArray(["estado","causa"]))
		# Preservar as 58 colunas e o formato binário. O pulso é uma
		# leitura das janelas do passo, calculada só durante a exportação.
		keys.append_array(PackedStringArray(PULSE_FIELDS))
		file.store_csv_line(keys)
		var line := PackedStringArray()
		line.resize(keys.size())
		var pulse := Seat.Pulse.new()
		var dt := 1.0 / hz
		var at := origin
		var known := 4 if seeded else 0
		for pos in range(0,rows.size(),CHANNELS):
			if at != origin or not seeded:
				head = Vector4(_g(pos,Seat.HEAD),head.x,head.y,head.z)
				chest = Vector3(_g(pos,Seat.CHEST),chest.x,chest.y)
				known += 1
			if at < first:
				at += 1
				continue
			line[0] = str(at)
			line[1] = String.num(float(at)/hz,9)
			for k in CHANNELS: line[2+k] = String.num(rows[pos+k],15)
			line[2+CHANNELS] = Seat.STATUS[int(rows[pos+STATE])]
			line[3+CHANNELS] = Seat.CAUSES[int(rows[pos+CAUSE])]
			if at == 0:
				line[4+CHANNELS] = "0"
				line[5+CHANNELS] = ""
				line[6+CHANNELS] = "0"
			elif known >= 4:
				pulse.measure(head,_g(pos,Seat.NECK),chest,_g(pos,Seat.HIP),dt)
				line[4+CHANNELS] = String.num(pulse.score,15)
				line[5+CHANNELS] = Seat.NAMES[pulse.region] if pulse.region >= 0 else ""
				line[6+CHANNELS] = String.num(pulse.samples * dt * 1000.0,9)
			else:
				# Série isolada sem marco inicial. Não inventar a porção
				# ausente da janela nem a confundir com um pulso nulo.
				line[4+CHANNELS] = ""
				line[5+CHANNELS] = ""
				line[6+CHANNELS] = ""
			file.store_csv_line(line)
			if file.get_error()!=OK: break
			at += 1
		file.flush()
		var complete := file.get_error()==OK and (at-origin)*CHANNELS==rows.size()
		file.close()
		if complete and not FileAccess.file_exists(target) and DirAccess.rename_absolute(tmp,target)==OK:
			path = target
		else:
			DirAccess.remove_absolute(tmp)
			error = "Não foi possível concluir a exportação dos sensores."


func busy() -> bool:
	if _task<0: return false
	if not WorkerThreadPool.is_task_completed(_task): return true
	drain()
	return false


func drain() -> void:
	if _task<0: return
	WorkerThreadPool.wait_for_task_completion(_task)
	if _previous_flight:
		status = ""
		_previous_flight = false
	else:
		path = _job.path
		status = _job.error if path.is_empty() else "Sensores gravados em "+path
	_task = -1
	_job = null


func write_csv(first: int, last: int, folder := "user://ensaios") -> bool:
	if busy(): return false
	path = ""
	if first < _first or first > last:
		status = "Sem amostras ou pasta para exportação."
		return false
	# Um recorte precisa das três amostras imediatamente anteriores.
	# Só as linhas pedidas aparecem no arquivo.
	var origin := maxi(_first, first-3)
	var data := block(origin,last)
	if data.is_empty() or folder.is_empty():
		status = "Sem amostras ou pasta para exportação."
		return false
	_job = Export.new()
	_job.first = first
	_job.origin = origin
	_job.seeded = _seed_at == origin
	_job.head = _seed_head if _job.seeded else Vector4.ZERO
	_job.chest = _seed_chest if _job.seeded else Vector3.ZERO
	_job.hz = _hz
	_job.folder = ProjectSettings.globalize_path(folder).simplify_path()
	_job.rows = data
	_task = WorkerThreadPool.add_task(_job.run,false,"Exportar sensores do piloto")
	if _task<0:
		_job = null
		status = "Não foi possível iniciar a exportação dos sensores."
		return false
	status = "Exportando sensores a %d Hz…" % _hz
	return true
