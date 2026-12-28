# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Uma quadra conserva os quatro floats da implantação e deriva seu próprio acesso.
## +Z aponta para a fachada e, nos novos sítios, para o terreiro junto à estrada.

const Region := preload("res://world/region.gd")
const LEGACY_DEPTHS := {
	Vector2i(-136,1200): 10.7601900101,
	Vector2i(-1,1185): 10.7248802185,
	Vector2i(104,1372): 8.1404542923,
	Vector2i(2244,1182): 11.1238136292,
}
enum Form { SIMPLE, PORCH, HIPPED, ELL, RANCH }
var env: Region
var seed_point := Vector3.ZERO
var centre := Vector3.ZERO
var frame := Basis.IDENTITY
var yaw := 0.
var order := 0
var size := 0.
var width := 0.
var depth := 0.
var porch := 0.
var form := 0
var ground_span := Vector2.ZERO
var road := Vector3.ZERO
var connected := false
var guarded := false
var rng := RandomNumberGenerator.new()
var barn_side := 1.
var legacy_y := 0.
var drive := PackedVector3Array()
var original_tree := Vector2.INF


static func protected(p: Vector3, padding := 0.) -> bool:
	return (absf(p.x)<195.+padding and absf(p.z)<5200.+padding
			or absf(p.x+3650.)<185.+padding and absf(p.z-1570.)<2450.+padding
			or absf(p.x-2120.)<185.+padding and absf(p.z+260.)<2450.+padding)


func _init(region: Region, record: Vector4, index: int, tree := Vector2.INF) -> void:
	env=region
	order=index
	size=record.w
	rng.seed=507328+index*28333
	seed_point=Vector3(record.x,0.,record.y)
	centre=seed_point
	guarded = protected(centre)
	if tree.is_finite() and not guarded:
		original_tree=tree
		var delta := Vector2(record.x,record.y)-tree
		var clear := tree + (delta.normalized() if delta.length()>.01 else Vector2.RIGHT)*14.2
		centre=Vector3(clear.x,0.,clear.y)
	road = _road(centre)
	width = 9.2 + size*5.6 + rng.randf_range(-.8,1.)
	depth = rng.randf_range(6.9,9.8)
	form = rng.randi_range(Form.SIMPLE,Form.HIPPED)
	if size>.61 and index%3!=1:
		form=Form.ELL
	elif size>.39 and index%3==1:
		form=Form.RANCH
	if guarded:
		form=Form.HIPPED if index%2 else Form.SIMPLE
		width=10.+size*4.5
		var key := Vector2i(roundi(record.x),roundi(record.y))
		depth=LEGACY_DEPTHS.get(key,9.5)
		yaw=record.z
		legacy_y=env.ground(centre.x,centre.z)
		for axis in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
			legacy_y=maxf(legacy_y,env.ground(centre.x+axis.x*5.,centre.z+axis.z*5.))
		legacy_y+=.18
	else:
		yaw=atan2(road.x-centre.x,road.z-centre.z)+rng.randf_range(-.13,.13)
		if form in [Form.PORCH,Form.ELL,Form.RANCH]:
			porch=rng.randf_range(1.62,2.29)
	frame=Basis(Vector3.UP,yaw)
	ground_span=span(centre,yaw,width+.32,depth+.32,porch)
	if not guarded and ground_span.y-ground_span.x>2.7:
		_select_bench()
	centre.y=ground_span.y+.22
	barn_side = -1. if index%2==0 else 1.
	_route()


func _select_bench() -> void:
	# Procurar um patamar no próprio lote antes de aceitar um porão alto.
	var dx := env.bed(centre.x+5.,centre.z)-env.bed(centre.x-5.,centre.z)
	var dz := env.bed(centre.x,centre.z+5.)-env.bed(centre.x,centre.z-5.)
	var contour := atan2(dx,dz)
	if cos(contour-yaw)<0.:
		contour+=PI
	var angle := rotate_toward(yaw,contour,1.22)
	var trial := span(centre,angle,width+.32,depth+.32,porch)
	if trial.y-trial.x+.18<ground_span.y-ground_span.x:
		yaw=angle
		frame=Basis(Vector3.UP,yaw)
		ground_span=trial
	var slope := ground_span.y-ground_span.x
	if slope<3.18:
		return
	width=minf(width,9.5)
	depth=6.42
	porch=0.
	form=Form.SIMPLE
	yaw=contour
	frame=Basis(Vector3.UP,yaw)
	ground_span=span(centre,yaw,width+.32,depth+.32)
	slope=ground_span.y-ground_span.x
	if slope<3.38:
		return
	var best := slope
	var original_yaw := yaw
	var radius := 25. if slope>4.3 else 14.
	for attempt in 20:
		var theta := TAU*attempt/10.
		var step := radius*(.55 if attempt<10 else 1.)
		var p := seed_point + Vector3(cos(theta),0.,sin(theta))*step
		if original_tree.distance_squared_to(Vector2(p.x,p.z))<196.:
			continue
		if protected(p,12.) or _lane_distance(p)<15.:
			continue
		angle = original_yaw + .28*sin(theta)
		var pad := span(p,angle,width+.32,depth+.32,porch)
		var score := pad.y-pad.x+step*.035
		if score<best and pad.x>Region.WATER+.7:
			best=score
			centre=p
			yaw=angle
			ground_span=pad
	if ground_span.y-ground_span.x>3.45:
		width=minf(width,8.7)
		depth=6.2
		porch=0.
		form=Form.SIMPLE
		ground_span=span(centre,yaw,width+.32,depth+.32)
	frame=Basis(Vector3.UP,yaw)


func world(x: float, z: float) -> Vector3:
	var q := centre+frame*Vector3(x,0.,z)
	q.y=env.ground(q.x,q.z)
	return q


func level(x: float,z: float) -> float:
	return world(x,z).y-centre.y


func span(p: Vector3, angle: float, w: float, d: float, extra := 0.) -> Vector2:
	# Extrema of a linear surface occur at corners, grid posts, or intersections
	# of a footprint edge with the X, Z and X+Z grid lines.
	var a := Vector2(w*.5,0.).rotated(-angle)
	var b := Vector2(0.,(d+extra)*.5).rotated(-angle)
	var c := Vector2(p.x,p.z)+Vector2(0.,extra*.5).rotated(-angle)
	var corners := PackedVector2Array([c-a-b,c+a-b,c+a+b,c-a+b])
	var lo := Vector2.INF
	var hi := -Vector2.INF
	var values := PackedFloat32Array()
	var prev := corners[-1]
	for pt in corners:
		values.append(env.bed(pt.x,pt.y))
		lo=lo.min(pt)
		hi=hi.max(pt)
		var aa := Vector3(prev.x,prev.y,prev.x+prev.y)
		var bb := Vector3(pt.x,pt.y,pt.x+pt.y)
		for j in 3:
			var first := ceilf(minf(aa[j],bb[j])/Region.STEP)*Region.STEP
			var last := maxf(aa[j],bb[j])
			while first<last and absf(bb[j]-aa[j])>.00001:
				var crosspoint := prev.lerp(pt,(first-aa[j])/(bb[j]-aa[j]))
				values.append(env.bed(crosspoint.x,crosspoint.y))
				first+=Region.STEP
		prev=pt
	for z in range(ceili(lo.y/Region.STEP),ceili(hi.y/Region.STEP)):
		for x in range(ceili(lo.x/Region.STEP),ceili(hi.x/Region.STEP)):
			var pt := Vector2(x,z)*Region.STEP
			var rel := (pt-c).rotated(angle).abs()
			if rel.x<w*.5 and rel.y<(d+extra)*.5:
				values.append(env.bed(pt.x,pt.y))
	var low := INF
	var high := -INF
	for value in values:
		low=minf(low,value)
		high=maxf(high,value)
	return Vector2(low,high)


static func _east(z: float) -> float:
	return 690.+180.*sin(z/630.)+90.*cos(z/247.)


static func _south(x: float) -> float:
	return 1270.+186.*sin(x/653.)-80.*sin(x/390.)


static func _west(z: float) -> float:
	var river := -1460.+360.*sin(z/855.)+220.*sin(z/337.+1.)+70.*sin(z/152.)
	return river - 790. - 530.*exp(-pow((z+3150.)/1380.,2.))


static func _club(x: float) -> float:
	return 339.+24.*sin((x-156.)/109.)


static func _lane_distance(p: Vector3) -> float:
	var nearest := minf(absf(_east(p.z)-p.x),absf(_south(p.x)-p.z))
	if p.z> -1880.:
		nearest=minf(nearest,absf(_west(p.z)-p.x))
	if p.x>=187. and p.x<805.:
		nearest=minf(nearest,absf(_club(p.x)-p.z))
	return nearest


func _road(p: Vector3) -> Vector3:
	var nearest := INF
	var end := p+Vector3.BACK*41.
	for offset in range(-80,81,8):
		var z := p.z+offset
		var x := p.x+offset
		var points := PackedVector2Array([Vector2(_east(z),z),Vector2(x,_south(x))])
		if z> -1870.:
			points.append(Vector2(_west(z),z))
		if x>=187. and x<804.:
			points.append(Vector2(x,_club(x)))
		for point in points:
			var dist := point.distance_squared_to(Vector2(p.x,p.z))
			if dist>nearest or dist>141.*141.:
				continue
			var y := env.bed(point.x,point.y)
			if y<Region.WATER+.3:
				continue
			var slope := Vector2(env.bed(point.x+8.,point.y)-env.bed(point.x-8.,point.y),
					env.bed(point.x,point.y+8.)-env.bed(point.x,point.y-8.)).length()/16.
			if slope>.39:
				continue
			nearest=dist
			end=Vector3(point.x,y,point.y)
			connected=true
	return end


func _route() -> void:
	var start := world(0.,depth*.5+porch+5.1)
	if guarded:
		start = centre + (road-centre).normalized()*(width*.5+4.)
		start.y = env.ground(start.x,start.z)
	var side := Vector3(road.z-start.z,0.,start.x-road.x).normalized()
	var curve := rng.randf_range(-.14,.14)*start.distance_to(road)
	var backwards := not guarded and frame.z.dot(road-start)<-.1
	if backwards:
		drive.append(start)
		start=world(-width*.5-4.,depth*.5+porch+4.)
		drive.append(start)
		start=world(-width*.5-4.,-depth*.5-2.)
	var segments := clampi(ceili(start.distance_to(road)/11.),2,14)
	for k in segments+1:
		var t := float(k)/segments
		var q := start.lerp(road,t) + side*(curve*sin(t*PI))
		q.y=env.ground(q.x,q.z)
		if q.y<Region.WATER+.2:
			connected=false
			break
		drive.append(q)
