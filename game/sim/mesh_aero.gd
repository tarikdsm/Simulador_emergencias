# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Balança de pressão sobre uma malha triangular estática. Não usa a árvore
## de cenas ou a GPU. Os triângulos e todos os resultados estão em eixos
## locais, em m, N e N m. O vento aponta para onde o ar se move.
const Surface := preload("res://sim/lab_model_surface.gd")
const GRID := 48
const CELLS := GRID * GRID
const REGIONS := 4
const PATCHES := REGIONS * REGIONS
const MAX_FACES := 350000
const MAX_PANELS := 5200
## Referência de placa normal ao vento. Hipóteses e limites em modelos-tunel.md.
const PRESSURE := 1.28
const SHEAR := 0.008
const CANOPY_CD := 1.10

var force := Vector3.ZERO
var moment := Vector3.ZERO
var points: Array[Dictionary] = []
var bounds := AABB()
## Caixa opcional para manter os raios de projeção no mesmo lugar ao
## articular uma peça. Os contatos e as sondas usam a caixa da pose real.
var projection_bounds := AABB()
var area := 0.0
var projected_area: float:
	get:
		if _speed == 0.: return 0.
		if _projection_pending: _project()
		return _projected_m2
var panel_count := 0
var face_count := 0
## Identifica a malha original, inclusive detalhes removidos no agrupamento.
var geometry_id := 0
var error := ""
var surface: Surface

var _triangles := PackedVector3Array()
var _normals := PackedVector3Array()
var _unit_force := Vector3.ZERO
var _unit_moment := Vector3.ZERO
var _projected_m2 := 0.
var _projection_pending := false
var _patches: Array[Dictionary] = []
var _direction := Vector3.ZERO
var _speed := 0.0
var _u := Vector3.ZERO
var _v := Vector3.ZERO
var _raster := Transform3D.IDENTITY
var _front := PackedFloat32Array()
var _owner := PackedInt32Array()
var _bend := PackedVector3Array()
var _centroid := Vector3.ZERO
var _radius := 0.0
var _skirt_y := INF
var _mouth_radius := 0.0
var _layered := false
var _subcell := false
var _sparse := false
var _visibility: Surface
var _row_bound := PackedVector4Array()


func _reject(message: String) -> bool:
	error = message
	return false


## A área opcional é fixa para a série. A saia finita ativa o modelo de
## pressão da canópia somente na parte de tecido acima desse plano local.
func configure(faces: PackedVector3Array, reference_m2 := 0.0, skirt_y := INF) -> bool:
	error = ""
	if faces.is_empty() or faces.size() % 3 != 0 or faces.size() > MAX_FACES * 3:
		return _reject("A malha precisa de 1 a %d triângulos." % MAX_FACES)
	if not is_finite(reference_m2) or reference_m2 < 0.0 or is_nan(skirt_y):
		return _reject("Parâmetros aerodinâmicos inválidos.")
	var box := AABB(faces[0],Vector3.ZERO)
	for p in faces:
		if not p.is_finite(): return _reject("A malha contém coordenadas inválidas.")
		box = box.expand(p)
	var size := box.size
	var largest := size[size.max_axis_index()]
	if largest < 0.009999 or largest > 1000.0:
		return _reject("A maior dimensão deve ficar entre 1 cm e 1 km. Exporte em metros.")
	var panels := faces
	if faces.size() > MAX_PANELS*3:
		var n := int(clampf(40.0 * pow(5000.0 / (faces.size()/3.0), 0.25), 12., 32.))
		# Um modelo com muitos objetos internos pode continuar denso mesmo
		# depois da primeira redução. Reagrupar o resultado já menor.
		for attempt in 4:
			panels = _cluster(panels,box,n)
			if panels.size() <= MAX_PANELS*3: break
			n = maxi(4,floori(n*0.68))
		# Uma barra pode ter os dois lados na mesma célula. Se todas
		# as faces colapsarem, repetir com resolução maior na fonte.
		while panels.is_empty() and n<512:
			n = mini(512,n*2)
			panels = _cluster(faces,box,n)
		if panels.size() > MAX_PANELS*3:
			return _reject("Geometria muito densa. Simplifique a malha antes de importar.")
	var normals := PackedVector3Array()
	var valid := PackedVector3Array()
	var panel_area := 0.0
	for i in range(0,panels.size(),3):
		var n := (panels[i+1]-panels[i]).cross(panels[i+2]-panels[i])
		if n.length_squared() < 1.e-24: continue
		panel_area += 0.5*n.length()
		normals.append(n.normalized())
		valid.append(panels[i])
		valid.append(panels[i+1])
		valid.append(panels[i+2])
	if valid.is_empty(): return _reject("A malha não contém painéis com área.")
	var guide := Surface.new()
	if not guide.configure(faces,box): return _reject("Não foi possível preparar a superfície do modelo.")
	surface = guide
	_triangles = valid
	_normals = normals
	bounds = box
	projection_bounds = AABB()
	face_count = faces.size()/3
	geometry_id = hash(faces)
	panel_count = normals.size()
	var largest_face := maxf(size.x * size.y, maxf(size.x * size.z, size.y * size.z))
	area = reference_m2 if reference_m2 > 0.0 else largest_face
	# A área de uma caixa fechada nunca ultrapassa seis vezes sua maior
	# face. Acima disso pode haver muitas camadas na mesma projeção.
	_layered = panel_area > 6.0 * largest_face
	_sparse = panel_area<.35*largest_face
	_visibility = surface if face_count==panel_count else null
	_skirt_y = skirt_y
	_mouth_radius = sqrt(area/PI) if is_finite(skirt_y) else 0.
	_prepare()
	return true


func _prepare() -> void:
	_row_bound.resize(GRID)
	_front.resize(CELLS)
	_owner.resize(CELLS)
	_bend.resize(CELLS)
	_direction = Vector3.ZERO
	_projection_pending = false
	_projected_m2 = 0.
	_patches.clear()
	evaluate(Vector3.ZERO,0.0)


## Agrupamento espacial na preparação. Mantém os
## extremos da caixa e não altera os vértices usados pela apresentação.
static func _cluster(faces: PackedVector3Array, box: AABB, n: int) -> PackedVector3Array:
	var scale := Vector3.ONE * n / box.size.max(Vector3.ONE*0.0001)
	var index := {}
	var sums := PackedVector3Array()
	var counts := PackedInt32Array()
	var source := PackedInt32Array()
	source.resize(faces.size())
	for i in faces.size():
		var key := Vector3i(((faces[i]-box.position)*scale).round())
		var j: int = index.get(key,-1)
		if j < 0:
			j = sums.size()
			index[key] = j
			sums.append(faces[i])
			counts.append(1)
		else:
			sums[j] += faces[i]
			counts[j] += 1
		source[i] = j
	for key: Vector3i in index:
		var id: int = index[key]
		var mean := sums[id]/counts[id]
		for k in 3:
			if key[k] == 0: mean[k] = box.position[k]
			if key[k] == n: mean[k] = box.end[k]
		sums[id] = mean
	var result := PackedVector3Array()
	var seen := {}
	for i in range(0,source.size(),3):
		var a := source[i]
		var b := source[i+1]
		var c := source[i+2]
		if a == b or b == c or c == a: continue
		var low := mini(a,mini(b,c))
		var high := maxi(a,maxi(b,c))
		var key := Vector3i(low,a+b+c-low-high,high)
		if seen.has(key): continue
		seen[key] = true
		result.append(sums[a])
		result.append(sums[b])
		result.append(sums[c])
	return result


## Com linha sustentadora a malha só informa a área projetada e o desvio
## do vento. Testamos a tolerância angular em cada passo e calculamos
## a grade na primeira leitura após uma mudança de direção.
func evaluate(wind: Vector3, rho: float, flow_only := false) -> void:
	force = Vector3.ZERO
	moment = Vector3.ZERO
	_speed = 0.0
	if panel_count == 0 or not wind.is_finite() or not is_finite(rho) or rho <= 0.0 or wind.length_squared() < 1.e-12:
		points = []
		return
	_speed = wind.length()
	var dir := wind / _speed
	if dir.distance_squared_to(_direction) > 1.e-12:
		_direction = dir
		_projection_pending = true
	if flow_only:
		if not points.is_empty(): points = []
		return
	if _projection_pending: _project()
	var q := 0.5 * rho * _speed * _speed
	force = _unit_force * q
	moment = _unit_moment * q
	if points.size() != _patches.size(): points = _patches.duplicate(true)
	for i in _patches.size():
		var patch: Dictionary = _patches[i]
		points[i].force = patch.force * q
		points[i].moment = patch.moment * q
		points[i].couple = patch.couple * q


func _project() -> void:
	_projection_pending = false
	_projected_m2 = 0.
	_owner.fill(-1)
	_front.fill(INF)
	_bend.fill(Vector3.ZERO)
	_subcell = false
	_unit_force = Vector3.ZERO
	_unit_moment = Vector3.ZERO
	_patches.clear()
	points = []
	var axis := Vector3.UP if absf(_direction.y) < 0.98 else Vector3.FORWARD
	_u = axis.cross(_direction).normalized()
	_v = _direction.cross(_u)
	var projection := bounds if projection_bounds.size==Vector3.ZERO else projection_bounds
	var half := projection.size * 0.5
	var du := 2.0 * half.dot(_u.abs()) / GRID
	var dv := 2.0 * half.dot(_v.abs()) / GRID
	if minf(du,dv) < 1.e-8: return
	# Profundidade local preservada em metros. Amostrar no centro de cada célula.
	var basis := Basis(_u/du,_v/dv,_direction).transposed()
	var offset := Vector3(0.5*(GRID-1),0.5*(GRID-1),0.0) - basis * projection.get_center()
	_raster = Transform3D(basis,offset)
	var projected: PackedVector3Array = _raster * _triangles
	var order := PackedVector2Array()
	if _layered:
		_row_bound.fill(Vector4(GRID,-1.,0.,0.))
		for i in _normals.size():
			order.append(Vector2(projected[3*i].z+projected[3*i+1].z+projected[3*i+2].z,i))
		order.sort()
	_rasterize(projected,order)
	_reduce(du,dv)
	var occupied := CELLS-_owner.count(-1)
	# A projeção é pouco resolvida em corpos de área pequena, em
	# malhas simples esparsas ou quando faltam amostras na grade.
	if not is_finite(_skirt_y) and (_sparse or occupied<3 or (panel_count<=512 and occupied<CELLS*.45)):
		if _narrow_panels(): _subcell = occupied<CELLS*.12
	for patch in _patches: _projected_m2 += patch.area


## Uma chamada por projeção evita despachar milhares de funções por modelo.
## O menor z é a primeira face encontrada pelo ar. O teste considera os
## dois lados de uma superfície aberta e ignora a orientação dos índices.
func _rasterize(projected: PackedVector3Array, order: PackedVector2Array) -> void:
	for j in _normals.size():
		var id := int(order[j].y) if _layered else j
		var a := projected[3*id]
		var b := projected[3*id+1]
		var c := projected[3*id+2]
		var lo := a.min(b).min(c).ceil()
		var hi := a.max(b).max(c).floor()
		if lo.x > hi.x or lo.y > hi.y: continue
		var x0 := maxi(0,int(lo.x))
		var x1 := mini(GRID-1,int(hi.x))
		var y0 := maxi(0,int(lo.y))
		var y1 := mini(GRID-1,int(hi.y))
		if x0 > x1 or y0 > y1: continue
		var ab := b-a
		var ac := c-a
		var det := ab.x*ac.y-ab.y*ac.x
		if absf(det)<1.e-8: continue
		var dx := ac.y / det
		var dy := -ac.x / det
		var ex := -ab.y / det
		var ey := ab.x / det
		if x1-x0<8 or (not _layered and (y1-y0<4 or absf(det)>=.2*(x1-x0)*(y1-y0))):
			for y in range(y0,y1+1):
				var w := dx*(x0-a.x) + dy*(y-a.y)
				var v := ex*(x0-a.x) + ey*(y-a.y)
				for x in range(x0,x1+1):
					if w >= -1.e-6 and v >= -1.e-6 and w+v <= 1.000001:
						var z := a.z + w*ab.z + v*ac.z
						var slot := y * GRID + x
						if z < _front[slot]:
							_owner[slot] = id
							_front[slot] = z
					w += dx
					v += ex
			continue
		# Barras e linhas de suspensão diagonais cabem numa faixa paralela
		# à aresta mais alta. A outra extremidade desloca a faixa em
		# det / altura. Confirmar cada ponto com as mesmas coordenadas.
		if not _layered:
			var use_b := absf(ab.y)>=absf(ac.y)
			var slope := ab.x / ab.y if use_b else ac.x / ac.y
			var shift := -det / ab.y if use_b else det / ac.y
			# A folga cobre duas vezes a tolerância de 1e-6 na largura da grade.
			var lower := minf(0.,shift)-.0001
			var upper := maxf(0.,shift)+.0001
			for y in range(y0,y1+1):
				var at := a.x+(y-a.y)*slope
				var first := maxi(x0,ceili(at+lower))
				var last := mini(x1,floori(at+upper))
				if first>last: continue
				var w := dx*(x0-a.x) + dy*(y-a.y)
				var v := ex*(x0-a.x) + ey*(y-a.y)
				# Manter os incrementos a partir de x0 evita arredondar de outra
				# forma a profundidade e trocar a face visível em uma aresta.
				for i in first-x0:
					w += dx
					v += ex
				for x in range(first,last+1):
					if w >= -1.e-6 and v >= -1.e-6 and w+v <= 1.000001:
						var z := a.z + w*ab.z + v*ac.z
						var slot := y * GRID + x
						if z < _front[slot]:
							_owner[slot] = id
							_front[slot] = z
					w += dx
					v += ex
			continue
		# Para painéis extensos em camadas, resolver w>=0, v>=0 e w+v<=1
		# por linha. A profundidade na linha é uma função afim de x.
		var step := dx*ab.z + ex*ac.z
		var mix := dx+ex
		for y in range(y0,y1+1):
			var w := -dx*a.x + dy*(y-a.y)
			var v := -ex*a.x + ey*(y-a.y)
			var first := x0
			var last := x1
			if dx>1.e-14: first = maxi(first,ceili((-1.e-6-w)/dx))
			elif dx< -1.e-14: last = mini(last,floori((-1.e-6-w)/dx))
			elif w < -1.e-6: continue
			if ex>1.e-14: first = maxi(first,ceili((-1.e-6-v)/ex))
			elif ex< -1.e-14: last = mini(last,floori((-1.e-6-v)/ex))
			elif v < -1.e-6: continue
			if mix>1.e-14: last = mini(last,floori((1.000001-w-v)/mix))
			elif mix< -1.e-14: first = maxi(first,ceili((1.000001-w-v)/mix))
			elif w+v > 1.000001: continue
			if first>last: continue
			# Em [row.x,row.y] cada célula já tem z <= row.z + x*row.w.
			# Só descartar se ambos os extremos estiverem atrás desse limite.
			var z := a.z + w*ab.z + v*ac.z
			var row := _row_bound[y]
			if first>=row.x and last<=row.y:
				var margin := 1.e-6 * (1.+absf(row.z)+GRID*absf(row.w))
				if z>row.z+maxf((row.w-step)*first,(row.w-step)*last)+margin: continue
			elif first<=row.y+1. and last>=row.x-1.:
				row.x = minf(row.x,first)
				row.y = maxf(row.y,last)
				row.z = maxf(row.z,z+maxf((step-row.w)*first,(step-row.w)*last))
				_row_bound[y] = row
			elif last-first>row.y-row.x:
				_row_bound[y] = Vector4(first,last,z,step)
			var slot := y*GRID
			z += first*step
			for x in range(first,last+1):
				if z<_front[slot+x]:
					_owner[slot+x] = id
					_front[slot+x] = z
				z += step


func _reduce(du: float, dv: float) -> void:
	var inv := _raster.affine_inverse()
	var centers := PackedVector3Array()
	var forces := PackedVector3Array()
	var moments := PackedVector3Array()
	var counts := PackedInt32Array()
	centers.resize(PATCHES)
	forces.resize(PATCHES)
	moments.resize(PATCHES)
	counts.resize(PATCHES)
	_centroid = Vector3.ZERO
	var total := 0
	var pixel := du * dv
	for i in CELLS:
		var owner := _owner[i]
		if owner < 0: continue
		var col := i % GRID
		var row := i / GRID
		var p := inv * Vector3(col,row,_front[i])
		var n := _normals[owner]
		var dot := n.dot(_direction)
		if dot < 0.:
			n = -n
			dot = -dot
		var tangent := _direction - n * dot
		var pressure := PRESSURE * dot
		if p.y >= _skirt_y and _direction.y > 0.0:
			# Na face côncava, a pressão interna da calota aberta é
			# aproximadamente uniforme sobre a área da boca projetada.
			var inside := CANOPY_CD / maxf(0.20,dot)
			pressure = lerpf(pressure,inside,_direction.y*_direction.y)
		var load := pixel * (n*pressure + tangent*SHEAR)
		var k := (row*REGIONS/GRID)*REGIONS + col*REGIONS/GRID
		centers[k] += p
		forces[k] += load
		moments[k] += p.cross(load)
		counts[k] += 1
		# A segunda passagem substitui a posição pelo desvio depois de obter o centro.
		_bend[i] = p
		_centroid += p
		total += 1
	if total <= 0: return
	_radius = sqrt(total * pixel / PI)
	_centroid /= total
	for k in PATCHES:
		if not counts[k]: continue
		var arm := centers[k] / counts[k]
		_patch(k,arm,forces[k],moments[k],counts[k]*pixel)
	for i in CELLS:
		if _owner[i] < 0: continue
		var p := _bend[i]
		var radial := (p - _centroid).slide(_direction)
		_bend[i] = radial / maxf(_radius * 0.3,radial.length())


func _patch(k: int, arm: Vector3, load: Vector3, torque: Vector3, size: float) -> void:
	# O binário preserva o momento que se perderia ao reunir forças
	# não paralelas no centro da região desenhada.
	_patches.append({"id":&"panel","arm":arm,"force":load,"moment":torque,
		"couple":torque-arm.cross(load),"area":size,"label":"Setor %02d" % (k+1)})
	_unit_force += load
	_unit_moment += torque


## Barras e estruturas vazadas podem passar entre todos os centros da
## grade. Usar a área projetada exata dos triângulos e testar a oclusão
## no centro de cada elemento, sem alterar o campo de profundidade.
func _narrow_panels() -> bool:
	if not _visibility:
		var reduced := Surface.new()
		if not reduced.configure(_triangles,bounds): return false
		_visibility = reduced
	var ray := _direction*bounds.size.length()
	var centers := PackedVector3Array()
	var forces := PackedVector3Array()
	var moments := PackedVector3Array()
	var areas := PackedFloat64Array()
	centers.resize(PATCHES)
	forces.resize(PATCHES)
	moments.resize(PATCHES)
	areas.resize(PATCHES)
	var total := 0.
	for i in panel_count:
		var n := _normals[i]
		var dot := n.dot(_direction)
		if absf(dot)<1.e-7: continue
		if dot<0.:
			n = -n
			dot = -dot
		var a := _triangles[3*i]
		var b := _triangles[3*i+1]
		var c := _triangles[3*i+2]
		var p := (a+b+c)/3.
		var hit := _visibility.first_hit(p-ray,p+ray)
		if not hit.is_empty() and hit.face_index!=i: continue
		var size := .5*dot*(b-a).cross(c-a).length()
		var load := size*(n*PRESSURE*dot+(_direction-n*dot)*SHEAR)
		var coord := _raster*p
		var col := clampi(roundi(coord.x),0,GRID-1)
		var row := clampi(roundi(coord.y),0,GRID-1)
		var k := (row*REGIONS/GRID)*REGIONS+col*REGIONS/GRID
		areas[k] += size
		centers[k] += p*size
		forces[k] += load
		moments[k] += p.cross(load)
		total += size
	if total<=0.: return false
	_patches.clear()
	_unit_force = Vector3.ZERO
	_unit_moment = Vector3.ZERO
	_radius = sqrt(total/PI)
	for k in PATCHES:
		if areas[k]>0.: _patch(k,centers[k]/areas[k],forces[k],moments[k],areas[k])
	return true


## Balança independente para uma série de medidas. Começa em repouso
## com a geometria já reduzida, sem refazer o agrupamento dos painéis.
func probe_copy() -> RefCounted:
	var probe = get_script().new()
	if surface: probe.surface = surface.snapshot()
	probe._triangles = _triangles.duplicate()
	probe._normals = _normals.duplicate()
	probe._layered = _layered
	probe._sparse = _sparse
	if _visibility: probe._visibility = _visibility.snapshot()
	probe._skirt_y = _skirt_y
	probe._mouth_radius = _mouth_radius
	probe.face_count = face_count
	probe.panel_count = panel_count
	probe.bounds = bounds
	probe.projection_bounds = projection_bounds
	probe.area = area
	probe._prepare()
	return probe


## A árvore, os triângulos e as normais são imutáveis após a montagem.
## Cada tarefa recebe cópias dos vetores que mudam ao girar o vento.
func flow_copy() -> RefCounted:
	if _projection_pending: _project()
	var snapshot = get_script().new()
	if surface: snapshot.surface = surface.snapshot()
	snapshot._normals = _normals
	snapshot._triangles = _triangles
	snapshot._subcell = _subcell
	snapshot.bounds = bounds
	snapshot.projection_bounds = projection_bounds
	snapshot._u = _u
	snapshot._v = _v
	snapshot._projected_m2 = _projected_m2
	snapshot._raster = _raster
	snapshot._front = _front.duplicate()
	snapshot._owner = _owner.duplicate()
	snapshot._bend = _bend.duplicate()
	snapshot._speed = _speed
	snapshot._radius = _radius
	snapshot._skirt_y = _skirt_y
	snapshot._mouth_radius = _mouth_radius
	snapshot._direction = _direction
	return snapshot


## Incremento na velocidade das linhas de corrente. É uma visualização do
## bloqueio da primeira face e da esteira. Nunca alimenta as forças medidas.
func flow_offset(point: Vector3) -> Vector3:
	if _projection_pending: _project()
	if _projected_m2 == 0. or _speed == 0.: return Vector3.ZERO
	# A grade pode não ter amostrado sequer um centro sobre uma barra
	# estreita. Usar a superfície completa perto desses corpos.
	if _subcell:
		var span := 4.*sqrt(_projected_m2/PI)/GRID
		return surface.tangent_correction(point,_direction*_speed,span)
	var mouth := Vector3.ZERO
	var weight := 0.
	if _mouth_radius>0. and _direction.y>.02:
		# O ar que vem de baixo começa a escoar em volta da saia antes
		# de tocar o tecido. Usar a interseção do raio com a boca evita
		# descontinuidades entre gomos e mantém a esteira da carga.
		var along := (point.y-_skirt_y)/_direction.y
		var d := along/_mouth_radius
		var rim := point-_direction*along
		rim.y = 0.
		weight = smoothstep(.02,.8,_direction.y)*smoothstep(-1.25,-.55,d)
		weight *= 1.-smoothstep(1.03,1.21,rim.length()/_mouth_radius)
		if weight>0.:
			rim = rim.slide(_direction)
			rim /= maxf(_mouth_radius*.3,rim.length())
			mouth = _wake(rim,d+.1,.90)
	# A face côncava da calota pode ficar oculta pela carga ou pela saia.
	# Consultar a superfície local apenas na faixa do tecido e das cordas.
	var reach := 4.*_radius/GRID
	var cloth := point.y>=_skirt_y-reach
	var offset := mouth*weight
	if weight<1.:
		var local := _raster * point
		var col := roundi(local.x)
		var row := roundi(local.y)
		if col>=0 and row>=0 and col<GRID and row<GRID:
			var i := row*GRID + col
			var face := _owner[i]
			if face>=0:
				var z := (local.z-_front[i])/_radius
				var n := _normals[face]
				# Com vento rasante, só a componente normal é bloqueada.
				var cosine := _direction.dot(n)
				offset = _wake(_bend[i],z,.78)*absf(cosine)
				if weight>0.: offset = offset.lerp(mouth,weight)
				# Usar o plano local apenas perto da face exposta. Limitar
				# também a distância axial para não prolongá-lo além do bordo.
				const BAND := 5.0/GRID
				if not cloth and absf(z)<4.*BAND:
					var gap := absf((point-_triangles[3*face]).dot(n))/_radius
					var blend := 1.-smoothstep(0.,BAND,maxf(gap,.25*absf(z)))
					offset -= n*((offset.dot(n)+_speed*cosine)*blend)
	if cloth: offset += surface.tangent_correction(point,offset+_direction*_speed,reach)
	return offset


func _wake(radial: Vector3, d: float, spread: float) -> Vector3:
	if d < 0.0:
		return _speed/(1.+d*d*2.4) * (radial*spread - _direction*.90)
	return _speed/(1.+d*.95) * (radial*(spread-smoothstep(0.,1.4,d)) - _direction*.90)
