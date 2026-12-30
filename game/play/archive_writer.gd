# SPDX-License-Identifier: GPL-3.0-only
extends "res://play/archive.gd"
## Uma publicação por vez. Ao fechar a aplicação, aguardar a gravação
## confirmada. Só o pedido explícito de cancelamento impede a publicação.
var selected := -1
var aborted := false
var saved := false
var _task := -1
var _sealed := false
var _lock := Mutex.new()


func writing() -> bool:
	return _task>=0


func start(files,slot: int,rec: Recorder,replace: bool,stamp := "") -> bool:
	if writing(): return false
	selected = slot
	directory = files.directory
	write_enabled = files.write_enabled
	aborted = false
	saved = false
	_sealed = false
	var request := {}
	if not _prepare(request,slot,rec,replace,stamp): return false
	_task = WorkerThreadPool.add_task(_write.bind(request),false,"Salvar gravação da caixa-preta")
	if _task<0: return _fail("Não foi possível iniciar a gravação.")
	return true


func _write(request: Dictionary) -> void:
	saved = _publish(request,_allowed)
	_lock.lock()
	_sealed = true
	_lock.unlock()


func _allowed(commit: bool) -> bool:
	_lock.lock()
	var proceed := not aborted
	if commit and proceed: _sealed = true
	_lock.unlock()
	return proceed


func cancel() -> void:
	if not writing(): return
	_lock.lock()
	if not _sealed: aborted = true
	_lock.unlock()


func poll(wait := false) -> bool:
	if not writing() or (not wait and not WorkerThreadPool.is_task_completed(_task)): return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if aborted: error = "Gravação cancelada."
	return true
