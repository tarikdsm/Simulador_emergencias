# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Ensaio pareado de uma região do túnel. A base fica congelada no momento
## da marcação. Quem define o plano e a grade para ambos é o ensaio atual.
const Field := preload("res://sim/flow_field.gd")
const Slice := preload("res://sim/flow_slice.gd")
const Volume := preload("res://sim/flow_volume.gd")
const BOTH := 3
const NEW_AIR := 2
const WAS_AIR := 1
var before := Slice.new()
var after: Slice
var fixed: Volume
var measured: Volume
var ready := false
var error := ""
var _stop := false
var _lock := Mutex.new()
var _progress := 0.


## A parcela de velocidade é diferença entre módulos. Para as setas
## usa-se o vetor diferença. Em ponto mascarado o resultado é indefinido.
class Layer:
	var prior: Slice
	var current: Slice
	var mask := PackedByteArray()
	var flow := PackedVector3Array()
	var count := 0
	var opened := 0
	var closed := 0
	var _values: Array[PackedFloat32Array] = []
	var peak := Vector3.ZERO

	func _init(a: Slice,b: Slice) -> void:
		prior = a
		current = b
		var total := Slice.W*Slice.H
		mask.resize(total)
		flow.resize(total)
		var du := PackedFloat32Array()
		var dv := PackedFloat32Array()
		var dq := PackedFloat32Array()
		du.resize(total)
		dv.resize(total)
		dq.resize(total)
		var va := a.flow
		var vb := b.flow
		var ma := a.mask
		var mb := b.mask
		var rho_a := a.rho
		var rho_b := b.rho
		var da := a.density
		var db := b.density
		var local_a := not da.is_empty()
		var local_b := not db.is_empty()
		var high := Vector3.ZERO
		for k in total:
			var state := ma[k]+2*mb[k]
			mask[k] = state
			if state!=BOTH:
				if state==WAS_AIR: closed += 1
				elif state==NEW_AIR: opened += 1
				continue
			count += 1
			var x := va[k]
			var y := vb[k]
			var v := y-x
			flow[k] = v
			var speed := y.length()-x.length()
			var pressure := .5*((db[k] if local_b else rho_b)*y.length_squared()-
				(da[k] if local_a else rho_a)*x.length_squared())
			du[k] = speed
			dv[k] = v.y
			dq[k] = pressure
			high = high.max(Vector3(speed,v.y,pressure).abs())
		peak = high
		_values = [du,dv,dq]

	func quantity(index: int,channel: int) -> float:
		return _values[channel][index] if mask[index]==BOTH else NAN

	func bounds(channel: int) -> Vector2:
		var limit := maxf(.01,peak[channel])
		return Vector2(-limit,limit)


func _init(instant: Slice,field: Field,volume: Volume = null) -> void:
	measured = volume
	after = volume.source if volume else instant
	before.begin_field(field,after.center,after.step,after.plane)
	if volume: fixed = Volume.new(before,volume.grid.dx)


func stop() -> void:
	_lock.lock()
	_stop = true
	_lock.unlock()
	if fixed: fixed.stop()


func progress() -> float:
	_lock.lock()
	var ratio := _progress
	_lock.unlock()
	return ratio if not fixed else .04*ratio+.96*fixed.progress()


func run() -> void:
	for i in Slice.W:
		_lock.lock()
		var cancelled := _stop
		_progress = float(i)/Slice.W
		_lock.unlock()
		if cancelled: return
		if before.advance(1): break
	if fixed:
		fixed.run()
		if not fixed.result:
			error = fixed.error
			return
		# Recusar uma subtração entre células de posições distintas.
		if fixed.origin!=measured.origin or fixed.grid.n!=measured.grid.n or fixed.grid.dx!=measured.grid.dx:
			error = "As grades dos dois ensaios não coincidem."
			return
	_lock.lock()
	ready = not _stop
	_progress = 1.
	_lock.unlock()


## Uma camada visível de cada vez. Mesma escala no campo inicial e
## no campo projetado, sem ampliar extremos distantes das outras seções.
func layer(level := Volume.MIDDLE,projected := false) -> Layer:
	if not ready: return null
	if not fixed: return Layer.new(before,after)
	var a := Layer.new(fixed.bases[level],measured.bases[level])
	var b := Layer.new(fixed.sections[level],measured.sections[level])
	var result := b if projected else a
	result.peak = a.peak.max(b.peak)
	return result
