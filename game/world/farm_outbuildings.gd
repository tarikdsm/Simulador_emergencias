# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Galpões abertos, depósitos de grãos e reservatórios com bases na cota real.

const Kit := preload("res://world/farm_kit.gd")
const Plot := preload("res://world/farm_plot.gd")
const F := Kit.Finish
const S := Kit.Shape
const R := Kit.Reach
const WOOD := Color("67462f")
const TRIM := Color("b5a98d")
const IRON := Color("747568")
const CEMENT := Color("958c78")
const LIME := Color("d5c6a1")
const STONE := Color("73644d")
const WARM := Color("985032")
const SHADE := Color("292921")
const RED := Color("96382b")
const GOLD := Color("b8944f")

var kit: Kit
var site: Plot


func _init(k: Kit, plot: Plot) -> void:
	kit=k
	site=plot


func barn(p: Vector3, w: float,d: float,heights: Vector2) -> void:
	var open := site.order%3!=0
	var corrugated := site.order%4!=0
	var h := 3.02+site.size*1.21
	var rise := d*(.148 if corrugated else .187)
	var x := w*.5
	var z := d*.5
	var floor_y := heights.y+.17
	p.y=floor_y
	var bottom := heights.x-floor_y-.24
	var height := h+rise-bottom
	site.env.obstacles.add_box(p+Vector3.UP*(bottom+height*.5),Vector3(w,height,d),site.yaw,&"barn")
	if not kit.active:
		return
	kit.place(p,site.yaw)
	var masonry := WARM if site.order%2 else LIME
	var roofing := IRON if corrugated else WARM
	if site.order%5==0:
		roofing=Color("a39885")
	kit.part(Vector3(0.,bottom*.5,0.),Vector3(w+.17,-bottom+.16,d+.15),STONE,F.STONE,R.SITE)
	kit.part(Vector3(0.,.052,0.),Vector3(w+.34,.197,d+.29),CEMENT,F.PATIO,R.SITE)
	kit.part(Vector3(0.,h*.5,-z),Vector3(w,h,.28),masonry,F.BRICK if site.order%2 else F.LIME,R.SITE)
	for sign_x in [-1.,1.]:
		kit.part(Vector3(x*sign_x,.61,0.),Vector3(.21,1.25,d),masonry,F.BRICK if site.order%2 else F.LIME,R.SITE)
		var beam_height := h-1.35
		for i in (17 if open else 1):
			var pos := Vector3(x*sign_x,1.22+beam_height*.5,(-z+.26)+(d-.52)*i/16. if open else 0.)
			kit.part(pos,Vector3(.142,beam_height,.236 if open else d),WOOD,F.WOOD,R.YARD if open else R.SITE)
		for v in [-1.,0.,1.]:
			var q := Vector3(x*sign_x,0.,z*v)
			kit.part(q+Vector3.UP*(h*.5),Vector3(.274,h,.272),WOOD,F.WOOD,R.SITE)
			kit.part(q+Vector3.UP*.344,Vector3(.381,.74,.401),LIME,F.LIME)
			kit.beam(q+Vector3.UP*(h-1.18),q+Vector3(-1.07*sign_x,h-.14,0.),.159,.18,WOOD,F.WOOD)
		for y in [1.23,h-.33]:
			kit.part(Vector3((x+.101)*sign_x,y,0.),Vector3(.137,.121,d+.18),WOOD,F.WOOD)
		kit.part(Vector3(0.,h-.121,z*sign_x),Vector3(w+.34,.226,.22),WOOD,F.WOOD,R.SITE)
		var angle: float = sign_x*atan2(rise,z)
		var half := z+.76
		var roof_pos := Vector3(0.,h+rise-half*.5*tan(absf(angle)),half*sign_x*.5)
		kit.part(roof_pos,Vector3(w+1.49,.161,half/cos(angle)+.05),roofing,
				F.ZINC if corrugated else F.CLAY,R.SITE,Vector3(angle,0.,0.))
		kit.part(Vector3(0.,h-.231,half*sign_x),Vector3(w+1.47,.217,.135),WOOD,F.WOOD)
		kit.beam(Vector3(-x,h-.12,z*sign_x),Vector3(-x,h+rise,.0),.14,.18,WOOD,F.WOOD)
		kit.beam(Vector3(x,h-.12,z*sign_x),Vector3(x,h+rise,.0),.14,.18,WOOD,F.WOOD)
	kit.part(Vector3(0.,h+rise+.07,0.),Vector3(w+1.53,.174,.37),roofing.darkened(.25),F.METAL)
	kit.part(Vector3(0.,h,0.),Vector3(w-.05,rise-.03,d),WOOD,F.WOOD,R.SITE,Vector3.ZERO,S.END)
	if not open:
		kit.part(Vector3(0.,h*.5,z),Vector3(w,h,.236),WOOD,F.WOOD,R.SITE)
		kit.part(Vector3(0.,h*.47,z+.152),Vector3(w*.52,h*.94,.136),SHADE,F.WOOD,R.SITE)
		for s in [-1.,1.]:
			kit.part(Vector3(s*w*.27,h*.456,z+.261),Vector3(w*.26,h*.91,.131),masonry,F.WOOD)
			kit.beam(Vector3(s*w*.16,.11,z+.353),Vector3(s*w*.38,h*.88,z+.353),.112,.15,TRIM,F.WOOD)
	else:
		# Balcão de ração, fardos de capim secos e carreta sob a cobertura.
		kit.part(Vector3(-x+.73,h*.485,z),Vector3(1.59,h*.895,.127),WOOD,F.WOOD)
		for row in 3:
			for i in 4-row:
				var bale := Vector3(-x+1.26+i*1.16+row*.5,.551+row*.841,z-2.61)
				kit.part(bale,Vector3(1.091,.84,1.64),GOLD.darkened((row+i%2)*.051),F.LIME)
				for sign_x in [-1.,1.]:
					kit.part(bale+Vector3.RIGHT*.306*sign_x,Vector3(.041,.855,1.682),TRIM,F.MATT,R.CLOSE)
		_cart(x*.48,z-.9)
	kit.part(Vector3(0.,h-.37,z+.178),Vector3(1.4,.167,.16),CEMENT,F.METAL,R.CLOSE)
	kit.part(Vector3(0.,h-.476,z+.184),Vector3(1.26,.062,.121),LIME,F.MATT,R.CLOSE)


func _cart(x: float,z: float) -> void:
	kit.part(Vector3(x,.72,z),Vector3(2.36,.207,3.24),RED,F.METAL)
	for side in [-1.,1.]:
		kit.part(Vector3(x+side*1.11,.466,z-.46),Vector3(.876,.36,.876),SHADE,F.MATT,R.YARD,
				Vector3(0,0,PI*.5),S.CYLINDER)
		kit.part(Vector3(x+side*1.3,.466,z-.46),Vector3(.414,.08,.414),TRIM,F.METAL,R.CLOSE,
				Vector3(0,0,PI*.5),S.CYLINDER)
		for y in [.912,1.21,1.51]:
			kit.part(Vector3(x+side*1.11,y,z),Vector3(.086,.213,3.207),RED,F.WOOD)
			kit.part(Vector3(x,y,z+side*1.56),Vector3(2.196,.213,.088),RED,F.WOOD)
		for row in [-1,0,1]:
			kit.part(Vector3(x+side*1.179,1.092,z+row*1.41),Vector3(.082,1.12,.101),IRON,F.METAL,R.CLOSE)
		kit.beam(Vector3(x+side*.82,.667,z+1.48),Vector3(x,.56,z+2.89),.12,.145,IRON,F.METAL)


func silo(p: Vector3, heights: Vector2) -> void:
	var rad := 2.24
	var rise := 1.58
	var h := 6.8+site.size*1.98
	var floor_y := heights.y+.23
	var bottom := heights.x-.32
	p.y=floor_y
	var tall := floor_y+h+rise-bottom
	site.env.obstacles.add_box(p+Vector3.UP*(bottom-floor_y+tall*.5),Vector3(2.*rad,tall,2.*rad),site.yaw,&"silo")
	if not kit.active:
		return
	kit.place(p,site.yaw)
	kit.post(Vector3.DOWN*(floor_y-bottom),rad+.19,floor_y-bottom+.15,CEMENT,F.PATIO,R.SITE)
	kit.post(Vector3.ZERO,rad,h,Color("a2a291"),F.ZINC,R.SITE)
	kit.post(Vector3.UP*h,rad+.18,rise,Color("777a71"),F.METAL,R.SITE,S.CAP)
	kit.post(Vector3.UP*(h+rise-.121),.339,.296,IRON,F.METAL)
	for i in 7:
		kit.post(Vector3.UP*(.396+i*(h-.5)/6.),rad+.034,.081,IRON,F.METAL)
	for side in [-1.,1.]:
		kit.part(Vector3(side*.276,h*.496,rad+.161),Vector3(.067,h+.29,.064),TRIM,F.METAL)
	for i in floori(h/.36):
		kit.part(Vector3(0.,.356+i*.36,rad+.171),Vector3(.54,.047,.052),IRON,F.METAL,R.CLOSE)
	kit.post(Vector3(rad+.191,0.,0.),.176,h+1.48,IRON,F.METAL)
	kit.beam(Vector3(rad+.19,h+1.46,0.),Vector3(0.,h+rise+.11,0.),.24,.219,IRON,F.METAL)


func tank(p: Vector3, heights: Vector2) -> void:
	var tall := site.order%3!=1
	var h := 3.84 if tall else 1.23
	var floor_y := heights.y+.161
	var bottom := heights.x-.2
	p.y=floor_y
	var extent := floor_y+h+1.306-bottom
	site.env.obstacles.add_box(p+Vector3.UP*(bottom-floor_y+extent*.5),Vector3(1.88,extent,1.88),site.yaw,&"tank")
	if not kit.active:
		return
	kit.place(p,site.yaw)
	var blue := Color("205a8b") if site.order%5 else Color("3c4e5e")
	var h0 := bottom-floor_y
	if tall:
		for sx in [-1.,1.]:
			for sz in [-1.,1.]:
				var q := Vector3(sx*.685,(h+h0)*.5,sz*.685)
				kit.part(q,Vector3(.184,h-h0,.184),WOOD,F.WOOD)
				kit.beam(Vector3(sx*.685,.21,sz*.685),Vector3(-sx*.685,h-.112,sz*.685),.105,.12,WOOD,F.WOOD)
			kit.beam(Vector3(sx*.685,.21,.685),Vector3(sx*.685,h-.112,-.685),.101,.12,WOOD,F.WOOD)
	else:
		kit.part(Vector3(0,(h+h0)*.5,0),Vector3(1.53,h-h0,1.53),WARM,F.BRICK)
	kit.part(Vector3.UP*(h-.06),Vector3(1.94,.192,1.94),CEMENT,F.PATIO)
	kit.post(Vector3.UP*h,.863,1.22,blue,F.MATT)
	for j in 4:
		kit.post(Vector3.UP*(h+.12+j*.247),.887,.072,blue.lightened(.081),F.MATT,R.CLOSE)
	kit.post(Vector3.UP*(h+1.14),.932,.148,blue.darkened(.21),F.MATT)
	kit.post(Vector3.UP*(h+1.27),.94,.18,blue,F.MATT,R.YARD,S.CAP)
	kit.part(Vector3(.792,(h+h0)*.5,.675),Vector3(.074,h-h0+1.16,.074),TRIM,F.METAL,R.CLOSE)
