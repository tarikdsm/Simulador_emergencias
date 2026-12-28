# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Recorta apenas o revestimento da semiasa esquerda. Preserva a fronteira
## exata do painel e as demais superfícies, incluindo luzes e tirantes.

const STEPS := 96
const INBOARD := 3.30
const OUTBOARD := 4.81
const FIRST := .18475 # amostra 8 de 24, bordo de ataque em t=0
const LAST := .739
const AXIS := Vector3(0.,1.,0.)
const TEMPLATE := Vector4(-4.12,.910195,.11,.25)
var _origin: Vector3
var _centre: Vector2
var _radius: float
var _sheet := 0.
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _tag := PackedVector2Array()
var _indices := PackedInt32Array()
var removed := 0
var rim_top := PackedInt32Array()
var rim_bottom := PackedInt32Array()


# Perfil e torção geométrica de tools/aircraft/foils.py no trecho trapezoidal.
static func chord(x: float) -> Vector2:
	var k := (absf(x) - 2.37) / 2.94
	return Vector2(-.633 + .158*k, 1.604 - .378*k)


static func skin(q: Vector2, side: float) -> Vector3:
	var section := chord(q.x)
	var t := clampf((q.y - section.x) / section.y,0.,1.)
	var camber := .125*(.8*t-t*t) if t < .4 else (.2+.8*t-t*t)/18.
	var thickness := .2969*sqrt(t) - .126*t - .3516*t*t + .2843*t*t*t - .1015*t*t*t*t
	var x := absf(q.x) - .46
	var h := .778 + .029*x + section.y*(camber + side*.60*thickness + (.4-t)*(.027-.021*x/5.04))
	return Vector3(q.x,h,q.y)


static func _normal(q: Vector2, side: float) -> Vector3:
	var dz := skin(q+Vector2(0.,.003),side).y - skin(q-Vector2(0.,.003),side).y
	return Vector3(.029,1.,-dz/.006).normalized() * side


func _vertex(p: Vector3, n: Vector3, style: float) -> int:
	var id := _vertices.size()
	_vertices.append(p - _origin)
	_normals.append(n.normalized())
	_uv.append(Vector2(absf(p.x)/5.6, (p.z+.8)/3.8 + (.5 if n.y < 0. else 0.)))
	_tag.append(Vector2(style,_sheet))
	return id


func _triangle(a: int, b: int, c: int) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)


func _quad(a: int, b: int, c: int, d: int) -> void:
	_triangle(a,b,c)
	_triangle(a,c,d)


func _plate(a: Vector3, b: Vector3, c: Vector3, d: Vector3, style: float) -> void:
	var n := (c-a).cross(b-a).normalized()
	_quad(_vertex(a,n,style),_vertex(b,n,style),_vertex(c,n,style),_vertex(d,n,style))


# Retira triângulos inteiros entre nervuras e determina as duas bordas
# pelo grafo dos índices. Não há comparação de posição em ponto flutuante
# entre a peça nova e o contorno que ficou na asa.
func _cut(arrays: Array) -> Array:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var edges := {}
	for i in range(0,triangles.size(),3):
		var a := triangles[i]
		var b := triangles[i+1]
		var c := triangles[i+2]
		var p := _origin + (pos[a]+pos[b]+pos[c])/3.
		var section := chord(p.x)
		if -p.x > INBOARD and -p.x < OUTBOARD and p.z > section.x + FIRST*section.y and \
				p.z < section.x + LAST*section.y:
			removed += 1
			for j in 3:
				var left := triangles[i+j]
				var right := triangles[i+(j+1)%3]
				var pair := Vector2i(mini(left,right),maxi(left,right))
				if not edges.erase(pair):
					edges[pair] = true
		else:
			kept.append(a)
			kept.append(b)
			kept.append(c)
	arrays[Mesh.ARRAY_INDEX] = kept
	var top := {}
	var bottom := {}
	for edge in edges:
		var ring := bottom if uv[edge.x].y > .5 else top
		ring[edge.x] = true
		ring[edge.y] = true
	return [top.keys(),bottom.keys()]


func _angle(p: Vector3) -> float:
	var rel := Vector2(p.x,p.z) - _centre
	return fposmod(atan2(rel.y,rel.x),TAU)


# As nervuras da malha original distam até 42 cm. Subdividir só o bordo
# interno mantém os triângulos da emenda orientados mesmo quando o furo
# migra para uma das quatro extremidades admissíveis do vão.
func _refine(edge: PackedInt32Array, side: float) -> PackedInt32Array:
	var dense := PackedInt32Array()
	var start := PackedInt32Array()
	for k in edge:
		var q := _vertices[k] + _origin
		var p := Vector2(q.x,q.z).lerp(_centre,.036)
		start.append(_vertex(skin(p,side),_normal(p,side),0.))
	for i in edge.size():
		var j := (i+1)%edge.size()
		var a := _vertices[start[i]] + _origin
		var b := _vertices[start[j]] + _origin
		var count := ceili(a.distance_to(b)/.018)
		var t := start[i]
		dense.append(t)
		for k in range(1,count+1):
			var next := start[j]
			if k < count:
				var u := a.lerp(b,float(k)/count)
				var p := Vector2(u.x,u.z)
				next = _vertex(skin(p,side),_normal(p,side),0.)
				dense.append(next)
			if side > 0.:
				_triangle(edge[i],next,t)
			else:
				_triangle(edge[i],t,next)
			t = next
		if side > 0.:
			_triangle(edge[i],edge[j],t)
		else:
			_triangle(edge[i],t,edge[j])
	var ordered := Array(dense)
	ordered.sort_custom(func(a: int,b: int) -> bool:
		return _angle(_vertices[a]+_origin) < _angle(_vertices[b]+_origin))
	return PackedInt32Array(ordered)


# Liga contornos com contagens diferentes sem deixar arestas em T.
func _zip(outer: PackedInt32Array, ring: PackedInt32Array, side: float) -> void:
	var i := 0
	var j := 0
	var m := outer.size()
	var n := ring.size()
	while i < m or j < n:
		var a := outer[(i+m-1)%m]
		var b := ring[(j+n-1)%n]
		var angle := _angle(_vertices[outer[i]] + _origin) if i < m else INF
		if angle <= TAU * j / n or j >= n:
			if side > 0.:
				_triangle(a,outer[i],b)
			else:
				_triangle(a,b,outer[i])
			i += 1
		else:
			if side > 0.:
				_triangle(a,ring[j],b)
			else:
				_triangle(a,b,ring[j])
			j += 1

# Cada lado usa seu próprio bordo de chapa, nervuras e descontinuidades.
# A passagem permanece vazia. As línguas do intradorso abrem para baixo.
func _panel(arrays: Array, boundary: Array, side: float, rng: RandomNumberGenerator) -> void:
	var original: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tex: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	boundary.sort_custom(func(a: int,b: int) -> bool:
		return _angle(original[a]+_origin) < _angle(original[b]+_origin))
	var edge := PackedInt32Array()
	_sheet = 0.
	for k in boundary:
		var index := _vertex(original[k]+_origin,norms[k],0.)
		_vertices[index] = original[k]
		_uv[index] = tex[k]
		edge.append(index)
	edge = _refine(edge,side)
	_sheet = side
	var outer := PackedInt32Array()
	var roll := PackedInt32Array()
	var lip := PackedInt32Array()
	var lower := PackedInt32Array()
	var inner := PackedInt32Array()
	var shell := PackedInt32Array()
	var width := minf(.047,_radius*.36)
	var scale := minf(1.,_radius/.19)
	for i in STEPS:
		var angle := TAU * i / STEPS
		var d := Vector2.from_angle(angle)
		var dir := Vector3(d.x,0.,d.y)
		var normal := _normal(_centre + d*_radius,side)
		var wave := .45*sin(13.*angle + side) + .33*sin(7.*angle-.66) + .19*cos(23.*angle)
		var random := rng.randf_range(-1.,1.)
		var corrugation := .47*random + .53*wave
		var reach := _radius + width
		var q := _centre + d*reach
		outer.append(_vertex(skin(q,side),_normal(q,side),0.))
		q = _centre + d*(_radius + width*(.596 + .22*corrugation))
		var root := skin(q,side) + AXIS*(.007*scale*corrugation)
		roll.append(_vertex(root,normal-dir*side*.34*corrugation,.18))
		var gouge := minf(.047,.019+.093*corrugation+.043*wave)
		# A compensação de 2,65% vem da área da passagem comum às duas
		# chapas depois das dobras, medida por plane_perforation_view.gd.
		var tip := _radius * (1.0265 + gouge)
		q = _centre + d * tip
		var fold := (1.1 + .74*corrugation) * (.010 if side > 0. else .018) * scale
		var p := skin(q,side) - AXIS * fold
		var n := (normal - dir*side*(.63 + corrugation*.43)).normalized()
		lip.append(_vertex(p,n,.50))
		lower.append(_vertex(p - n*.0018,-dir,1.))
		inner.append(_vertex(root - normal*.003,-normal,2.))
		shell.append(_vertex(skin(_centre+d*reach,side) - normal*.003,-normal,2.))
	_zip(edge,outer,side)
	for k in STEPS:
		var i := k if side > 0. else (k+1)%STEPS
		var j := (k+1)%STEPS if side > 0. else k
		_quad(outer[i],outer[j],roll[j],roll[i])
		_quad(roll[i],roll[j],lip[j],lip[i])
		_quad(lip[i],lip[j],lower[j],lower[i])
		_quad(lower[i],lower[j],inner[j],inner[i])
		_quad(inner[i],inner[j],shell[j],shell[i])
	if side > 0.:
		rim_top = lip
	else:
		rim_bottom = lip
	# Tiras triangulares ou trapezoidais ainda presas ao bordo da chapa.
	for i in range(0,STEPS,3):
		if rng.randf() < (.44 if side > 0. else .26):
			continue
		var j := (i+rng.randi_range(1,3)) % STEPS
		var a := _vertices[lip[i]] + _origin
		var b := _vertices[lip[j]] + _origin
		var chord_dir := (b-a).normalized()
		var axis := Vector3(-chord_dir.z,0.,chord_dir.x).normalized()
		var drop := scale * rng.randf_range(.016,.059) * (1.1 if side > 0. else 1.82)
		var pinch := rng.randf_range(.19,.49)
		var drift := chord_dir * rng.randf_range(-.34,.34) * drop
		var pull := axis * rng.randf_range(-.29,.36)*drop + drift - AXIS*drop
		var tip_a := a.lerp(b,pinch) + pull
		var tip_b := b.lerp(a,pinch) + pull*rng.randf_range(.48,1.24)
		var bend_a := a.lerp(tip_a,.54) + axis*.013*scale
		var bend_b := b.lerp(tip_b,.47) + axis*.011*scale
		_plate(a,b,bend_b,bend_a,1.)
		_plate(bend_a,bend_b,tip_b,tip_a,1.12)

func _internal() -> void:
	# Duas almas fecham o vão entre as peles. As mesas e linhas de fixação
	# ficam atrás dos bordos, de modo que se vejam em ângulos rasantes.
	_sheet = 2.
	for t in [.25,.70]:
		var sign_z := 1. if t < .4 else -1.
		var depth := Vector3.BACK * sign_z
		for i in 16:
			var x := _centre.x + (i-8)*.082
			var next := x+.082
			var left := chord(x)
			var right := chord(next)
			var qa := Vector2(x,left.x + t*left.y)
			var qb := Vector2(next,right.x + t*right.y)
			var a := skin(qa,-1.) + AXIS*.013
			var b := skin(qb,-1.) + AXIS*.013
			var c := skin(qb,1.) - AXIS*.013
			var d := skin(qa,1.) - AXIS*.013
			_plate(a,b,c,d,3.)
			_plate(a,b,b+depth*.014,a+depth*.014,3.2)
			_plate(d,c,c+depth*.014,d+depth*.014,3.2)
			for h in [.15,.85]:
				var u := a.lerp(d,h)
				var v := b.lerp(c,h)
				var r := Vector3.RIGHT*.003 + AXIS*.003
				var p := u.lerp(v,.5) + depth*.002
				_plate(p-r,p+r-AXIS*.006,p+r,p-r+AXIS*.006,1.)
	# Nervuras laterais e extremidades cortadas de reforços longitudinais.
	for sign_x in [-1.,1.]:
		_sheet = 3.
		var x: float = _centre.x + sign_x*(_radius+.088)
		var s := chord(x)
		for i in 8:
			var a := Vector2(x,s.x + s.y*(.25+.45*i/8.))
			var b := a + Vector2(0.,s.y*.45/8.)
			_plate(skin(a,-.78),skin(b,-.78),skin(b,.78),skin(a,.78),3.3)
		_sheet = 4.
		for y: float in [-1.,1.]:
			var near := _centre + Vector2(sign_x*(_radius-.015),y*_radius*.3)
			var end := skin(near,y) - AXIS*y*.016
			var start := skin(Vector2(x,near.y),y) - AXIS*y*.016
			var up := AXIS * (-.016*y)
			_plate(start,end,end+up+Vector3.BACK*.006,start+up,3.2)
			_plate(start,end,end+Vector3.BACK*.009,start+Vector3.BACK*.009,3.4)


func build(source: Mesh, origin: Vector3, material: ShaderMaterial) -> ArrayMesh:
	_origin = origin
	_centre = Vector2(TEMPLATE.x,TEMPLATE.z)
	_radius = TEMPLATE.w
	var result := ArrayMesh.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 741701
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var original := source.surface_get_material(i)
		if original.resource_name == "Airfoil":
			var rings := _cut(arrays)
			_panel(arrays,rings[0],1.,rng)
			_panel(arrays,rings[1],-1.,rng)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(i,original)
	_internal()
	var patch := []
	patch.resize(Mesh.ARRAY_MAX)
	patch[Mesh.ARRAY_VERTEX] = _vertices
	patch[Mesh.ARRAY_NORMAL] = _normals
	patch[Mesh.ARRAY_TEX_UV] = _uv
	patch[Mesh.ARRAY_TEX_UV2] = _tag
	patch[Mesh.ARRAY_INDEX] = _indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,patch)
	result.surface_set_material(result.get_surface_count()-1,material)
	return result
