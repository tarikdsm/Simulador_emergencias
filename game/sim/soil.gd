# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## One patch in the rest pose of each body. The deposit follows the body
## through separation and time travel, never changing the contact forces.
## xyz = centre in aircraft axes. w = positive earth, negative grass.
const EARTH := &"dirt"
const GRASS := &"grass"


static func deposit(soil: Dictionary,part: StringName,point: Vector3,kind: StringName,dose: float) -> void:
	if dose<=.00001 or (kind!=EARTH and kind!=GRASS): return
	var mark: Vector4 = soil[part]
	var level := absf(mark.w)
	var same := (mark.w>=0.)==(kind==EARTH)
	# Isolated flecks should not flip a settled patch to the opposite colour.
	var fresh := 1.-exp(-dose)
	if not same and fresh<.27*level: return
	if not same: level *= .45
	var gain := (1.-level)*fresh
	var amount := minf(1.,level+gain)
	var centre := Vector3(mark.x,mark.y,mark.z).lerp(point,gain/amount)
	soil[part] = Vector4(centre.x,centre.y,centre.z,amount if kind==EARTH else -amount)


static func wash(soil: Dictionary,part: StringName,dt: float) -> void:
	var mark: Vector4 = soil[part]
	if mark.w==0.: return
	mark.w = move_toward(mark.w,0.,3.2*dt)
	soil[part] = mark if mark.w!=0. else Vector4.ZERO


static func immersed(f,dt: float) -> void:
	# Only test a marked surface. Touching the water with one wheel should
	# leave a smear on top of a dry wing alone.
	for part in f.PARTS:
		var mark: Vector4 = f.soil[part]
		if mark.w==0. or f.detached[part]: continue
		var world: Vector3 = f.position+f.basis*Vector3(mark.x,mark.y,mark.z)
		if world.y<f.env.ground(world.x,world.z) and f.env.surface(world.x,world.z)==&"water":
			wash(f.soil,part,dt)
