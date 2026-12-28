# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Frota estacionada. Geometria original em metros, com a frente em +Z local.
## Cada modelo ocupa uma única superfície instanciada nas duas fileiras.
const Region = preload("res://world/region.gd")
enum Model { PICKUP, ESTATE, SERVICE }
const BODY := Color(1., 1., 1., 0.)
const BLACK := Color("11171a")
const TYRE := Color("25282a")
const TRIM := Color("353b3e")
const PLASTIC := Color("54595a")
const ALLOY := Color("aeb6b5")
const STEEL := Color("737c7e")
const GLASS := Color("293e49")
const LENS := Color("dce7e4")
const CREAM := Color("f4f0da")
const RED := Color("a40f0d")
const AMBER := Color("f99a18")
const TEAL := Color("164f59")
const ORANGE := Color("dd5220")
const WHEELBASE := 2.736
const WHEEL_Y := .352
const COLLISION := Vector3(1.93, 2., 4.7)

# A pintura vem da instância. Os demais componentes conservam sua própria
# cor, rugosidade e resposta metálica na mesma superfície opaca.
const FINISH := """
shader_type spatial;
varying vec3 finish;
void vertex() {
	vec3 srgb = mix(INSTANCE_CUSTOM.rgb, COLOR.rgb, COLOR.a);
	finish = mix(srgb / 12.92, pow((srgb + .055) / 1.055, vec3(2.4)), step(.04045, srgb));
	if (UV.x < .21 && UV.y > .35) {
		finish *= mix(.48, 1.3, smoothstep(1.06, 1.78, VERTEX.y));
	}
}
void fragment() {
	ALBEDO = finish;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
}
"""

# Oclusão local do assoalho e dos quatro pontos de contato. A sombra solar
# continuará a acompanhar o horário e a geometria real no restante do pátio.
const CONTACT := """
shader_type spatial;
render_mode unshaded, depth_draw_never;
void fragment() {
	vec2 p = abs(UV * 2. - 1.) * vec2(1.29, 2.61);
	float axle = length((p - vec2(.84, 1.368)) * vec2(1., .77));
	float skirt = length(max(vec2(0.), p - vec2(.62, 1.82)));
	float body = .26 * (1. - smoothstep(0., .61, skirt));
	float wheels = .54 * (1. - smoothstep(.05, .307, axle));
	ALBEDO = vec3(.008, .011, .014);
	ALPHA = (body + wheels) * (1. - smoothstep(106., 219., length(VERTEX)));
}
"""

class Batch:
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []

var _groups: Array[Batch] = [Batch.new(), Batch.new(), Batch.new()]
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _tints := PackedColorArray()
var _finish := PackedVector2Array()
var _indices := PackedInt32Array()
var _near := true


func build(parent: Node3D, region: Region) -> void:
	var apron := [Model.PICKUP, Model.SERVICE, Model.ESTATE, Model.PICKUP, Model.SERVICE]
	var paints := ["bd4828","ece6d6","23606b","686f72","f4b441"]
	for i in 5:
		_park(region, Vector3(142.,0.,271.+i*6.51), -.47, apron[i], Color(paints[i]))
	for slot in [[0, Model.ESTATE, "e5e3d7"], [2, Model.ESTATE, "324d5c"],
			[3, Model.SERVICE, "ede4ce"], [4, Model.PICKUP, "773530"],
			[7, Model.PICKUP, "6d8273"], [8, Model.ESTATE, "b8b1a1"],
			[9, Model.ESTATE, "293d4d"]]:
		_park(region, Vector3(188.,0.,310.+slot[0]*3.12), PI*.5, slot[1], Color(slot[2]))
	if DisplayServer.get_name() == "headless": return
	var shader := Shader.new()
	shader.code = FINISH
	var material := ShaderMaterial.new()
	material.shader = shader
	for model in _groups.size():
		var group := _groups[model]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = true
		instances.mesh = _model(model)
		instances.instance_count = group.transforms.size()
		for i in group.transforms.size():
			instances.set_instance_transform(i, group.transforms[i])
			instances.set_instance_custom_data(i, group.colors[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Frota" + str(model)
		node.multimesh = instances
		node.material_override = material
		node.visibility_range_end = 1300.
		parent.add_child(node)
	_contact_shadows(parent)
	_fuel_station(parent, material)


func _park(region: Region, p: Vector3, yaw: float, model: int, paint: Color) -> void:
	region.obstacles.add_box(p + Vector3.UP, COLLISION, yaw, &"van")
	_groups[model].transforms.append(Transform3D(Basis(Vector3.UP, yaw), p))
	_groups[model].colors.append(paint)


func _contact_shadows(parent: Node3D) -> void:
	var shader := Shader.new()
	shader.code = CONTACT
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = -118
	var base := PlaneMesh.new()
	base.size = Vector2(2.58,5.22)
	base.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = base
	var places: Array[Transform3D] = []
	for group in _groups: places.append_array(group.transforms)
	batch.instance_count = places.size()
	for i in places.size():
		batch.set_instance_transform(i, places[i].translated(Vector3.UP * .009))
	var node := MultiMeshInstance3D.new()
	node.name = "ContatoPneus"
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 270.
	parent.add_child(node)


func _model(model: int) -> ArrayMesh:
	_clear()
	var high := PackedInt32Array()
	for detailed in [true, false]:
		_near = detailed
		_indices = PackedInt32Array()
		_chassis(model)
		_cab(model)
		_nose(model)
		_tail(model)
		if model == Model.PICKUP: _bed()
		if model == Model.SERVICE: _equipment()
		if _near: high = _indices
	return _mesh(high, {.14: _indices})


func _clear() -> void:
	_points.clear()
	_normals.clear()
	_tints.clear()
	_finish.clear()
	_indices = PackedInt32Array()


func _mesh(high: PackedInt32Array, reductions := {}) -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _tints
	data[Mesh.ARRAY_TEX_UV] = _finish
	data[Mesh.ARRAY_INDEX] = high
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], reductions)
	return mesh


# Vértices em sentido anti-horário vistos de fora. O índice inverte a ordem
# para a convenção de faces do motor. Uma face pode ser uma tampa convexa.
func _face(poly: PackedVector3Array, tint: Color, rough := .41, metallic := .22,
		outward := Vector3.ZERO) -> void:
	var first := _points.size()
	var n := (poly[1] - poly[0]).cross(poly[2] - poly[0]).normalized()
	var flip := n.dot(outward) < 0.
	if flip: n = -n
	var response := Vector2(rough, metallic)
	for point in poly:
		_points.append(point)
		_normals.append(n)
		_tints.append(tint)
		_finish.append(response)
	for i in range(1, poly.size() - 1):
		_indices.append(first)
		_indices.append(first + (i if flip else i + 1))
		_indices.append(first + (i + 1 if flip else i))


func _span(a: PackedVector3Array, b: PackedVector3Array, tint: Color,
		rough := .41, metallic := .22) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		_face([a[i],a[j],b[j],b[i]], tint, rough, metallic)


func _box(p: Vector3, size: Vector3, tint: Color, rough := .41, metallic := .22,
		basis := Basis.IDENTITY) -> void:
	var x := basis.x * (size.x * .5)
	var y := basis.y * (size.y * .5)
	var z := basis.z * (size.z * .5)
	for s in [-1., 1.]:
		var q: Vector3 = p + x*s
		_face([q-y-z,q+y-z,q+y+z,q-y+z], tint, rough, metallic, x*s)
		q = p + y*s
		_face([q-x-z,q+x-z,q+x+z,q-x+z], tint, rough, metallic, y*s)
		q = p + z*s
		_face([q-x-y,q+x-y,q+x+y,q-x+y], tint, rough, metallic, z*s)


func _bar(a: Vector3, b: Vector3, width: float, depth: float, tint: Color) -> void:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < .99 else Vector3.FORWARD
	_box((a+b)*.5, Vector3(width,depth,d.length()), tint, .4, .32, Basis.looking_at(d,up))


# Paredes dos para-lamas e ombros da carroceria. Os recortes acompanham os
# pneus, deixando espaço livre no interior de cada caixa de roda.
func _station(z: float, bottom: float, width: float, top: float) -> PackedVector3Array:
	return [Vector3(-width+.055,bottom,z),Vector3(width-.055,bottom,z),
		Vector3(width,bottom+.075,z),Vector3(width,top-.086,z),
		Vector3(width-.066,top,z),Vector3(-width+.066,top,z),
		Vector3(-width,top-.086,z),Vector3(-width,bottom+.075,z)]


func _chassis(model: int) -> void:
	var deck := 1.15 if model == Model.SERVICE else 1.095
	var ring := _station(-2.262, .443, .867, deck-.012)
	_face(ring, BODY, .4, .24, Vector3.FORWARD)
	for axle in [-WHEELBASE * .5, WHEELBASE * .5]:
		var sections := 10 if _near else 4
		for i in sections + 1:
			var angle := PI * i / sections
			var z: float = axle - .434 * cos(angle)
			var rise := .432 * sin(angle)
			var bonnet := .088 * maxf(0., z-1.13)
			var next := _station(z, .333 + rise, .909, deck - bonnet)
			_span(ring, next, BODY)
			ring = next
		for side in [-1.,1.]:
			_wheel(axle, side)
			if _near: _arch(axle, side)
		if _near: _box(Vector3(0,.321,axle),Vector3(1.6,.124,.132),BLACK,.74,.05)
	var end := _station(2.227, .43, .821, deck-.166)
	_span(ring, end, BODY)
	_face(end, BODY, .4, .24, Vector3.BACK)
	_box(Vector3(0,.443,0),Vector3(1.49,.24,4.11),BLACK,.86,0.)
	for s in [-1.,1.]:
		_box(Vector3(.903*s,.376,0), Vector3(.069,.118,1.874), TRIM, .73, .02)
		if _near:
			_box(Vector3(.909*s,.483,0), Vector3(.017,.025,1.78), ALLOY,.32,.71)
			if model != Model.SERVICE:
				_box(Vector3(.916*s,.779,0), Vector3(.019,.035,1.79), PLASTIC)
			_box(Vector3(.904*s,.444,-1.957), Vector3(.047,.21,.26),TRIM,.7,.12)


func _arch(z: float, side: float) -> void:
	var center := Vector3(.91*side,WHEEL_Y,z)
	var steps := 14
	var liner := PackedVector3Array()
	for i in steps:
		var a := PI * i / steps
		var b := PI * (i + 1) / steps
		var u := Vector3(0,sin(a),cos(a))
		var v := Vector3(0,sin(b),cos(b))
		var edge := Vector3(.021*side,0,0)
		if i == 0: liner.append(center+u*.423-edge*1.8)
		liner.append(center+v*.423-edge*1.8)
		_face([center+u*.414+edge,center+v*.414+edge,center+v*.482,center+u*.482],
				TRIM,.68,.04,Vector3.RIGHT*side)
		_face([center+u*.414+edge,center+v*.414+edge,center+v*.414-edge*6.,center+u*.414-edge*6.],
				BLACK,.9,0.,-u)
	_face(liner,BLACK,.97,0.,Vector3.RIGHT*side)


func _wheel(z: float, side: float) -> void:
	var center := Vector3(0,WHEEL_Y,z)
	var segments := 20 if _near else 8
	var rim := PackedVector3Array()
	var inside := PackedVector3Array()
	for i in segments:
		var a := TAU * i / segments
		var b := TAU * (i+1) / segments
		var u := Vector3(0,sin(a),cos(a))
		var v := Vector3(0,sin(b),cos(b))
		var axis := Vector3.RIGHT*side
		var outer := center + axis*.949
		var inner := center + axis*.723
		var bevel := axis*(.031 if _near else 0.)
		var edge := .312 if _near else WHEEL_Y
		inside.append(inner+u*WHEEL_Y)
		_face([inner+u*WHEEL_Y,inner+v*WHEEL_Y,outer+v*WHEEL_Y-bevel,outer+u*WHEEL_Y-bevel], BLACK,.83,0.,u)
		if _near:
			_face([outer+u*WHEEL_Y-bevel,outer+v*WHEEL_Y-bevel,outer+v*edge,outer+u*edge], TYRE,.74,0.,u+axis)
		_face([outer+u*edge,outer+v*edge,outer+v*.216,outer+u*.216], TYRE,.77,0.,axis)
		rim.append(outer+u*.216)
		if _near:
			_face([outer+u*.214+axis*.006,outer+v*.214+axis*.006,
					outer+v*.185+axis*.01,outer+u*.185+axis*.01], ALLOY,.3,.72,axis)
			if i % 4 == 0:
				var q := outer+axis*.011
				_face([q+u*.054,q+v*.054,q+v*.195,q+u*.195],ALLOY,.34,.66,axis)
	_face(rim, TRIM if _near else ALLOY, .47, .44, Vector3.RIGHT*side)
	_face(inside,BLACK,.83,0.,Vector3.LEFT*side)
	if _near:
		var cap := PackedVector3Array()
		for i in 10:
			var a := TAU*i/10.
			cap.append(center+Vector3(.962*side, .077*sin(a), .077*cos(a)))
		_face(cap, ALLOY, .28, .72, Vector3.RIGHT*side)


func _cab(model: int) -> void:
	var service := model == Model.SERVICE
	var pickup := model == Model.PICKUP
	var belt := 1.15 if service else 1.095
	var height := 1.892 if service else (1.729 if pickup else 1.689)
	var rear := -.835 if pickup else (-2.208 if service else -2.17)
	var rear_roof := -.72 if pickup else (-2.146 if service else -1.874)
	var front := 1.492 if service else 1.143
	var front_roof := 1.095 if service else .524
	var base := PackedVector3Array([Vector3(-.864,belt-.04,rear),Vector3(.864,belt-.04,rear),
			Vector3(.864,belt-.04,front),Vector3(-.864,belt-.04,front)])
	var top := PackedVector3Array([Vector3(-.765,height,rear_roof),Vector3(.765,height,rear_roof),
			Vector3(.765,height,front_roof),Vector3(-.765,height,front_roof)])
	for i in 4:
		var j := (i+1) % 4
		_face([base[i],top[i],top[j],base[j]],BODY)
	_face(top,BODY,.33,.28,Vector3.UP)
	var roof_z := (rear_roof + front_roof)*.5
	var length := front_roof-rear_roof
	_box(Vector3(0,height+.012,roof_z),Vector3(1.46,.037,length-.058),BODY,.32,.28)
	_glazing(base[2],base[3],top[2],top[3],Vector3.BACK)
	if not service: _glazing(base[0],base[1],top[0],top[1],Vector3.FORWARD)
	var pillar := .279 if service else .057
	for s in [-1.,1.]:
		_side_glass(s,belt,height,pillar,front-.108,pillar,front_roof-.073)
		if not service:
			var split := -.734 if pickup else -.959
			_side_glass(s,belt,height,split,pillar-.065,split+.064,pillar-.065)
			if not pickup:
				_side_glass(s,belt,height,rear+.144,split-.06,rear_roof+.069,split-.08)
		_box(Vector3(.916*s,belt-.109,.037),Vector3(.016,.033,2.016),TRIM,.56,.08)
		if service:
			_side_livery(s,belt,height)
		if not _near: continue
		for seam in [pillar, -.786 if pickup else (-.935 if not service else -1.43), 1.064]:
			_box(Vector3(.914*s,belt-.336,seam),Vector3(.011,.503,.012),TRIM,.66,.02)
		for handle in [pillar+.149, -.59 if pickup else -.78]:
			_box(Vector3(.915*s,belt-.165,handle),Vector3(.016,.064,.212),BLACK,.62,.06)
			_box(Vector3(.934*s,belt-.153,handle),Vector3(.03,.037,.18),ALLOY,.3,.55)
		# Espelho, suporte, filete do vidro e calha de teto.
		_bar(Vector3(.842*s,belt+.041,front-.225), Vector3(.971*s,belt+.128,front-.33),.046,.048,TRIM)
		_box(Vector3(.997*s,belt+.152,front-.33),Vector3(.18,.125,.105),TRIM,.48,.08)
		_box(Vector3(.997*s,belt+.191,front-.313),Vector3(.19,.058,.087),BODY)
		_box(Vector3(.997*s,belt+.145,front-.388),Vector3(.15,.091,.016),GLASS,.13,.77)
		_box(Vector3(.704*s,height+.034,roof_z),Vector3(.025,.024,length-.074),TRIM,.49,.12)
		if model == Model.ESTATE:
			for z in [rear_roof+.29,front_roof-.31]:
				_box(Vector3(.622*s,height+.063,z),Vector3(.063,.072,.181),TRIM)
			_box(Vector3(.622*s,height+.102,roof_z),Vector3(.048,.046,length-.39),ALLOY,.36,.63)
		var blade := Vector3(.55*s,belt+.05,lerpf(front,front_roof,.09/(height-belt+.04))+.031)
		var tip := Vector3(.08*s,belt+.074,lerpf(front,front_roof,.114/(height-belt+.04))+.031)
		_bar(blade,tip,.014,.017,BLACK)
		_bar(Vector3(.504*s,belt+.004,front-.007),blade.lerp(tip,.55),.012,.012,TRIM)


func _glazing(a: Vector3, b: Vector3, c: Vector3, d: Vector3, end: Vector3) -> void:
	for glass in [false,true]:
		var edge := .076 if glass else .047
		var low := .103 if glass else .061
		var high := .871 if glass else .912
		var offset := end * (.022 if glass else .012)
		var left := a.lerp(c, low) + offset
		var right := b.lerp(d, low) + offset
		var ltop := a.lerp(c, high) + offset
		var rtop := b.lerp(d, high) + offset
		_face([left.lerp(right,edge),right.lerp(left,edge),rtop.lerp(ltop,edge),ltop.lerp(rtop,edge)],
				GLASS if glass else BLACK, .17 if glass else .55, .46 if glass else .04, end)


func _flank(side: float, base: float, high: float, z0: float, z1: float, z2: float, z3: float,
		lower: float, upper: float, offset: float, tint: Color, rough := .38, metal := .23) -> void:
	var x0 := (.864 - .099*lower + offset) * side
	var x1 := (.864 - .099*upper + offset) * side
	var y0 := lerpf(base-.04, high, lower)
	var y1 := lerpf(base-.04, high, upper)
	_face([Vector3(x0,y0,z0),Vector3(x0,y0,z1),Vector3(x1,y1,z3),Vector3(x1,y1,z2)],
			tint, rough, metal, Vector3.RIGHT*side)


func _side_glass(s: float, base: float, high: float, a: float, b: float,
		c: float, d: float) -> void:
	_flank(s,base,high,a,b,c,d,.043,.906,.009,BLACK,.53,.06)
	_flank(s,base,high,a+.036,b-.035,c+.036,d-.034,.111,.847,.019,GLASS,.18,.44)


func _side_livery(s: float, base: float, high: float) -> void:
	_flank(s,base,high,-2.084,.193,-2.033,.193,.114,.858,.008,STEEL,.46,.08)
	_flank(s,base,high,-2.056,.164,-2.005,.164,.163,.818,.016,BODY)
	_box(Vector3(.917*s,.861,-.065),Vector3(.014,.107,3.53),TEAL)
	_box(Vector3(.918*s,.934,-.065),Vector3(.014,.031,3.527),ORANGE)
	if not _near: return
	# Identidade de pátio com duas faixas e uma asa em três traços.
	for i in 3:
		var z0 := -.82 + i*.109
		var z1 := -.35 - i*.046
		_flank(s,base,high,z0,z1,z0-.08,z1-.08,.59-.115*i,.68-.115*i,.023,TEAL)
	for i in 8:
		var z := -1.722+.14*i
		_box(Vector3(.926*s,.835+.052*(i%2),z),Vector3(.008,.051,.135),CREAM)
	_box(Vector3(.917*s,.618,-.02),Vector3(.021,.027,1.609),STEEL,.33,.48)


func _nose(model: int) -> void:
	var van := model == Model.SERVICE
	var wagon := model == Model.ESTATE
	var y := .746 if van else (.783 if wagon else .734)
	var grille := .773 if wagon else (.69 if van else .917)
	var tall := .175 if wagon else (.304 if van else .261)
	# Para-choque com cantos chanfrados e abas que acompanham o para-lama.
	var back := _station(2.102,.366,.878,.593)
	var face := _station(2.315,.366,.805,.593)
	var bumper := BODY if wagon else TRIM
	_span(back,face,bumper,.53,.08)
	_face(face,bumper,.5,.08,Vector3.BACK)
	_box(Vector3(0,y,2.237),Vector3(grille,tall,.041),BLACK,.63,.01)
	if not van:
		_box(Vector3(0,y+tall*.5,2.264),Vector3(grille+.025,.027,.028),ALLOY,.27,.68)
	if wagon:
		_box(Vector3(0,.532,2.307),Vector3(1.372,.105,.038),BLACK)
		_box(Vector3(0,.364,2.201),Vector3(1.547,.083,.155),TRIM)
	for s in [-1.,1.]:
		var lamp := Vector3((.42 + grille * .249)*s,y+.023,2.235)
		var width := .828-grille*.5
		_box(lamp, Vector3(width,tall*.78,.048),BLACK,.47,.09)
		if van:
			for offset in [-.083,.083]:
				var center := lamp+Vector3(offset*s,0,.029)
				_roundel(center,.079,ALLOY)
				_roundel(center+Vector3.BACK*.006,.058,LENS)
		else:
			_box(lamp+Vector3(-.023*s,.01,.03),Vector3(width-.09,tall*.52,.031),LENS,.21,.34)
		_box(lamp+Vector3((width*.5-.044)*s,.01,.035),Vector3(.058,tall*.56,.043),AMBER,.29,.13)
		if not _near: continue
		if not van:
			_box(lamp+Vector3(-.022*s,.012,.048),Vector3(.021,tall*.62,.008),ALLOY,.21,.42)
		_box(Vector3(.634*s,.478,2.321),Vector3(.162,.087,.02),BLACK,.55,.03)
		_box(Vector3(.635*s,.479,2.333),Vector3(.111,.052,.01),LENS,.23,.39)
		var hood := .056 if van else 0.
		_bar(Vector3(.668*s,1.099+hood,1.168), Vector3(.608*s,1.039+hood,1.795),.018,.012,BODY)
	if not _near: return
	if wagon:
		for i in range(-3,4):
			_box(Vector3(i*.104,y,2.263),Vector3(.021,.143,.014),STEEL,.32,.59)
	else:
		for i in range(-1,2):
			_box(Vector3(0,y+tall*.29*i,2.264),Vector3(grille-.044,.019,.019),PLASTIC if van else ALLOY,.33,.55)
		_box(Vector3(0,.353,2.169),Vector3(1.08,.064,.189),PLASTIC)
	_plate(1.,.463,2.323)


func _roundel(center: Vector3, radius: float, tint: Color) -> void:
	var ring := PackedVector3Array()
	var segments := 12 if _near else 6
	for i in segments:
		var a := TAU*i/segments
		ring.append(center + radius*Vector3(cos(a),sin(a),0.))
	_face(ring,tint,.29,.43,Vector3.BACK)


func _plate(s: float, y: float, z: float) -> void:
	_box(Vector3(0,y,z),Vector3(.425,.125,.019),CREAM,.35,.22)
	_box(Vector3(0,y+.043,z+s*.013), Vector3(.426,.028,.011),TEAL)
	for x in [-.168,.168]:
		_box(Vector3(x,y,z+s*.013), Vector3(.015,.015,.014),TRIM)


func _tail(model: int) -> void:
	_box(Vector3(0,.474,-2.255),Vector3(1.75,.167,.18),TRIM,.69,.04)
	for side in [-1.,1.]:
		var p := Vector3(.738*side,.811,-2.274)
		_box(p,Vector3(.193,.349,.069),BLACK)
		_box(p+Vector3(0,0,-.016),Vector3(.166,.32,.068),RED,.24,.1)
		_box(p+Vector3(0,.006,-.052),Vector3(.165,.063,.012),LENS,.26,.2)
		if _near:
			_box(p+Vector3(0,.117,-.054),Vector3(.165,.054,.012),AMBER,.24,.1)
			_box(Vector3(.623*side,.736,-2.27),Vector3(.012,.387,.021),BLACK)
			_box(Vector3(.641*side,.431,-2.349),Vector3(.15,.039,.012),RED)
	if not _near: return
	_plate(-1.,.724,-2.279)
	_box(Vector3(0,.946,-2.284), Vector3(.326,.075,.054),TRIM)
	_box(Vector3(0,.945,-2.309), Vector3(.245,.029,.018),STEEL,.33,.49)
	if model == Model.ESTATE:
		_box(Vector3(0,1.696,-1.936),Vector3(1.52,.043,.16),BODY)
		_box(Vector3(0,1.684,-2.024),Vector3(.63,.036,.018),RED)


func _bed() -> void:
	_box(Vector3(0,1.102,-1.556),Vector3(1.583,.028,1.31),BLACK,.83,0.)
	for s in [-1.,1.]:
		_box(Vector3(.824*s,1.125,-1.555),Vector3(.131,.231,1.347),BODY)
		_box(Vector3(.822*s,1.245,-1.555),Vector3(.145,.032,1.379),TRIM,.7,.03)
		if _near:
			_box(Vector3(.704*s,1.157,-1.425),Vector3(.16,.135,.737),TRIM)
			_bar(Vector3(.713*s,1.232,-.967),Vector3(.713*s,1.597,-1.02),.06,.06,ALLOY)
			_bar(Vector3(.713*s,1.563,-1.012),Vector3(.713*s,1.213,-1.457),.05,.05,ALLOY)
	_box(Vector3(0,1.122,-2.18),Vector3(1.684,.165,.117),BODY)
	_box(Vector3(0,1.209,-2.177),Vector3(1.696,.031,.138),TRIM)
	if not _near: return
	_box(Vector3(0,1.598,-1.019),Vector3(1.5,.074,.073),ALLOY,.31,.63)
	for i in range(-5,6):
		_box(Vector3(i*.111,1.119,-1.506),Vector3(.037,.018,1.179),TRIM,.72,.07)


func _equipment() -> void:
	_box(Vector3(0,1.943,.826),Vector3(1.154,.053,.183),TRIM,.67,.04)
	var rake := Basis(Vector3.RIGHT,.079)
	_box(Vector3(0,1.488,-2.189),Vector3(.022,.732,.031),TRIM,.52,.02,rake)
	for s in [-1.,1.]:
		_box(Vector3(.384*s,1.981,.826),Vector3(.373,.037,.15),AMBER,.21,.12)
		_box(Vector3(.373*s,1.518,-2.188),Vector3(.658,.383,.039),TRIM,.47,.08,rake)
		_box(Vector3(.373*s,1.518,-2.211),Vector3(.607,.325,.016),GLASS,.18,.42,rake)
		if _near:
			for i in 3:
				var x: float = s*(.176 + .163*i)
				_bar(Vector3(x,1.121,-2.219),Vector3(x+s*.211,1.272,-2.206),.083,.015,ORANGE)
			_box(Vector3(.065*s,1.265,-2.213),Vector3(.039,.194,.046),BLACK,.59,.09,rake)
			for h in [1.244,1.627]:
				_box(Vector3(.749*s,h,-2.224+(h-1.11)*.079),Vector3(.094,.043,.056),STEEL,.4,.33,rake)
	if _near:
		for z in [-1.673,.171]:
			_box(Vector3(0,1.967,z),Vector3(1.573,.046,.071),ALLOY,.34,.56)
			for s in [-1.,1.]:
				_box(Vector3(.69*s,1.933,z),Vector3(.092,.085,.098),TRIM)


# Bomba e acessórios alinhados com os volumes já registrados em club.gd e
# scenery.gd. Uma superfície local cobre os dois tanques e o dispensador.
func _fuel_station(parent: Node3D, material: ShaderMaterial) -> void:
	_clear()
	for x in [0.,6.]:
		_tank(x)
	_dispenser()
	var node := MeshInstance3D.new()
	node.name = "Abastecimento"
	node.mesh = _mesh(_indices)
	node.position = Vector3(137,0,381)
	node.material_override = material
	node.visibility_range_end = 418.
	parent.add_child(node)
	_mark(node,Vector3(-6.653,2.138,0),"AVGAS",.168,CREAM)
	_mark(node,Vector3(-6.695,1.721,-.283),"0000,0   L",.117,BLACK)
	for i in 2:
		_mark(node,Vector3(6*i - 2.358,2.86,-.142),"0%d" % (i+1),.483,CREAM)


func _mark(parent: Node3D, p: Vector3, text: String, size: float, ink: Color) -> void:
	var tag := Label3D.new()
	tag.position = p
	tag.rotation.y = -PI*.5
	tag.font = preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
	tag.font_size = 64
	tag.pixel_size = size / 49.
	tag.text = text
	tag.outline_size = 0
	tag.double_sided = false
	tag.modulate = ink
	tag.visibility_range_end = 140.
	parent.add_child(tag)


func _pipe(path: PackedVector3Array, r: float, color: Color, axis: Vector3) -> void:
	# Leito contínuo para que os cotovelos e as mangueiras não tenham frestas.
	var previous := PackedVector3Array()
	for i in path.size():
		var tangent := (path[mini(path.size()-1,i+1)] - path[maxi(i-1,0)]).normalized()
		var u := axis.cross(tangent).normalized()
		var v := tangent.cross(u)
		var ring := PackedVector3Array()
		for j in 8:
			var a := TAU*j/8.
			ring.append(path[i]+r*(u*cos(a)+v*sin(a)))
		if i > 0:
			_span(previous,ring,color,.58 if color == TYRE else .33,.03 if color == TYRE else .56)
		else:
			_face(ring,color,.41,.24,-tangent)
		if i == path.size()-1: _face(ring,color,.41,.24,tangent)
		previous = ring


func _tank(x: float) -> void:
	var p := Vector3(x,0,0)
	_box(p+Vector3(-2.301,2.86,-.142),Vector3(.089,.778,.977),TEAL)
	_box(p+Vector3(-2.321,2.406,-.142),Vector3(.041,.054,.969),ORANGE)
	# Corrimãos e montantes com abertura voltada para a escada.
	for h in [6.224,6.691]:
		var edge := PackedVector3Array()
		for i in 25:
			var a := .205 + (TAU-.41)*i/24.
			var foot := p + Vector3(2.094*sin(a),5.91,-2.094*cos(a))
			edge.append(foot + Vector3.UP*(h - 5.91))
			if h > 6.5 and i % 3 == 0:
				_bar(foot,edge[-1],.044,.044,STEEL)
		_pipe(edge,.03,AMBER,Vector3.UP)
	for s in [-1.,1.]:
		for h in [.602,2.36,4.66,5.832]:
			_bar(p+Vector3(.31*s,h,-2.553),p+Vector3(.31*s,h,-2.08),.061,.063,STEEL)
		_bar(p+Vector3(.31*s,6.403,-2.55),p+Vector3(.42*s,6.689,-2.04),.052,.052,AMBER)
		# Pequenas tubulações junto à parede. O vão entre bomba e tanque fica livre.
		var z: float = s * 1.058
		_pipe([p+Vector3(-1.78,.73,z),p+Vector3(-2.241,.73,z),
			p+Vector3(-2.344,.691,z),p+Vector3(-2.392,.577,z),p+Vector3(-2.392,0.,z)],.079,STEEL,Vector3.BACK)
		_box(p+Vector3(-2.213,.727,z),Vector3(.134,.201,.205),TEAL)
		_box(p+Vector3(-2.216,.868,z),Vector3(.038,.174,.044),STEEL)
		_box(p+Vector3(-2.216,.953,z),Vector3(.094,.04,.272),RED)
	_pipe([p+Vector3(-1.784,0.,1.649), p+Vector3(-1.784,5.89,1.649),
		p+Vector3(-1.718,6.008,1.649),p+Vector3(-1.602,6.038,1.649),
		p+Vector3(-.715,6.038,1.649),p+Vector3(-.631,5.99,1.649),p+Vector3(-.604,5.85,1.649)],.074,STEEL,Vector3.BACK)
	for h in [1.155,3.561,5.552]:
		_box(p+Vector3(-1.718,h,1.624),Vector3(.316,.071,.21),TEAL)


func _dispenser() -> void:
	var p := Vector3(-6.,0.,0.)
	_box(p+Vector3(0,.082,0),Vector3(1.229,.158,2.444),TRIM)
	_box(p+Vector3(0,2.325,0),Vector3(1.271,.117,2.531),STEEL)
	_box(p+Vector3(0,2.143,0),Vector3(1.236,.254,2.45),TEAL)
	_box(p+Vector3(-.611,1.704,0),Vector3(.063,.642,1.958),TRIM)
	_box(p+Vector3(-.65,1.704,-.283),Vector3(.059,.41,1.02),BLACK)
	_box(p+Vector3(-.683,1.704,-.283),Vector3(.012,.295,.846),Color("b2ccac"),.24,.04)
	_box(p+Vector3(-.65,1.707,.515),Vector3(.053,.416,.344),STEEL)
	for i in 3:
		for j in 4:
			_box(p+Vector3(-.691,1.846-j*.094,.419+i*.093),Vector3(.028,.066,.072),CREAM if j < 3 else TEAL)
	_box(p+Vector3(-.656,1.601,.832),Vector3(.038,.19,.179),AMBER)
	_pipe([p+Vector3(-.672,1.601,.832),p+Vector3(-.727,1.601,.832)],.056,RED,Vector3.UP)
	for z in [-3.,0.,3.]:
		_box(p+Vector3(-1.,.026,z),Vector3(.387,.052,.387),TRIM)
		for y in [.791,1.034]:
			_pipe([p+Vector3(-1.,y,z),p+Vector3(-1.,y+.07,z)],.165,TRIM,Vector3.RIGHT)
	for side in [-1.,1.]:
		var s: float = side
		_box(p+Vector3(-.599,.681,s*.849),Vector3(.04,.923,.049),TEAL)
		var hose := PackedVector3Array()
		hose.append(p+Vector3(.38,2.027,s*1.169))
		hose.append(p+Vector3(.424,1.88,s*1.318))
		hose.append(p+Vector3(.433,.728,s*1.355))
		for i in 13:
			var a := PI*i/12.
			hose.append(p+Vector3(-.083+.512*cos(a), .675-.472*sin(a), s*1.355))
		hose.append(p+Vector3(-.656,1.042,s*1.331))
		hose.append(p+Vector3(-.655,1.243,s*1.197))
		_pipe(hose,.038,TYRE,Vector3.BACK)
		_box(p+Vector3(-.61,1.319,s*1.076),Vector3(.09,.643,.142),BLACK)
		var handle := p+Vector3(-.717,1.343,s*1.127)
		_box(handle,Vector3(.104,.268,.147),TEAL,.48,.11,Basis(Vector3.RIGHT,-.23*s))
		_bar(handle+Vector3(0,.104,-.029*s),p+Vector3(-.614,1.614,.998*s),.068,.072,ALLOY)
		for j in 6:
			_box(p+Vector3(-.606,.452+j*.064,.519*s),Vector3(.026,.024,.427),TRIM)
