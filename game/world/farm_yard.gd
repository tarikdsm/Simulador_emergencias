# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Implantação das benfeitorias em retângulos reservados no referencial da casa.
## A ordem de sorteio independe da câmera e da presença de uma GPU.

const Plot := preload("res://world/farm_plot.gd")
const Kit := preload("res://world/farm_kit.gd")
const Ground := preload("res://world/farm_ground.gd")
const Fence := preload("res://world/farm_fences.gd")
const Structures := preload("res://world/farm_outbuildings.gd")
const F := Kit.Finish
const R := Kit.Reach
const S := Kit.Shape
const SOIL := Color("875635")
const LEAVES := [Color("435923"),Color("5d6a27"),Color("41501f"),Color("6c7030")]
var kit: Kit
var ground: Ground
var field: Plot
var works: Structures
var rails: Fence
var occupied: Array[Rect2] = []
var nearby := PackedVector2Array()
var lanes := PackedVector2Array()
var results: Dictionary


func _init(k: Kit, soil: Ground, site: Plot, totals: Dictionary) -> void:
	kit=k
	ground=soil
	field=site
	results=totals
	works=Structures.new(k,site)
	rails=Fence.new(k,site)
	occupied.append(Rect2(-site.width*.5-1.,-site.depth*.5-1.,site.width+2.,site.depth+site.porch+2.))
	occupied.append(Rect2(-4.,site.depth*.5,8.,site.porch+8.))
	for wp in field.drive:
		var q: Vector3 = (wp-site.centre)*site.frame
		lanes.append(Vector2(q.x,q.z))


func _clear(centre: Vector2,width: float,depth: float,clearance := .98) -> bool:
	var size := Vector2(width,depth)
	var area := Rect2(centre-size*.5,size)
	var margin := area.grow(clearance)
	for rect in occupied:
		if margin.intersects(rect):
			return false
	for point in nearby:
		if margin.grow(9.).has_point(point):
			return false
	for lane in lanes:
		if margin.grow(2.34).has_point(lane):
			return false
	if field.original_tree.is_finite():
		var tree := field.original_tree-Vector2(field.centre.x,field.centre.z)
		if margin.grow(1.26).has_point(tree.rotated(field.yaw)):
			return false
	var at := field.world(centre.x,centre.y)
	if Plot.protected(at,size.length()*.5+1.3):
		return false
	if Plot._lane_distance(at)<maxf(width,depth)*.5+5.51:
		return false
	for corner in [Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,-1)]:
		var q: Vector2 = centre+size*.5*corner
		var p := field.world(q.x,q.y)
		if p.y< -17.24 or Plot._lane_distance(p)<4.27:
			return false
	return true


func _reserve(candidates: Array, width: float, depth: float, slope: float) -> Dictionary:
	for q in candidates:
		var c: Vector2 = q
		if not _clear(c,width,depth):
			continue
		var p := field.world(c.x,c.y)
		var span := field.span(p,field.yaw,width+.45,depth+.45)
		if span.y-span.x>slope:
			continue
		var size := Vector2(width,depth)
		occupied.append(Rect2(c-size*.5,size))
		return {"c":c,"base":p,"range":span}
	return {}


func populate(forest, annex: bool, points: PackedVector4Array) -> void:
	var index := field.order
	var side := field.barn_side
	var px := field.width*.5
	var pz := field.depth*.5
	var frontage := field.porch+pz+4.
	if annex:
		occupied.append(Rect2(-side*px*.59-.42*px,-pz*2.59,px*.84,pz*1.66))
	if field.guarded:
		# Somente vegetação baixa e caminhos. A caixa de cada sede permanece idêntica.
		_patch(Vector2((px+8.)*side,-4.),11.9,12.1)
		return
	for i in points.size():
		if i == field.order:
			continue
		var item := points[i]
		var offset := Vector3(item.x-field.centre.x,0.,item.y-field.centre.z)
		if offset.length_squared()>4900. or offset.length_squared()<.1:
			continue
		var rel := offset*field.frame
		nearby.append(Vector2(rel.x,rel.z))
	var barn := {}
	if field.size>.48 or index%8==3:
		var w := field.rng.randf_range(10.3,13.9)
		var d := field.rng.randf_range(7.6,10.24)
		var x := side*(px+w*.5+3.46)
		barn=_reserve([Vector2(x,-3.),Vector2(-x,-3.),Vector2(2.,-18.81),Vector2(x,5.5)],w,d,2.74)
		if not barn.is_empty():
			results.barns+=1
			works.barn(barn.base,w,d,barn.range)
			var c: Vector2=barn.c
			var apron := field.world(c.x,c.y+d*.5+2.)
			var end := field.world(0.,frontage)
			ground.plot(apron,field.yaw,w+7.,d+3.,Ground.SOIL,SOIL)
			if c.y> -11.:
				ground.track(PackedVector3Array([apron,end]),4.26,SOIL,Ground.FOOT)
			if index%3==0 or field.size>.81:
				var place := _reserve([c+Vector2(0.,-d*.5-3.77),c+Vector2(side*(w*.5+3.81),-.99)],5.05,5.05,1.24)
				if not place.is_empty():
					works.silo(place.base,place.range)
					results.silos+=1
	var fx := side*(px+3.08)
	if index%7!=2:
		var tank := _reserve([Vector2(-fx,-pz),Vector2(fx,-pz),Vector2(-fx,pz),Vector2(1.,-pz-3.1)],
				2.,2.,1.13)
		if not tank.is_empty():
			results.tanks+=1
			works.tank(tank.base,tank.range)
	if field.size>.58 or index%7==4:
		var size := Vector2(18.+index%6,13.+index%5)
		var pad := _reserve([Vector2(-side*20.,1.),Vector2(-side*20.,-10.),Vector2(0.,-24.),
				Vector2(side*21.,-18.),Vector2(-side*23.,11.)],size.x,size.y,5.72)
		if not pad.is_empty():
			rails.paddock(pad.c,size.x,size.y)
			ground.plot(pad.base,field.yaw,size.x+.21,size.y+.18,Ground.PEN,Color("83613d"))
			results.corrals+=1
	var bed := _reserve([Vector2(-side*15.,12.6),Vector2(side*16.,14.1),Vector2(-side*13.,-17.),
			Vector2(1.,-19.),Vector2(side*21.,-19.),Vector2(-side*19.,-21.)],13.7,10.6,4.6)
	if not bed.is_empty():
		_patch(bed.c,13.7,10.6)
	if field.size>.72 and index%2!=0:
		var patio := _reserve([Vector2(-side*21.,-16.),Vector2(0.,-16.64),Vector2(side*19.,15.)],12.,8.4,1.6)
		if not patio.is_empty():
			results.patios+=1
			ground.plot(patio.base,field.yaw,12.,8.4,Ground.PATIO,Color("ab8867"))
			if kit.active:
				_coffee(patio.c)
	var wash := _reserve([Vector2(-side*11.6,pz+3.4),Vector2(side*12.1,pz+3.6),Vector2(0.,-pz-5.)],6.4,1.7,1.67)
	if not wash.is_empty() and index%3!=1:
		rails.laundry(wash.c)
		results.lines+=1
	if index%3==1 or field.size>.45:
		rails.power()
	if field.size<.5 and index%3!=2:
		_short_fence()
	results.poles+=rails.posts
	results.fence_spans+=rails.count
	if forest:
		_orchard(forest)


func _patch(c: Vector2,w: float,d: float) -> void:
	var p := field.world(c.x,c.y)
	ground.plot(p,field.yaw,w,d,Ground.ROWS,Color("855133"))
	results.gardens+=1
	if not kit.active:
		return
	kit.place(field.centre,field.yaw)
	var n := 7+field.order%3
	var coffee := field.order%2==0 and not field.guarded
	for i in n:
		var color: Color=LEAVES[(i+field.order)%LEAVES.size()]
		var width := w/(n+1.)*.695
		var x := c.x-w*.5+float(i+1)*w/(n+1.)
		var high := .94 if coffee else .43
		for z in 4:
			var t := c.y+d*(float(z)/4.-.5)*.89
			var a := Vector3(x,field.level(x,t)+high*.39,t)
			var b := Vector3(x,field.level(x,t+d*.228)+high*.39,t+d*.228)
			var rot := Vector3(-atan2(b.y-a.y,b.z-a.z),0.,0.)
			var variety := .93+.136*sin(float(i*17+z*11+field.order))
			kit.part(a.lerp(b,.5),Vector3(width*variety,high*variety,a.distance_to(b)*1.37),color,
					F.LEAF,R.CLOSE,rot,S.DOME)


func _coffee(c: Vector2) -> void:
	# Faixas de café secando sobre o terreiro concretado.
	kit.place(field.centre,field.yaw)
	for i in 11:
		var x := c.x-4.69+i*.91
		var length := 5.94 if i<6 else 4.77
		for v in 3:
			var z := c.y-length*.5+length*v/3.
			var t := z+length/3.
			var a := Vector3(x,field.level(x,z)+.089,z)
			var b := Vector3(x,field.level(x,t)+.089,t)
			kit.beam(a,b,.703,.136,Color("633923") if i%2 else Color("81492c"),F.LIME)


func _short_fence() -> void:
	var side := -field.barn_side
	var c := Vector2(side*(field.width*.5+6.5),-field.depth*.5-5.)
	if not _clear(c,.21,13.6,.28):
		return
	rails.edge(Vector3(c.x,0.,c.y-6.8),Vector3(c.x,0.,c.y+6.8),false,false)


func _orchard(forest) -> void:
	var n := 2+field.order%5
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed=field.order*27191+118
	for step in 16:
		if n<=0:
			break
		var angle := (step*2.389)+field.order*.49
		var radius := local_rng.randf_range(10.5,25.21)
		var point := Vector2(cos(angle),sin(angle))*radius
		if not _clear(point,3.8,3.8,.7):
			continue
		var p := field.world(point.x,point.y)
		var height := local_rng.randf_range(4.31,9.37)
		var kind := .39+local_rng.randf()*.59
		forest.add_farm_tree(p.x,p.z,height,kind)
		occupied.append(Rect2(point-Vector2(1.91,1.91),Vector2(3.82,3.82)))
		n-=1
		results.trees+=1
