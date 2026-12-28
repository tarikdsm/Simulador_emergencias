# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Prova de saída das pistas auxiliares. O mesmo analógico virtual e os
## mesmos retratos de comando das missões, com relevo e colisões completos.
const Sortie := preload("res://play/sortie.gd")
const Region := preload("res://world/region.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const Scenery := preload("res://world/scenery.gd")
const Forest := preload("res://world/forest.gd")
var region := Region.new()
var s := Sortie.new(region)
var checks := 0
var failures := 0


func _init() -> void:
	var forest := Forest.new()
	var scenery := Scenery.new()
	scenery.build(region,null,forest)
	forest.build(region)
	scenery.free()
	forest.free()
	for origin in [4,5]:
		_depart(origin)
	print("AUXILIARY checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))


func check(ok: bool,label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL ",label)


func _depart(origin: int) -> void:
	s.origin = origin
	s.begin(0)
	var f := s.f
	var z := f.position.z
	var x := f.position.x
	var level := 115. if origin==4 else 168.
	var end := 1130. if origin==4 else -645.
	var lift := 0.
	var clearance := INF
	var peak := 0.
	var pad := Pad.new()
	pad.reset(f)
	pad.trigger = 1
	for i in 120*190:
		if i%12==0: pad.analog.y=1. if f.on_ground and f.ias_kt>55. else 0.
		s.step(1./120.,pad.sample(1./120.,true))
		if lift == 0. and not f.on_ground:
			lift = z-f.position.z
		if f.position.z<end-100.: clearance=minf(clearance,f.agl_m)
		peak=maxf(peak,absf(f.position.x-x))
		if f.crashed or f.position.z<end-4650.: break
	print("DEPART %d  lift=%.1f m  min_agl=%.1f m  gain=%.1f m  drift=%.1f m  t=%.1f  end=%s  crash=%s" %
			[origin,lift,clearance,f.position.y-level,peak,f.time_s,f.position,f.crashed])
	check(lift>200. and lift<z-end,"liftoff before end")
	check(clearance>9.,"safe passage after liftoff")
	check(not f.crashed and not f.detached.values().has(true),"no collision")
	check(f.position.z<end-4650. and f.position.y>level+165.,"climb out")
