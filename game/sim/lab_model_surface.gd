# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Geometria para o traçado visual. As árvores de triângulos são
## construídas uma vez e consultadas sem tocar na cena ou na balança.


class Part:
	var mesh: TriangleMesh
	var bounds: AABB
	var pose: Transform3D
	var inverse: Transform3D
	var normal: Basis


var _mesh: TriangleMesh
var _bounds := AABB()
var _parts: Array[Part] = []
var _ray_scale := 1.


## A caixa opcional evita recalcular limites já validados pelo adaptador.
func configure(faces: PackedVector3Array, box := AABB()) -> bool:
	if faces.is_empty() or faces.size()%3: return false
	var magnification := 1.
	if box.size==Vector3.ZERO:
		box = AABB(faces[0],Vector3.ZERO)
		for p in faces:
			if not p.is_finite(): return false
			box = box.expand(p)
	else:
		# Miniaturas importadas podem ficar abaixo da tolerância absoluta
		# da interseção raio × triângulo. Ampliar só o espaço da consulta
		# por uma potência de dois, sem quantizar as medidas em metros.
		var extent := box.size[box.size.max_axis_index()]
		while extent*magnification<2. and magnification<256.: magnification *= 2.
	var mesh := TriangleMesh.new()
	if magnification!=1.:
		faces = Transform3D.IDENTITY.scaled(Vector3.ONE*magnification)*faces
	if not mesh.create_from_faces(faces): return false
	_ray_scale = magnification
	_mesh = mesh
	_bounds = box
	_parts.clear()
	return true


## Uma montagem por tarefa. Cada peça já preparada só precisa de uma pose.
func snapshot() -> RefCounted:
	var copy = get_script().new()
	copy._mesh = _mesh
	copy._bounds = _bounds
	copy._ray_scale = _ray_scale
	copy._parts = _parts.duplicate()
	return copy


func attach(part: RefCounted, pose: Transform3D) -> bool:
	if not part or not part._mesh or not part._parts.is_empty() or not pose.is_finite(): return false
	if absf(pose.basis.determinant())<1.e-12: return false
	var item := Part.new()
	item.mesh = part._mesh
	item.pose = pose
	if part._ray_scale!=1.: item.pose.basis = pose.basis.scaled(Vector3.ONE/float(part._ray_scale))
	var box: AABB = pose * part._bounds
	# Uma folga de 0,2 mm mantém chapas planas e arestas dentro do filtro.
	# A caixa que define a distância dos raios continua com a medida original.
	item.bounds = box.grow(.0002)
	item.inverse = item.pose.affine_inverse()
	item.normal = item.inverse.basis.transposed()
	_bounds = _bounds.merge(box) if _mesh or not _parts.is_empty() else box
	_parts.append(item)
	return true


## A geometria fixa de um corpo importado conserva o índice de cada face
## original, mesmo quando a balança precisa agrupar os painéis.
func first_hit(p: Vector3, q: Vector3) -> Dictionary:
	if not _mesh: return {}
	if _ray_scale==1.: return _mesh.intersect_segment(p,q)
	var hit := _mesh.intersect_segment(p*_ray_scale,q*_ray_scale)
	if not hit.is_empty(): hit.position = Vector3(hit.position)/_ray_scale
	return hit


## A normal da primeira face vista pelo vento pode pertencer à carga ou
## à saia, longe do tecido junto à sonda. Conferir a vizinhança local nas
## duas direções e retirar a componente normal perto da parede rígida.
func tangent_correction(point: Vector3, velocity: Vector3, span: float) -> Vector3:
	if span<=0. or not _bounds.grow(span).has_point(point) or velocity.is_zero_approx():
		return Vector3.ZERO
	var delta := velocity.normalized()*span
	var hit := first_hit(point-delta,point+delta)
	if hit.is_empty(): return Vector3.ZERO
	var n: Vector3 = hit.normal
	var blend := 1.-smoothstep(0.,span,point.distance_to(hit.position))
	return -n*(velocity.dot(n)*blend)


## Um recorte em XZ pode atravessar as duas chapas da asa fixa. Continuar
## o segmento depois de cada chapa para testar também a borda de saída.
func _fixed(p: Vector3, q: Vector3, hole: Vector4) -> Dictionary:
	var hit := _mesh.intersect_segment(p,q) if _ray_scale==1. else first_hit(p,q)
	if hole.w<=0. or hit.is_empty(): return hit
	var step := p.direction_to(q)*.0001
	for i in 6:
		var r: Vector3 = hit.position
		if absf(r.y-hole.y)>.24 or Vector2(r.x-hole.x,r.z-hole.z).length_squared()>=hole.w*hole.w: break
		if r.distance_squared_to(q)<=1.e-8: return {}
		hit = first_hit(r+step,q)
		if hit.is_empty(): return {}
	return hit


func _first(p: Vector3, q: Vector3, hole: Vector4) -> Dictionary:
	var hit := _fixed(p,q,hole) if _mesh else {}
	for part in _parts:
		# O raio da sonda atravessa a seção inteira. Consultar só as
		# peças móveis cuja caixa intercepta esse segmento.
		if part.bounds.intersects_segment(p,q) == null: continue
		var local := part.mesh.intersect_segment(part.inverse*p,part.inverse*q)
		if local.is_empty(): continue
		var contact: Vector3 = part.pose*local.position
		if hit.is_empty() or p.distance_squared_to(contact)<p.distance_squared_to(hit.position):
			hit = {"position":contact,"normal":(part.normal*Vector3(local.normal)).normalized()}
	return hit


## Só abrir um intervalo entre duas superfícies quando houver um
## caminho livre para fora da malha. Uma parede de cada lado do
## sensor não basta para fechar o vão de um biplano ou de uma canópia.
func _open_side(mid: Vector3, axis: Vector3, hole: Vector4) -> bool:
	var length := _bounds.size.length()+.001
	var across := Vector3.RIGHT if axis.x==0. else Vector3.UP
	var other := axis.cross(across)
	for side: Vector3 in [across,-across,other,-other]:
		if _first(mid,mid+side*length,hole).is_empty(): return true
	return false


## Uma amostra na própria fronteira fica fora do intervalo aberto.
## Em malhas externas o erro da interseção pode alternar o lado de uma
## face plana entre colunas. Limitar a folga pela resolução da leitura,
## pelo tamanho da malha e pela espessura de cada sólido, em metros.
func occlusion(center: Vector3, axis: Vector3, hole: Vector4, pitch := 0.) -> PackedVector2Array:
	if not _parts.is_empty(): pitch = 0.
	var spans := _intervals(center,axis,hole,pitch)
	if pitch<=0. or spans.is_empty(): return spans
	var tolerance := minf(.0025*pitch,.000025*_bounds.size.length())
	for i in spans.size():
		var interval := spans[i]
		var margin := minf(.01*(interval.y-interval.x),tolerance)
		spans[i] = Vector2(interval.x+margin,interval.y-margin)
	return spans


func _intervals(center: Vector3, axis: Vector3, hole: Vector4, pitch: float) -> PackedVector2Array:
	var spans := PackedVector2Array()
	var far := (_bounds.get_center()-center).length()+_bounds.size.length()+.001
	var a := center-axis*far
	var b := center+axis*far
	var low := _first(a,b,hole)
	if low.is_empty(): return spans
	var high := _first(b,a,hole)
	if high.is_empty(): return spans
	var start := (Vector3(low.position)-center).dot(axis)
	var end := (Vector3(high.position)-center).dot(axis)
	var eps := maxf(1.e-6,_bounds.size.length()*2.e-7)
	if pitch>0. and low.face_index==high.face_index:
		# O raio pode passar exatamente pela emenda de duas faces e só
		# encontrar a pele oposta. Confirmar um único interior dos dois
		# lados da emenda. Chapas isoladas e vãos devem continuar abertos.
		if absf(_bounds.size.dot(axis))<=eps: return spans
		var shift := axis.cross(Vector3.ONE).normalized()*minf(.001*pitch,4.*eps)
		var left := _intervals(center-shift,axis,hole,0.)
		if left.size()!=1: return spans
		var right := _intervals(center+shift,axis,hole,0.)
		if right.size()!=1: return spans
		var first := maxf(left[0].x,right[0].x)
		var last := minf(left[0].y,right[0].y)
		if last-first>eps: spans.append(Vector2(first,last))
		return spans
	var cursor := start
	for i in 64:
		if cursor>=end-eps: return spans
		var next := _first(center+axis*(cursor+eps),b,hole)
		var edge := end if next.is_empty() else minf(end,(Vector3(next.position)-center).dot(axis))
		if edge<=cursor: break
		if not _open_side(center+axis*((cursor+edge)*.5),axis,hole):
			if not spans.is_empty() and spans[-1].y>=cursor-eps:
				spans[-1] = Vector2(spans[-1].x,edge)
			else:
				spans.append(Vector2(cursor,edge))
		cursor = edge
	# Malha complexa ou sem avanço numérico. Manter oculto o restante.
	if cursor<end: spans.append(Vector2(cursor,end))
	return spans


static func masked(spans: PackedVector2Array, at: float) -> bool:
	for interval in spans:
		if at<=interval.x: return false
		if at<interval.y: return true
	return false


## Avança o traço até o destino ou desvia o último segmento junto à
## parede. Em uma quina sem saída, retorna o início para encerrar a linha.
func advance(p: Vector3, target: Vector3, axis: Vector3, hole := Vector4.ZERO) -> Vector3:
	var span := p.distance_to(target)
	if span<1.e-9 or not _bounds.grow(span).has_point(p): return target
	var q := target
	for attempt in 4:
		var hit := _first(p,q,hole)
		if hit.is_empty(): return q
		var n: Vector3 = hit.normal
		var delta := q-p
		if n.dot(delta)>0.: n = -n
		var radial := (p-_bounds.get_center()).slide(axis).normalized()
		var tangent := (delta/span+radial*.46).slide(n).normalized()
		if tangent.is_zero_approx():
			tangent = n.cross(Vector3.UP if absf(n.y)<.9 else Vector3.BACK).normalized()
		var toward := clampf((p-Vector3(hit.position)).dot(n)/span-.1-.19*attempt,-.8,.93)
		q = p+span*(tangent*sqrt(1.-toward*toward)-n*toward)
	return p
