# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Reproduz um intervalo isolado da caixa-preta. Nenhum acesso ao cursor,
## à apresentação ou ao estado vivo do voo no trabalhador.
const Files := preload("res://play/archive.gd")
const Rec := preload("res://play/recorder.gd")
const Session := preload("res://play/sortie.gd")
const Meter := preload("res://sim/step_forces.gd")
const Delta := preload("res://play/trajectory_delta.gd")
const COLUMNS := [
	"tick","instante_s","cg_x_m","cg_y_m","cg_z_m","vx_ms","vy_ms","vz_ms","horizontal_ms","rapidez_ms","trajetoria_rad",
	"em_estol","no_solo","na_agua","acidente","carga_continua_y_g","rpm","tanque_l","escape_k","linha_l_s","chama",
	"massa_kg","gravidade_ms2","rho_kg_m3","ataque_rad","ar_x_ms","ar_y_ms","ar_z_ms",
	"transversal_x_n","transversal_y_n","transversal_z_n","paralela_x_n","paralela_y_n","paralela_z_n",
	"helice_x_n","helice_y_n","helice_z_n","apoio_x_n","apoio_y_n","apoio_z_n",
	"dv_outros_x_ms","dv_outros_y_ms","dv_outros_z_ms","dh_ms","dh_transversal_ms","dh_paralela_ms","dh_helice_ms",
	"dh_apoio_ms","dh_outros_ms",
	"dv_externo_x_ms","dv_externo_y_ms","dv_externo_z_ms","dh_externo_ms",
	"dv_massa_x_ms","dv_massa_y_ms","dv_massa_z_ms","dh_massa_ms",
	"dv_choque_x_ms","dv_choque_y_ms","dv_choque_z_ms","dh_choque_ms",
	"dv_troca_cg_x_ms","dv_troca_cg_y_ms","dv_troca_cg_z_ms","dh_troca_cg_ms",
	"dv_separacao_x_ms","dv_separacao_y_ms","dv_separacao_z_ms","dh_separacao_ms",
	"dv_residuo_x_ms","dv_residuo_y_ms","dv_residuo_z_ms","dh_residuo_ms","mascara_separacoes"
]
const FIRST_LOAD := 21
const WIDTH := 74
var view := {}
var first := 0
var last := 0
var rows := PackedFloat64Array()
var path := ""
var error := ""
var normal := 0.
var axial := 0.
var prop := 0.
var support := 0.
var other := 0.
var total := 0.
var _at := 0
var _start_velocity := Vector3.ZERO
var _end_velocity := Vector3.ZERO
var _scene: Session.Region
var _settings: Dictionary
var _seed := 0
var _snapshot: Array
var _initial: Dictionary
var _manual: Dictionary
var _inputs: PackedFloat64Array
var _origin := 0
var _folder := ""
var _task := -1
var _lock := Mutex.new()
var _stop := false
var _progress := 0.


func launch(source: Rec,mark: int,reference: Vector3) -> bool:
	if _task>=0 or not view.is_empty() or mark==source.tick: return false
	assert(COLUMNS.size()==WIDTH)
	if mark<source.start or mark>source.end or source.tick<source.start or source.tick>source.end: return false
	first = mini(mark,source.tick)
	last = maxi(mark,source.tick)
	_seed = first-first%Rec.SNAPSHOT_STRIDE
	if not source._checkpoints.has(_seed): return false
	var here := source._s.f.cg_velocity()
	_start_velocity = reference if mark==first else here
	_end_velocity = here if mark==first else reference
	# Somente o terreno e as estruturas estáticas são compartilhados.
	# Relógio, perigos, eventos, comandos e aeronave pertencem à cópia.
	_scene = Session.Region.new(source._s.env.heights)
	_scene.obstacles = source._s.env.obstacles
	_settings = Files.settings(source._s)
	_initial = source._initial.duplicate(true)
	_manual = source._events.duplicate(true)
	_snapshot = source._checkpoints[_seed].duplicate(true)
	_origin = maxi(_seed-1,0)
	_inputs = source.command_slice(_origin,last)
	view = {"phase":"running","progress":0.,"message":""}
	_task = WorkerThreadPool.add_task(_compute,false,"Forças no intervalo de voo")
	if _task<0: _fail("Não foi possível iniciar a análise.")
	return true


func _update(ratio: float) -> bool:
	_lock.lock()
	_progress = ratio
	var stop := _stop
	_lock.unlock()
	return stop


func cancel() -> void:
	# A gravação em disco, se solicitada, termina mesmo ao sair da tela.
	_lock.lock()
	_stop = true
	_lock.unlock()


func _compute() -> void:
	_integrate()
	_scene = null
	_snapshot = []
	_inputs = PackedFloat64Array()
	_manual = {}


func _integrate() -> void:
	if _update(0.): return
	var session := Session.new(_scene)
	Files.apply_settings(session,_settings)
	session.begin(session.mission)
	var copy := Rec.new()
	# Só leitura. A sessão tem um estado inicial e o trecho exato de comandos.
	# Não iniciar outra gravação nem reservar um anel de sensores.
	copy._s = session
	copy._initial = _initial
	copy._frame.attach(session)
	copy.start = _seed
	copy.end = last
	copy._checkpoints[_seed] = _snapshot
	copy._events = _manual
	copy._origin = _origin
	copy._samples = _inputs
	copy._ring = maxi(1,last-_origin)
	copy.seek(first)
	var f := session.f
	var before := f.cg_velocity()
	if before!=_start_velocity:
		error = "O início do trecho não coincidiu."
		return
	var meter := Meter.new()
	f.meter = meter
	rows.resize((last-first+1)*WIDTH)
	_state(first,f,before)
	var h0 := _horizontal(before)
	for step in range(first+1,last+1):
		if step%12==0 and _update(float(step-first)/(last-first)): return
		meter.begin_step()
		copy._step()
		var after := f.cg_velocity()
		_state(step,f,after)
		_sample(before,after,meter)
		before = after
		if not before.is_finite() or _at!=(step-first+1)*WIDTH:
			error = "Leitura inválida. Revise outro intervalo."
			return
	total = _horizontal(before)-h0
	if before!=_end_velocity or absf(normal+axial+prop+support+other-total)>.000001:
		error = "A reprodução divergiu do trecho selecionado."
	_update(1.)


static func _horizontal(v: Vector3) -> float:
	return Delta.horizontal_speed(v)


func _vector(v: Vector3) -> void:
	rows[_at] = v.x
	rows[_at+1] = v.y
	rows[_at+2] = v.z
	_at += 3


func _state(tick: int,f: Session.Flight,v: Vector3) -> void:
	_at = (tick-first)*WIDTH
	rows[_at] = tick
	rows[_at+1] = tick*Rec.DT
	_at += 2
	_vector(f.cg_position())
	_vector(v)
	var h := _horizontal(v)
	rows[_at] = h
	rows[_at+1] = sqrt(h*h+v.y*v.y)
	rows[_at+2] = atan2(v.y,h)
	rows[_at+3] = float(f.stalled)
	rows[_at+4] = float(f.on_ground)
	rows[_at+5] = float(f.in_water)
	rows[_at+6] = float(f.crashed)
	rows[_at+7] = f.load_g
	rows[_at+8] = f.rpm
	rows[_at+9] = f.fuel_l
	rows[_at+10] = f.exhaust_k
	rows[_at+11] = f.line_flow_lps
	rows[_at+12] = f.fire
	_at += 13


func _sample(a: Vector3,b: Vector3,m: Meter) -> void:
	rows[_at] = m.mass
	rows[_at+1] = m.gravity
	rows[_at+2] = m.density
	rows[_at+3] = m.incidence
	_at += 4
	_vector(m.air)
	_vector(m.normal)
	_vector(m.axial)
	_vector(m.propulsion)
	_vector(m.support)
	var scale := Rec.DT/m.mass
	var known := (m.normal+m.axial+m.propulsion+m.support)*scale+Vector3.DOWN*(m.gravity*Rec.DT)
	var change := (b-a)-known
	_vector(change)
	# |b_h| − |a_h| = (b_h + a_h) · Δv_h / (|b_h| + |a_h|).
	# Usar ambos extremos também ao mudar de rumo ou passar pela vertical.
	var ha := _horizontal(a)
	var hb := _horizontal(b)
	var dx := scale*(b.x+a.x)/(ha+hb) if ha+hb>0. else 0.
	var dz := scale*(b.z+a.z)/(ha+hb) if ha+hb>0. else 0.
	var air_n := dx*m.normal.x+dz*m.normal.z
	var air_a := dx*m.axial.x+dz*m.axial.z
	var motor := dx*m.propulsion.x+dz*m.propulsion.z
	var ground := dx*m.support.x+dz*m.support.z
	var extra := hb-ha-air_n-air_a-motor-ground
	rows[_at] = hb-ha
	rows[_at+1] = air_n
	rows[_at+2] = air_a
	rows[_at+3] = motor
	rows[_at+4] = ground
	rows[_at+5] = extra
	_at += 6
	# Detalhar "outros" mantendo o mesmo par de extremos e o mesmo
	# denominador. Só o restante inclui arredondamento da integração.
	var hx := (a.x+b.x)/(ha+hb) if ha+hb>0. else 0.
	var hz := (a.z+b.z)/(ha+hb) if ha+hb>0. else 0.
	var remaining := extra
	var external := (m.entry-a)-m.external_release
	var reaction := (m.before_drift-m.after_contact)+m.external_release-m.centre_shift
	for dv: Vector3 in [external,m.before_kick-m.entry,m.after_contact-m.before_contact,m.centre_shift,reaction]:
		_vector(dv)
		var part := hx*dv.x+hz*dv.z
		rows[_at] = part
		_at += 1
		remaining -= part
		change -= dv
	_vector(change)
	rows[_at] = remaining
	rows[_at+1] = m.released
	_at += 2
	normal += air_n
	axial += air_a
	prop += motor
	support += ground
	other += extra


func _fail(reason: String) -> void:
	view.phase = "error"
	view.message = reason


func poll(wait := false) -> bool:
	if _task<0: return true
	if not wait and not WorkerThreadPool.is_task_completed(_task):
		_lock.lock()
		view.progress = _progress
		_lock.unlock()
		return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if not error.is_empty():
		_fail(error)
	elif view.phase=="saving":
		# O painel usa os totais. Em caso de falha ainda precisamos das linhas
		# para repetir a escrita sem reproduzir novamente o voo.
		rows = PackedFloat64Array()
		view.phase = "saved"
	elif not _stop:
		view.merge({"normal":normal,"axial":axial,"prop":prop,"other":support+other,"total":total})
		view.phase = "ready"
	return true


func save(folder := "user://ensaios") -> bool:
	# Uma falha de escrita mantém as linhas prontas. Só repetir a
	# gravação se o cálculo do intervalo chegou ao resultado final.
	if view.get("phase") not in ["ready","error"] or not view.has("total"): return false
	if _task>=0 or folder.is_empty(): return false
	_folder = ProjectSettings.globalize_path(folder).simplify_path()
	error = ""
	view.message = ""
	view.phase = "saving"
	_task = WorkerThreadPool.add_task(_write,false,"Exportar forças do voo")
	if _task<0: _fail("Não foi possível iniciar a gravação.")
	return _task>=0


func _write() -> void:
	if FileAccess.file_exists(_folder) or DirAccess.make_dir_recursive_absolute(_folder)!=OK:
		error = "Não foi possível criar a pasta de ensaios."
		return
	var stem := "forcas-"+Time.get_datetime_string_from_system().replace(":","-")
	stem += "-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var target := _folder.path_join(stem+".csv")
	var tmp := target+".tmp"
	if FileAccess.file_exists(target) or FileAccess.file_exists(tmp):
		error = "Nome de arquivo já em uso."
		return
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if not file:
		error = "Falha ao abrir o arquivo de ensaio."
		return
	file.store_csv_line(PackedStringArray(COLUMNS))
	var row := PackedStringArray()
	row.resize(WIDTH)
	for at in range(0,rows.size(),WIDTH):
		# A primeira linha ainda não tem forças. O sinal de ±0.0 aparece no
		# CSV original e é distinguido por atan2(±0, -1) = ±π.
		for i in (WIDTH if at>0 else FIRST_LOAD):
			var x := rows[at+i]
			if x==0.: row[i] = "-0.0" if atan2(x,-1.)<0. else "0.0"
			else: row[i] = String.num(x,14)
		if rows[at+9]==0.: row[10] = ""
		# Apenas números com ponto decimal e campos vazios após o cabeçalho.
		file.store_line(",".join(row))
		if file.get_error()!=OK: break
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	if ok and not FileAccess.file_exists(target) and DirAccess.rename_absolute(tmp,target)==OK:
		path = target
	else:
		DirAccess.remove_absolute(tmp)
		error = "Não foi possível gravar as forças."
