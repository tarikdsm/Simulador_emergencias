# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Leitura isolada, na linha principal. A gravação permanece pausada.
## A geometria estática e os arquivos de comando são somente para leitura.
const Rec := preload("res://play/recorder.gd")
const Files := preload("res://play/archive.gd")
const Lab := preload("res://sim/tunnel.gd")
const HZ := Rec.HZ
const RATES := [1.,.5,.25,.1]
const DIVISORS := [1,2,4,10]
var active := false
var playing := false
var exact := true
var first := 0
var last := 0
var origin := 0
var mark := -1
var tick := 0
var rate := 0
var bench: Lab
var velocity := Vector3.ZERO
var broken := false
var _copy: Rec
var _phase := 0


## O gravador é dono dos estados. Checkpoint.restore cria uma cópia
## profunda antes de qualquer cálculo. Não escrever, cortar ou sair da
## gravação a partir deste leitor. O cursor e o avião são privados.
func open(source: Rec, anchor := -1, at := -1) -> bool:
	if active or not source or source.playing or source.end<=source.start: return false
	if source.tick<source.start or source.tick>source.end: return false
	if not source._s or not source._checkpoints.has(source.start): return false
	var world := Rec.Sortie.Region.new(source._s.env.heights)
	world.obstacles = source._s.env.obstacles
	var session := Rec.Sortie.new(world)
	Files.apply_settings(session,Files.settings(source._s))
	session.begin(session.mission)
	_copy = Rec.new()
	_copy._s = session
	_copy._frame.attach(session)
	_copy._initial = source._initial
	_copy._origin = source._origin
	_copy._ring = source._ring
	_copy._samples = source._samples
	_copy._checkpoints = source._checkpoints
	_copy._events = source._events
	first = source.start
	last = source.end
	_copy.start = first
	_copy.end = last
	origin = source.tick
	mark = anchor if anchor>=first and anchor<=last else -1
	active = true
	playing = false
	_phase = 0
	tick = clampi(at,first,last) if at>=0 else origin
	_copy.seek(tick)
	bench = Lab.new()
	_sample()
	return true


func _sample() -> void:
	var f := _copy._s.f
	velocity = f.cg_velocity()
	broken = f.detached.wing_l or f.detached.wing_r or f.detached.tail or f.detached.fuselage
	exact = bench.follow_flight(f)


func seek(at: int) -> void:
	if not active: return
	playing = false
	_phase = 0
	at = clampi(at,first,last)
	if at==tick: return
	# A cópia é exclusiva do leitor. O gravador reutiliza o cursor até o
	# próximo marco de 0,25 s. Ao cruzá-lo, reconstrói só os passos restantes.
	_copy._seek(at,true)
	tick = _copy.tick
	_sample()


func toggle() -> void:
	if not active: return
	if tick>=last: seek(first)
	playing = not playing


func change_rate() -> void:
	rate = (rate+1)%RATES.size()
	_phase = 0


## Um passo de física da raiz. Não deriva o relógio dos quadros da GPU.
func advance() -> bool:
	if not active or not playing: return false
	_phase += 1
	if _phase<DIVISORS[rate]: return false
	_phase = 0
	_copy._step()
	tick = _copy.tick
	_sample()
	if tick>=last: playing = false
	return true


func close() -> void:
	active = false
	playing = false
	_copy = null
	bench = null
	_phase = 0
