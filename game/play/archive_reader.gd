# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Só o terreno e os obstáculos são compartilhados e para leitura.
## A revisão recebe a gravação validada na thread principal.
const Files := preload("res://play/archive.gd")
const Recorder := Files.Recorder
const Sortie := Files.Sortie

# O trabalhador abandona só a última referência aos dados destacados.
# Não esvaziar dicionários ainda associados a uma simulação.
class Disposal:
	var frames: Dictionary
	func release() -> void:
		frames = {}

var slot := -1
var error := ""
var aborted := false
var _source := Files.new()
var _world: Sortie.Region
var _final: Array
var _packet: Dictionary
var _data: Dictionary
var _task := -1
var _lock := Mutex.new()
var _retired := PackedInt64Array()


func reading() -> bool:
	return _task>=0


func pending() -> bool:
	return reading() or not _retired.is_empty()


func start(files: Files,index: int,s: Sortie) -> bool:
	if reading(): return false
	_source.directory = files.directory
	_source.demo = files.demo
	slot = index
	_world = Sortie.Region.new(s.env.heights)
	_world.obstacles = s.env.obstacles
	aborted = false
	error = ""
	_task = WorkerThreadPool.add_task(_load,false,"Abrir gravação da caixa-preta")
	if _task<0:
		_world = null
		error = "Não foi possível iniciar a leitura."
	return reading()


func _load() -> void:
	if _cancelled(): return
	_packet = _source.read_packet(slot)
	if _packet.is_empty() or _cancelled(): return
	var clone := Sortie.new(_world)
	clone.cases.write_enabled = false
	_data = _source.decode_packet(_packet,clone,_cancelled)
	if _data.is_empty() or _cancelled(): return
	var prepared := Recorder.new()
	Files.install(_data,prepared,clone)
	_final = prepared._frame.capture()


# A leitura e a validação usam memória própria. Descartar o resultado
# na entrega mesmo se Esc chegar depois de o trabalhador ter terminado.
func _cancelled() -> bool:
	_lock.lock()
	var stop := aborted
	_lock.unlock()
	return stop


func cancel() -> void:
	if not reading(): return
	_lock.lock()
	aborted = true
	_lock.unlock()


func _collect(wait: bool) -> void:
	for i in range(_retired.size()-1,-1,-1):
		var id := _retired[i]
		if wait or WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_retired.remove_at(i)


func _dispose(old: Disposal) -> void:
	if old.frames.is_empty(): return
	var id := WorkerThreadPool.add_task(old.release,false,"Liberar estados da caixa-preta")
	if id>=0: _retired.append(id)


## Conservar referências enquanto o gravador corta ou reinicia o histórico.
## A cópia é apenas do índice, sem duplicar o conteúdo dos estados.
func hold_frames(rec: Recorder) -> Disposal:
	_collect(false)
	var old := Disposal.new()
	old.frames = rec._checkpoints.duplicate()
	return old


## Só entregar ao trabalhador os quadros que o gravador deixou de usar.
func discard_frames(old: Disposal,kept: Recorder = null) -> void:
	if kept:
		for tick in kept._checkpoints: old.frames.erase(tick)
	_dispose(old)


## Retorna true uma única vez por abertura, inclusive ao cancelar ou falhar.
func poll(files: Files,rec: Recorder,s: Sortie,wait := false) -> bool:
	_collect(wait)
	if not reading() or (not wait and not WorkerThreadPool.is_task_completed(_task)): return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var old := Disposal.new()
	if not aborted:
		if _data.is_empty() or _final.is_empty():
			error = _source.error if not _source.error.is_empty() else "Não foi possível preparar a gravação."
		elif files.path_for(slot)!=_source.path_for(slot) or not files.same_packet(slot,_packet):
			error = "A gravação mudou durante a leitura. Selecione o voo novamente."
	if aborted or not error.is_empty():
		old.frames = _data
	else:
		old.frames = rec._checkpoints
		rec._checkpoints = {}
		Files.install(_data,rec,s,_final)
	_data = {}
	_dispose(old)
	_packet = {}
	_world = null
	_final = []
	return true


func drain() -> void:
	cancel()
	_collect(true)
	if not reading(): return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	aborted = true
	_packet = {}
	_data = {}
	_world = null
	_final = []
