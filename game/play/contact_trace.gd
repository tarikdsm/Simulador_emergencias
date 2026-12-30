# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Índice esparso do contato predominante de cada passo. A descrição
## pertence à revisão. Não acrescentar mensagens ao HUD em voo.
const Flight := preload("res://sim/flight.gd")
const PART_NAMES := ["Asa esquerda","Asa direita","Cauda","Motor","Hélice","Fuselagem",
	"Trem esquerdo","Trem direito","Trem dianteiro"]
# Os índices são persistidos. Acrescentar novas fontes somente ao fim.
const SOURCES := [&"paved",&"grass",&"dirt",&"water",&"tree",&"fence",&"pole",&"wall",
	&"hangar",&"house",&"barn",&"silo",&"tower",&"meteor",&"bird",&"hail",&"fire",&"overload"]
const NAMES := ["pavimento","grama","terra","água","árvore","cerca","poste","muro",
	"hangar","casa","galpão","silo","torre","meteorito","ave","granizo","fogo","sobrecarga"]
var ticks := PackedInt32Array()
var codes := PackedInt32Array()


static func code(events: Array[Dictionary]) -> int:
	var best := 0.
	var found := -1
	for e in events:
		var rank := 0.
		match e.type:
			&"touchdown": rank = 2.
			&"damage":
				if e.severity<.12: continue
				rank = 3.
			&"crash": rank = 4.
			&"detach": rank = 5.
			_: continue
		rank += float(e.severity)*.5
		if rank<=best: continue
		var part := Flight.PARTS.find(e.part)
		var source := SOURCES.find(e.kind)
		if part<0 or source<0: continue
		best = rank
		found = source*PART_NAMES.size()+part
	return found


static func valid(value: Variant,first: int,last: int) -> bool:
	if not value is Array or value.size()!=2: return false
	if not value[0] is PackedInt32Array or not value[1] is PackedInt32Array: return false
	var at: PackedInt32Array = value[0]
	var ids: PackedInt32Array = value[1]
	if at.size()!=ids.size() or at.size()>last-first+1: return false
	for i in at.size():
		if at[i]<first or at[i]>last or (i>0 and at[i]<=at[i-1]): return false
		if ids[i]<0 or ids[i]>=PART_NAMES.size()*NAMES.size(): return false
	return true


func add(tick: int,events: Array[Dictionary]) -> void:
	var id := code(events)
	if id<0: return
	ticks.append(tick)
	codes.append(id)


func clear() -> void:
	ticks.clear()
	codes.clear()


func discard_before(first: int) -> void:
	if ticks.is_empty() or ticks[0]>=first: return
	var i := ticks.bsearch(first)
	ticks = ticks.slice(i)
	codes = codes.slice(i)


func truncate(last: int) -> void:
	var count := ticks.bsearch(last,false)
	ticks.resize(count)
	codes.resize(count)


func previous(at: int,window: int) -> int:
	var i := ticks.bsearch(at,false)-1
	if i<0 or at-ticks[i]>window: return -1
	return i


func label(i: int) -> String:
	if i<0 or i>=codes.size(): return ""
	var id := codes[i]
	return PART_NAMES[id%PART_NAMES.size()]+"  ·  "+NAMES[id/PART_NAMES.size()]
