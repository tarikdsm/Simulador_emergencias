# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Calota circular de carga já aberta. Construção original do Serra do Vento.
## Uma única superfície com cor de vértice cobre tecido, tirantes e fardo.
const GORES := 16
const SEGMENTS := 6
const RADIUS := 3.4
const HEIGHT := 2.1
const SKIRT := 1.8
const VENT := 0.24
const PACK := Vector3(0.0,-3.47,0.0)
const CREAM := Color("fff3d6")
const ORANGE := Color("e95825")
const GOLD := Color("ffa735")
const TAPE := Color("293f4d")
const DARK := Color("122b38")
const ROPE := Color("e4cfac")
const RINGS := [0.0,0.02,0.14,0.26,0.38,0.50,0.62,0.75,0.85,0.94,0.98,1.0]

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()


func make() -> MeshInstance3D:
	for k in GORES:
		_gore(k)
		var angle := TAU * k / GORES
		var start := _cloth(angle,1.0)
		var end := PACK + Vector3(.31*signf(cos(angle+.08)),.42,.31*signf(sin(angle+.08)))
		var junction := end + Vector3(0,.44,0)
		_cord(start,junction,.009,ROPE)
		if k%4 == 0:
			_cord(junction,end,.022,GOLD,6)
			_cord(junction+.028*Vector3.UP,junction-.058*Vector3.UP,.045,TAPE,6)
			_cord(end+.064*Vector3.UP,end,.045,DARK,6)
	_parcel()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var fabric := StandardMaterial3D.new()
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.vertex_color_use_as_albedo = true
	fabric.albedo_color = Color(.70,.70,.70)
	fabric.roughness = 0.85
	mesh.surface_set_material(0,fabric)
	var instance := MeshInstance3D.new()
	instance.name = "Paraquedas"
	instance.mesh = mesh
	return instance


static func _cloth(azimuth: float, t: float) -> Vector3:
	var polar := lerpf(asin(VENT/RADIUS),PI*0.5,t)
	var scallop := sin(0.5*GORES*azimuth)
	var bulge := scallop * scallop * sin(0.5*PI*t)
	var r := sin(polar)*(RADIUS - .075 + .15 * bulge)
	var h := SKIRT + HEIGHT*cos(polar) + .11 * bulge
	return Vector3(r*cos(azimuth),h,r*sin(azimuth))


static func _normal(angle: float, t: float) -> Vector3:
	var tangent := _cloth(angle+.0005,t)-_cloth(angle-.0005,t)
	var radial := _cloth(angle,t+.0005)-_cloth(angle,t-.0005)
	return tangent.cross(radial).normalized()


func _gore(k: int) -> void:
	# Os quatro painéis adjacentes usam os mesmos pontos e normais da calota.
	const STRIDE := SEGMENTS+1
	var position := PackedVector3Array()
	var normal := PackedVector3Array()
	var shades := PackedFloat32Array()
	for i in STRIDE:
		shades.append(1.0-.23*pow(cos(PI*i/SEGMENTS),6))
	for t: float in RINGS:
		for i in STRIDE:
			var theta := TAU*(k+float(i)/SEGMENTS)/GORES
			position.append(_cloth(theta,t))
			normal.append(_normal(theta,t))
	var paint := CREAM if k%4 in [0,1] else ORANGE
	for j in RINGS.size()-1:
		var color := paint
		if j == 0 or j == RINGS.size()-2: color = DARK
		elif j == RINGS.size()-4: color = TAPE
		elif j == RINGS.size()-3: color = GOLD
		var first := j*STRIDE
		for i in SEGMENTS:
			var a := first+i
			var b := a+STRIDE
			var shade0 := shades[i]
			var shade1 := shades[i+1]
			_triangle(position[a],position[b],position[b+1],normal[a],normal[b],normal[b+1],
				color,Vector3(shade0,shade0,shade1))
			_triangle(position[a],position[b+1],position[a+1],normal[a],normal[b+1],normal[a+1],
				color,Vector3(shade0,shade1,shade1))
		_cord(position[first],position[first+STRIDE],.011,TAPE,3)


func _triangle(a: Vector3,b: Vector3,c: Vector3,na: Vector3,nb: Vector3,nc: Vector3,tint: Color,
		shade := Vector3.ONE) -> void:
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	normals.append(na)
	normals.append(nb)
	normals.append(nc)
	var col := tint.srgb_to_linear()
	if shade==Vector3.ONE:
		colors.append(col)
		colors.append(col)
		colors.append(col)
	else:
		colors.append(Color(col.r*shade.x,col.g*shade.x,col.b*shade.x))
		colors.append(Color(col.r*shade.y,col.g*shade.y,col.b*shade.y))
		colors.append(Color(col.r*shade.z,col.g*shade.z,col.b*shade.z))


func _cord(a: Vector3,b: Vector3,r: float,tint: Color,segments := 4) -> void:
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x)<.9 else Vector3.BACK).normalized()
	for i in segments:
		var n0 := u.rotated(axis,i*TAU/segments)
		var n1 := u.rotated(axis,(i+1)*TAU/segments)
		_triangle(a+r*n0,b+r*n0,b+r*n1,n0,n0,n1,tint)
		_triangle(a+r*n0,b+r*n1,a+r*n1,n0,n1,n1,tint)


func _box(offset: Vector3, size: Vector3, tint: Color) -> void:
	var center := PACK + offset
	for i in 3:
		var u := Vector3.ZERO
		var v := Vector3.ZERO
		u[(i+1)%3] = 0.5*size[(i+1)%3]
		v[(i+2)%3] = 0.5*size[(i+2)%3]
		for side in [-1,1]:
			var n := Vector3.ZERO
			n[i] = side
			var p := center+n*size[i]*.5
			var t: Vector3 = side*v
			_triangle(p-u-t,p-u+t,p+u+t,n,n,n,tint)
			_triangle(p-u-t,p+u+t,p+u-t,n,n,n,tint)


func _parcel() -> void:
	_box(Vector3.ZERO,Vector3(.94,.78,.94),ORANGE)
	_box(Vector3(0,.35,0),Vector3(.965,.095,.965),GOLD)
	_box(Vector3(0,-.38,0),Vector3(.98,.08,.98),DARK)
	for s in [-1,1]:
		_box(Vector3(s*.31,0,0),Vector3(.078,.85,.99),TAPE)
		_box(Vector3(0,0,s*.31),Vector3(.99,.86,.078),TAPE)
		_box(Vector3(0,.02,.474*s),Vector3(.38,.24,.01),CREAM)
		_box(Vector3(0,.02,.482*s),Vector3(.15,.07,.01),TAPE)
	_box(Vector3(0,-.24,0),Vector3(.97,.058,.97),DARK)
