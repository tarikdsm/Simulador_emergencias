# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Casas de duas ou quatro águas, alpendres, puxados, escadas e porões de pedra.

const Kit := preload("res://world/farm_kit.gd")
const Plot := preload("res://world/farm_plot.gd")
const F := Kit.Finish
const R := Kit.Reach
const S := Kit.Shape
const FORM := Plot.Form
const WALLS := [Color("d8c9a8"),Color("995639"),Color("dcd3be"),Color("879e8b"),
		Color("be8c49"),Color("b57b61"),Color("76979a"),Color("9e8969"),Color("e3dfce")]
const PAINT := [Color("29585d"),Color("336265"),Color("593024"),Color("255174"),Color("4e6845"),
		Color("813f32"),Color("466d8b"),Color("3b5949")]
const ROOFS := [Color("ad5530"),Color("713926"),Color("9f6846"),Color("875541"),
		Color("8f3d22"),Color("777970"),Color("525554")]
const TIMBER := Color("5b3c28")
const CREAM := Color("e7dcbc")
const GLASS := Color("223638")
const SHADE := Color("292822")
const STONE := Color("796754")
const STEP := Color("b39777")
const RUST := Color("a74e31")
const PIPE := Color("9c9689")

var k: Kit
var site: Plot
var wall: Color
var trim: Color
var roof: Color
var wall_finish := F.LIME
var roof_finish := F.CLAY
var high: float
var rise: float
var has_hip: bool
var annex := false
var footprint_low := 0.
var footprint_high := 0.


func build(kit: Kit, plot: Plot) -> void:
	k=kit
	site=plot
	var rng := site.rng
	# O sorteio conserva os três intervalos originais. Outras escolhas
	# deste mesmo gerador definem as dimensões e os obstáculos do lote.
	var wall_index := rng.randi_range(0,WALLS.size()-1)
	wall=WALLS[wall_index]
	trim=PAINT[rng.randi_range(0,PAINT.size()-1)]
	var roof_index := rng.randi_range(0,ROOFS.size()-1)
	roof=ROOFS[roof_index]
	wall_finish = F.BRICK if wall_index == 1 else F.LIME
	roof_finish = F.ZINC if roof_index == 5 and site.form in [FORM.SIMPLE,FORM.PORCH] else F.CLAY
	# Nas encostas há reboco queimado de sol. Junto às baixadas a telha
	# envelhece em tons escuros. O acabamento acompanha também o puxado.
	var upland := smoothstep(6.,139.,site.centre.y)
	var patina := .5 + .5 * sin(site.order * 5.237 + site.size * 9.41)
	wall = wall.lerp(Color("c8ad83"), .21 * upland * patina).darkened(.13 * patina)
	roof = roof.lerp(Color("584f3e"), (.13 + .27 * (1. - upland)) * patina)
	if wall_index in [1,3,6,7] and site.order % 3 != 0:
		trim = Color("d2c7a9")
	high=rng.randf_range(2.99,3.46)
	rise=rng.randf_range(.32,.445)*(site.depth*.5+.56)
	if site.guarded:
		high=2.91
		rise=1.51
	has_hip=site.form in [FORM.HIPPED,FORM.ELL,FORM.RANCH]
	footprint_low=site.ground_span.x-.37
	footprint_high=site.centre.y
	if site.guarded:
		var original := Vector3(site.centre.x,site.legacy_y,site.centre.z)
		site.env.obstacles.add_box(original+Vector3.UP*1.22,Vector3(site.width,6.42,site.depth),site.yaw,&"house")
	else:
		var height := high+rise+site.centre.y-footprint_low
		var centre := Vector3(site.centre.x,footprint_low+height*.5,site.centre.z)
		site.env.obstacles.add_box(centre,Vector3(site.width,height,site.depth),site.yaw,&"house")
		if site.porch>0.:
			var deck := site.centre+site.frame*Vector3(0.,0.,(site.depth+site.porch)*.5)
			var h := site.centre.y+2.84-footprint_low
			deck.y=footprint_low+h*.5
			site.env.obstacles.add_box(deck,Vector3(site.width,h,site.porch),site.yaw,&"house")
	if site.form==FORM.ELL:
		_annex()
	if not k.active:
		return
	k.place(site.centre,site.yaw)
	var width := site.width
	var depth := site.depth
	var x := width*.5
	var z := depth*.5
	_base(width,depth,high,footprint_low-site.centre.y)
	_top(width,depth,high,rise,has_hip)
	_cellar(x,z)
	var finish := trim.darkened(.10)
	k.part(Vector3(0,.22,0),Vector3(width+.092,.36,depth+.092),finish,F.LIME)
	for side in [-1.,1.]:
		for end in [-1.,1.]:
			k.part(Vector3((x-.035)*side,high*.5,(z-.035)*end),Vector3(.215,high,.215),
					trim if has_hip else wall.darkened(.115),F.LIME)
		for back in [-1.,1.]:
			_window(Vector3(x*side,1.61,(z-1.63)*back),side*PI*.5,1.21,site.porch==0.)
	var pair := 2 if width>12.2 else 1
	for side in [-1.,1.]:
		var dx: float = side*(2.41 if pair==2 else x*.59)
		_window(Vector3(dx,1.63,z),0.,1.24,true)
		_window(Vector3(dx,1.66,-z),PI,1.17,false)
		if pair==2:
			_window(Vector3(side*(x-1.47),1.63,z),0.,1.09,true)
	_door(z)
	if site.porch>0.:
		_veranda(x,z,site.porch)
	_stairs(z+site.porch)
	if site.order%4!=2:
		_chimney(x,z)
	if site.order%7==1 or site.form==FORM.RANCH:
		_solar(z)
	# Downspout, meter box and aged skirting on the service wall.
	k.part(Vector3(x+.08,high*.48,z*.70),Vector3(.092,high,.085),PIPE,F.METAL,R.CLOSE)
	k.part(Vector3(x+.1,1.53,.24),Vector3(.19,.52,.36),Color("a6a59a"),F.METAL,R.CLOSE)
	k.part(Vector3(x+.21,1.58,.24),Vector3(.04,.21,.22),SHADE,F.GLASS,R.CLOSE)


func _base(w: float,d: float,h: float,bottom: float) -> void:
	k.part(Vector3(0,bottom*.5,0),Vector3(w+.19,-bottom+.04,d+.19),STONE,F.STONE,R.SITE)
	k.part(Vector3(0,h*.5,0),Vector3(w,h,d),wall,wall_finish,R.SITE)
	k.part(Vector3(0,.014,0),Vector3(w+.27,.133,d+.27),Color("ad9d84"),F.PATIO)
	k.part(Vector3(0,h-.095,0),Vector3(w+.13,.21,d+.13),wall.darkened(.24),F.LIME)
	k.part(Vector3(0,h-.182,0),Vector3(w+.18,.086,d+.18),CREAM,F.LIME,R.CLOSE)


func _top(w: float,d: float,h: float,pitch: float,hip: bool) -> void:
	var x := w*.5+.59
	var z := d*.5+.61
	if hip:
		k.part(Vector3(0,h,0),Vector3(x*2.,pitch,z*2.),roof,roof_finish,R.SITE,Vector3.ZERO,S.HIP)
		for sx in [-1.,1.]:
			for sz in [-1.,1.]:
				k.beam(Vector3(x*.392*sx,h+pitch,0.),Vector3(x*sx,h,z*sz),.154,.14,roof.darkened(.17),F.MATT)
	else:
		k.part(Vector3(0.,h,0.),Vector3(w-.033,pitch-.010,z*2.),wall,wall_finish,R.SITE,Vector3.ZERO,S.END)
		for side in [-1.,1.]:
			k.part(Vector3(0,h+pitch*.5,z*.5*side),Vector3(x*2.,.145,sqrt(z*z+pitch*pitch)+.084),
					roof,roof_finish,R.SITE,Vector3(side*atan2(pitch,z),0.,0.))
			for end in [-1.,1.]:
				k.beam(Vector3(x*end,h,z*side),Vector3(x*end,h+pitch,0.),.12,.164,roof.darkened(.26),F.MATT)
	k.part(Vector3(0,h-.06,0),Vector3(x*2.,.186,z*2.),TIMBER,F.WOOD,R.SITE)
	k.part(Vector3(0,h+pitch+.043,0),Vector3(x*(.79 if hip else 2.)+.067,.155,.205),
		roof.lightened(.065),F.MATT)
	for end in [-1.,1.]:
		k.part(Vector3(0.,h-.081,z*end),Vector3(2.*x,.19,.082),roof.darkened(.16),F.WOOD)
		for i in range(ceili(w/.71)):
			var pos := Vector3(-w*.5+.23+i*.71,h-.193,(z-.315)*end)
			k.part(pos,Vector3(.084,.135,.62),TIMBER,F.MATT,R.CLOSE)


func _window(c: Vector3, yaw: float, w: float, open: bool) -> void:
	var save := k.anchor
	k.anchor *= Transform3D(Basis(Vector3.UP,yaw),c)
	k.part(Vector3(0,0,.037),Vector3(w+.19,1.51,.11),trim,F.WOOD,R.SITE)
	k.part(Vector3(0,0,.109),Vector3(w-.067,1.303,.056),GLASS,F.GLASS)
	k.part(Vector3(0,0,.154),Vector3(.066,1.32,.052),CREAM,F.MATT)
	k.part(Vector3(0,-.761,.118),Vector3(w+.3,.136,.33),CREAM,F.LIME)
	for offset in [-.235,.22]:
		k.part(Vector3(0,offset,.145),Vector3(w-.04,.052,.053),CREAM,F.MATT,R.CLOSE)
	if open:
		for s in [-1.,1.]:
			k.part(Vector3((w*.5+.26)*s,.0,.105),Vector3(.368,1.40,.083),trim,F.WOOD)
			for y in [-.44,.44]:
				k.part(Vector3((w*.5+.26)*s,y,.16),Vector3(.374,.066,.052),trim.darkened(.26),F.WOOD,R.CLOSE)
			for i in 2:
				k.part(Vector3((w*.5+.195+.13*i)*s,0.,.148),Vector3(.016,1.29,.022),trim.darkened(.33),F.MATT,R.CLOSE)
	k.anchor=save


func _door(z: float) -> void:
	k.part(Vector3(0.,1.161,z+.052),Vector3(1.48,2.32,.173),trim,F.WOOD,R.SITE)
	k.part(Vector3(0.,1.067,z+.154),Vector3(1.229,2.12,.071),trim.darkened(.21),F.WOOD)
	k.part(Vector3(0.,2.31,z+.181),Vector3(1.34,.26,.08),GLASS,F.GLASS,R.CLOSE)
	for x in [-.3,.3]:
		for y in [.51,1.44]:
			k.part(Vector3(x,y,z+.20),Vector3(.47,.798,.034),trim,F.WOOD,R.CLOSE)
	k.part(Vector3(.486,1.,z+.257),Vector3(.116,.081,.116),Color("bc914f"),F.METAL,R.CLOSE)
	k.part(Vector3(1.01,2.18,z+.17),Vector3(.206,.317,.232),Color("ecd7ac"),F.MATT,R.CLOSE)
	k.part(Vector3(1.01,2.38,z+.17),Vector3(.294,.13,.286),TIMBER,F.WOOD,R.CLOSE)


func _stairs(z: float) -> void:
	var previous := Vector3(.96,.86,z)
	var end := previous
	for i in range(1,36):
		var x := 1.85 if i<4 else 1.69
		var pos := z+.33*(i-.5)
		var top := .063-float(i)*.174
		var soil := minf(site.level(-x*.5,pos),site.level(x*.5,pos))-.13
		if soil>top:
			break
		k.part(Vector3(0.,(top+soil)*.5,pos),Vector3(x,top-soil,.351),STONE,F.STONE)
		k.part(Vector3(0,top,pos),Vector3(x+.051,.071,.381),STEP,F.PATIO)
		end = Vector3(.851,top+.86,pos)
		if i>3 and i%3==0:
			k.part(Vector3(.851,top+.439,pos),Vector3(.087,.898,.087),trim,F.WOOD)
	if end.z-z>1.23:
		k.part(previous-Vector3.UP*.41,Vector3(.094,.95,.094),trim,F.WOOD)
		k.part(end-Vector3.UP*.41,Vector3(.094,.95,.094),trim,F.WOOD)
		k.beam(previous,end,.097,.082,trim,F.WOOD)


func _veranda(x: float,z: float,d: float) -> void:
	var deck := z+d*.5
	var ground := footprint_low-site.centre.y
	k.part(Vector3(0,ground*.5,deck),Vector3(x*2.+.09,-ground,d+.11),STONE,F.STONE,R.SITE)
	k.part(Vector3(0,.018,deck),Vector3(x*2.+.21,.112,d+.19),Color("b6926a"),F.PATIO)
	var over := d+.46
	var eave := 2.49
	k.part(Vector3(0,2.735,z+over*.5),Vector3(x*2.+.72,.124,sqrt(over*over+.49*.49)),
		roof,roof_finish,R.SITE,Vector3(atan(.49/over),0.,0.))
	k.part(Vector3(0,eave,z+over),Vector3(x*2.+.82,.19,.15),roof.darkened(.22),F.WOOD)
	k.part(Vector3(0,2.365,z+d-.16),Vector3(x*2.,.22,.193),TIMBER,F.WOOD)
	for side in [-1.,1.]:
		for u in [x-.24,x*.345]:
			k.part(Vector3(side*u,1.26,z+d-.16),Vector3(.176,2.47,.176),trim,F.WOOD)
			k.part(Vector3(side*u,.24,z+d-.16),Vector3(.294,.43,.294),CREAM,F.LIME)
			for j in [-1.,1.]:
				k.beam(Vector3(side*u,1.85,z+d-.16),Vector3(side*u+j*.48,2.34,z+d-.16),
						.118,.105,trim,F.MATT,R.CLOSE)
		if site.order%3!=1:
			for h in [.26,.958]:
				k.part(Vector3(side*(x*.67-.12),h,z+d-.16),Vector3(x*.65-.15,.094,.124),trim,F.WOOD)
			for t in range(1,10):
				k.part(Vector3(side*lerpf(x*.345,x-.24,t*.1),.609,z+d-.16),Vector3(.064,.672,.074),
						CREAM,F.MATT,R.CLOSE)
	# Banco de tábuas e vasos ficam do lado protegido da varanda.
	k.part(Vector3(-x*.57,.512,z+.52),Vector3(1.84,.096,.51),TIMBER,F.WOOD,R.CLOSE)
	k.part(Vector3(-x*.57,.856,z+.32),Vector3(1.84,.35,.079),TIMBER,F.WOOD,R.CLOSE)
	for s in [-1.,1.]:
		k.part(Vector3(-x*.57+s*.71,.28,z+.52),Vector3(.093,.48,.41),TIMBER,F.WOOD,R.CLOSE)
	for i in 3:
		var pot := Vector3(1.62+i*.69,.081,z+.49)
		k.post(pot,.191,.32,RUST,F.LIME,R.CLOSE)
		k.post(pot+Vector3.UP*.29,.21,.078,RUST.darkened(.16),F.MATT,R.CLOSE)
		k.part(pot+Vector3.UP*.51,Vector3(.49,.43,.5),Color("3b5526"),F.MATT,R.CLOSE,Vector3.ZERO,S.DOME)


func _annex() -> void:
	var w := site.width*.41
	var d := site.depth*.74
	var p := site.world(-site.barn_side*(site.width-w)*.5,-(site.depth+d)*.5+.19)
	var heights := site.span(p,site.yaw,w+.26,d+.26)
	if heights.y>site.centre.y-.04 or heights.y-heights.x>2.8 or site.centre.y-heights.x>3.86:
		return
	if Plot.protected(p,9.):
		return
	p.y=site.centre.y
	var top := high+rise*.51
	var height := p.y-heights.x+top+.32
	site.env.obstacles.add_box(p+Vector3.UP*(top-height*.5),Vector3(w,height,d),site.yaw,&"house")
	annex=true
	if k.active:
		k.place(p,site.yaw)
		_base(w,d,high-.49,heights.x-p.y-.32)
		_top(w,d,high-.49,rise*.71,true)
		_window(Vector3(0.,1.56,-d*.5),PI,1.12,true)
		for s in [-1.,1.]:
			_window(Vector3(w*.5*s,1.54,-.5),s*PI*.5,1.27,false)


func _cellar(x: float,z: float) -> void:
	# Expor respiros e portinholas apenas no lado alto do porão.
	var save := k.anchor
	for edge in 4:
		var angle := PI*.5*edge
		var front := Basis(Vector3.UP,angle)
		var length := z if edge%2 else x
		var distance := x if edge%2 else z
		if edge==0 and site.porch>0.:
			distance+=site.porch
		var offset := front.z*(distance+.103)
		k.anchor = save*Transform3D(front,offset)
		for sign_x in [-1.,1.]:
			var dx: float = sign_x*length*.496
			var middle := offset+front.x*dx
			if site.level(middle.x,middle.z)>-1.06:
				continue
			var slot := Vector3(dx,-.55,.01)
			k.part(slot,Vector3(1.11,.513,.12),STEP,F.STONE)
			k.part(slot+Vector3(0.,-.019,.068),Vector3(.897,.358,.065),SHADE,F.WOOD)
			k.part(slot+Vector3(0.,.196,.081),Vector3(1.175,.106,.183),CREAM,F.STONE)
			for i in range(-2,3):
				k.part(slot+Vector3(i*.157,-.018,.124),Vector3(.038,.379,.042),PIPE,F.METAL,R.CLOSE)
		if edge==0:
			continue
		var base := maxf(site.level(offset.x-front.x.x*.73,offset.z-front.x.z*.73),
				site.level(offset.x+front.x.x*.73,offset.z+front.x.z*.73))
		if base< -2.07:
			k.part(Vector3(0.,base+1.,.038),Vector3(1.375,2.002,.121),TIMBER,F.WOOD)
			for height in [.37,1.66]:
				k.part(Vector3(0.,base+height,.108),Vector3(1.241,.136,.082),TIMBER.lightened(.094),F.WOOD)
			k.part(Vector3(0.,base+2.021,.094),Vector3(1.53,.122,.297),CREAM,F.STONE)
			k.part(Vector3(0.,base+.031,.22),Vector3(1.58,.179,.49),STEP,F.PATIO)
	k.anchor=save


func _chimney(x: float,z: float) -> void:
	var pos := Vector3(-x*.36,high+rise,-z*.207)
	k.part(pos,Vector3(.63,1.87,.63),RUST,F.BRICK,R.YARD)
	k.part(pos+Vector3.UP*.93,Vector3(.77,.139,.77),CREAM,F.PATIO)
	k.part(pos+Vector3.UP*1.064,Vector3(.64,.166,.64),SHADE,F.MATT)
	k.part(pos+Vector3.UP*1.19,Vector3(.84,.128,.84),RUST,F.CLAY)


func _solar(z: float) -> void:
	var angle := atan2(rise,z+.61)
	var x := site.width*.114
	var p := Vector3(x,high+rise*.50+.132,(z+.61)*.5)
	for j in [-1.,0.,1.]:
		var q: Vector3 = p+Vector3.RIGHT*(j*1.114)
		k.part(q,Vector3(1.112,.102,1.86),PIPE,F.METAL,R.YARD,Vector3(angle,0.,0.))
		k.part(q+Vector3.UP*.061,Vector3(1.054,.042,1.792),Color("263b49"),F.SOLAR,R.YARD,Vector3(angle,0.,0.))
