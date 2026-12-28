# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Cercas e benfeitorias acompanham as cotas do lote em vez de usar um único plano.

const Kit := preload("res://world/farm_kit.gd")
const Region := preload("res://world/region.gd")
const Plot := preload("res://world/farm_plot.gd")
const F := Kit.Finish
const R := Kit.Reach
const S := Kit.Shape
const OAK := Color("654932")
const BARK := Color("57402d")
const WHITE := Color("b8ab90")
const CONCRETE := Color("968b73")
const WIRE := Color("292822")
const REED := Color("828648")
const COWS := [Color("c4b18d"),Color("ddd2b4"),Color("513b2d"),Color("825035"),Color("ded4bf")]
const LAUNDRY := [Color("d7d7cb"),Color("a3483e"),Color("778e93"),Color("f2e7cd"),Color("345460")]
var kit: Kit
var site: Plot
var count := 0
var posts := 0
var animals := 0


func _init(k: Kit, p: Plot) -> void:
	kit=k
	site=p


func _foot(x: float,z: float) -> Vector3:
	return Vector3(x,site.level(x,z),z)


func _bound(a: Vector3, b: Vector3, width: float, height: float, kind: StringName) -> void:
	var span := b-a
	var length := Vector2(span.x,span.z).length()
	var size := Vector3(width,height+absf(span.y),length+.034)
	site.env.obstacles.add_box((a+b)*.5,size,atan2(span.x,span.z),kind)


func edge(a: Vector3,b: Vector3,painted: bool,gate: bool,closed := false) -> void:
	kit.place(site.centre,site.yaw)
	var n := maxi(1,roundi(a.distance_to(b)/3.18))
	var colour := WHITE if painted else OAK
	var previous := a
	var join := n>>1
	for i in n+1:
		var pt := a.lerp(b,float(i)/n)
		pt.y=site.level(pt.x,pt.z)
		if i<n or not closed:
			var jamb := (gate and (i==join or i==join-1)) or i==0 or i==n
			var width := .192 if jamb else .131
			kit.part(pt+Vector3.UP*.643,Vector3(width,1.59 if jamb else 1.485,width),BARK,F.WOOD)
			if painted:
				kit.part(pt+Vector3.UP*.257,Vector3(width+.02,.63,width+.02),WHITE,F.LIME,R.CLOSE)
			if jamb:
				kit.part(pt+Vector3.UP*1.413,Vector3(.24,.086,.24),colour,F.MATT,R.CLOSE)
		if i>0:
			var entrance := gate and i==join
			var board := OAK if entrance else colour
			for ht in [.427,.824,1.23]:
				var shift: Vector3 = Vector3.UP*ht
				kit.beam(previous+shift,pt+shift,.073,.123,board,F.WOOD)
			if entrance:
				kit.beam(previous+Vector3.UP*.39,pt+Vector3.UP*1.27,.104,.124,board,F.WOOD)
			var world_a := site.centre+site.frame*previous
			var world_b := site.centre+site.frame*pt
			_bound(world_a+Vector3.UP*.65,world_b+Vector3.UP*.65,.132,1.36,&"fence")
			count+=1
		previous=pt


func paddock(c: Vector2, w: float, d: float) -> void:
	var frame := PackedVector3Array()
	for corner in [Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,-1)]:
		frame.append(_foot(c.x+corner.x*w*.5,c.y+corner.y*d*.5))
	for i in 4:
		edge(frame[i],frame[(i+1)%4],site.order%3==0,i==0,true)
	kit.place(site.centre,site.yaw)
	var tub := _foot(c.x-w*.5+1.2,c.y-1.39)
	kit.part(tub+Vector3.UP*.197,Vector3(1.11,.81,3.76),CONCRETE,F.PATIO)
	kit.part(tub+Vector3.UP*.609,Vector3(.874,.035,3.47),Color("355354"),F.GLASS)
	if not kit.active:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed=9314+site.order
	for j in (4+site.order%4):
		var uv := Vector2((j%3)*.25-.206,float(j/3)*.25-.218)
		var point := c+uv*Vector2(w,d)+Vector2(rng.randf_range(-.81,.81),rng.randf_range(-1.,1.))
		_cow(site.world(point.x,point.y),rng.randf_range(-PI,PI),j)
		animals+=1


func _cow(p: Vector3,heading: float,index: int) -> void:
	kit.place(p,heading)
	var coat: Color = COWS[(site.order+index)%COWS.size()]
	var face := Color("6a4b37") if index%2 else coat
	var graze := index%3!=0
	var head := Vector3(0.,.401 if graze else 1.156,1.183)
	kit.part(Vector3(0.,.939,0.),Vector3(.80,.838,2.05),coat,F.MATT,R.CLOSE,Vector3.ZERO,S.DOME)
	kit.part(Vector3(0.,.78 if graze else 1.05,.879),Vector3(.45,.506,.92),face,F.MATT,R.CLOSE,
			Vector3(.794 if graze else -.36,0.,0.),S.DOME)
	kit.part(head,Vector3(.41,.522,.686),face,F.MATT,R.CLOSE,Vector3(.74 if graze else .232,0.,0.),S.DOME)
	kit.part(head+Vector3(0.,-.117,.24),Vector3(.311,.195,.248),WIRE,F.MATT,R.CLOSE,Vector3.ZERO,S.DOME)
	var basis := Basis(Vector3.UP,heading)
	for side in [-1.,1.]:
		for end in [-1.,1.]:
			var foot := Vector3(.224*side,0.,.593*end+.07*side)
			var at := p+basis*foot
			foot.y=site.env.bed(at.x,at.z)-p.y
			kit.beam(foot,Vector3(.241*side,.826,.625*end),.116,.145,coat.darkened(.165),F.MATT,R.CLOSE)
		kit.part(head+Vector3(.232*side,.15,-.05),Vector3(.24,.087,.142),face.darkened(.147),F.MATT,R.CLOSE,
			Vector3(0.,0.,.34*side),S.DOME)
	kit.beam(Vector3(0.,1.143,-.92),Vector3(.138,.432,-1.094),.048,.04,face,F.MATT,R.CLOSE)


func laundry(c: Vector2) -> void:
	kit.place(site.centre,site.yaw)
	var a := _foot(c.x-2.92,c.y)
	var b := _foot(c.x+2.92,c.y)
	for q in [a,b]:
		kit.part(q+Vector3.UP*.963,Vector3(.091,2.21,.095),OAK,F.WOOD,R.CLOSE)
	kit.beam(a+Vector3.UP*1.96,b+Vector3.UP*1.96,.024,.022,WIRE,F.MATT,R.CLOSE)
	for i in 6:
		var height := .672+.11*((i+site.order)%4)
		var p := a.lerp(b,.114+.154*i)+Vector3.UP*(1.96-height*.5)
		var tint: Color = LAUNDRY[(i+site.order)%LAUNDRY.size()]
		var slope := atan2(b.y-a.y,5.84)
		kit.part(p,Vector3(.59,height,.045),tint,F.LIME,R.CLOSE,Vector3(.1+.065*i,.0,slope))
		kit.part(p+Vector3.UP*(height*.31),Vector3(.737,.232,.053),tint,F.LIME,R.CLOSE,Vector3(.19,.0,slope))


func _pole(p: Vector3, yaw: float, height: float) -> void:
	kit.place(p,yaw)
	kit.part(Vector3.UP*(height*.5-.15),Vector3(.242,height+.4,.204),CONCRETE,F.PATIO)
	kit.part(Vector3.UP*(height-.277),Vector3(1.466,.148,.159),OAK,F.WOOD)
	for sign_x in [-1.,1.]:
		kit.part(Vector3(sign_x*.601,height-.115,0.),Vector3(.137,.26,.137),Color("495558"),F.GLASS,R.CLOSE)
	kit.part(Vector3(0.,.68,.0),Vector3(.261,1.64,.224),WHITE,F.LIME,R.CLOSE)
	site.env.obstacles.add_box(p+Vector3.UP*(height*.5),Vector3(.252,height,.231),yaw,&"pole")
	posts+=1


func power() -> void:
	if not site.connected or site.drive.size()<3:
		return
	var origin := site.drive[0]
	var goal := site.drive[-1]
	var line := goal-origin
	var flat := Vector2(line.x,line.z).length()
	if flat<15.:
		return
	var side := Vector3(line.z,0.,-line.x).normalized()
	var sign_side := -1. if site.order%2 else 1.
	var yaw := atan2(line.x,line.z)
	var prev := Vector3.INF
	var start := maxi(0,site.drive.size()-2)
	for index in range(start,-1,-3):
		var p := site.drive[index]+side*(3.65*sign_side)
		p.y=site.env.bed(p.x,p.z)
		if p.y<Region.WATER+.24 or Plot.protected(p,8.) or Plot._lane_distance(p)<5.1:
			continue
		var h := 7.62 if index==start else 6.73
		_pole(p,yaw,h)
		var cap := p+Vector3.UP*h
		if prev!=Vector3.INF:
			_wire(prev,cap)
		prev=cap
		if index<3:
			break


func _wire(a: Vector3,b: Vector3) -> void:
	var count_spans := maxi(4,ceili(a.distance_to(b)/4.))
	var previous := a
	var sag := minf(1.178,.028*a.distance_to(b))
	kit.place(a)
	for i in range(1,count_spans+1):
		var t := float(i)/count_spans
		var next := a.lerp(b,t)-Vector3.UP*(sag*4.*t*(1.-t))
		kit.beam(previous-a,next-a,.039,.041,WIRE,F.MATT)
		previous=next
