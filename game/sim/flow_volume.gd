# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Volume local de ar em torno de uma sonda congelada. Não há acesso
## a nós, dispositivos, animações, relógio ou estado vivo da balança.
const Slice := preload("res://sim/flow_slice.gd")
const Projector := preload("res://sim/flux_projection.gd")
const Lines := preload("res://sim/volume_lines.gd")
const Port := preload("res://sim/jet_port.gd")
const Surface := preload("res://sim/lab_model_surface.gd")
const DEPTH := 25
const MIDDLE := DEPTH >> 1
var source: Slice
# Ao calcular uma referência sobre a grade de outro ensaio, usar
# exatamente o passo em profundidade daquele ensaio.
var _matched := Vector3.ZERO
var result: Slice
var sections: Array[Slice] = []
var bases: Array[Slice] = []
var limits := PackedVector2Array()
var _ambient := PackedVector3Array()
var grid := Projector.new()
var lines := Lines.new()
var origin := Vector3.ZERO
var bore_target_m3s := 0.
var bore_measured_m3s := 0.
var aperture_faces := PackedInt32Array()
var ports: Array[Port] = []
var walls := 0
var error := ""
var max_speed := 0.
var _lock := Mutex.new()
var _stop := false
var _fraction := 0.


func _init(slice: Slice,matched := Vector3.ZERO) -> void:
	source = slice
	_matched = matched


func stop() -> void:
	_lock.lock()
	_stop = true
	_lock.unlock()


func progress() -> float:
	_lock.lock()
	var value := _fraction
	_lock.unlock()
	return value


func _cancel(value: float) -> bool:
	_lock.lock()
	_fraction = maxf(_fraction,value)
	var stopped := _stop
	_lock.unlock()
	return stopped


func _advance(i: int, ratio: float) -> bool:
	if not error.is_empty(): return true
	var base := maxf(grid.initial/grid.reference,2.*Projector.TOLERANCE)
	var achieved := log(base/maxf(Projector.TOLERANCE,ratio))/log(base/Projector.TOLERANCE)
	return _cancel(.3+.65*clampf(maxf(achieved,float(i)/Projector.MAX_ITER),0.,1.))


func spacing() -> Vector3:
	if _matched!=Vector3.ZERO: return _matched
	# O furo precisa de quatro intervalos em X e Z. Quando o plano
	# já resolve o diâmetro, evitar perdê-lo entre camadas de 2h.
	var axis: int = Slice.NORMAL[source.plane].max_axis_index()
	var pitch := Vector3.ONE*source.step
	for pod in source.field.pods:
		# As sondas de admissão e escape usam discos digitais.
		# Manter a mesma resolução nas três direções junto às bocas.
		if minf(source.center.distance_to(pod.outlet),source.center.distance_to(pod.inlet))<source.step*6.: return pitch
		if pod.radius<4.*source.step and absf(pod.outlet[axis]-source.center[axis])+pod.radius<MIDDLE*source.step:
			if pod.outlet.distance_to(source.center)<source.step*48.: return pitch
	var r := source.field._bore_radius
	if axis==1 or r<2.*source.step or r>=4.*source.step:
		pitch[axis] *= 2.
	elif absf(source.center[axis]-source.field.bore_arm[axis])+r>MIDDLE*source.step:
		pitch[axis] *= 2.
	return pitch


func run() -> void:
	if _cancel(0.): return
	if not source or source.progress!=Slice.W or source.step<=0. or not source.samples:
		error = "Escolha um corte com ar livre."
		return
	var dims := Vector3i(Slice.W,Slice.H,Slice.H)
	var h := spacing()
	var depth: int = Slice.NORMAL[source.plane].max_axis_index()
	if source.plane==0: dims.z = Slice.W
	dims[depth] = DEPTH
	if not grid.create(dims,h):
		error = "Extensão inválida para a grade."
		return
	origin = source.center-Vector3(dims-Vector3i.ONE)*h*.5
	if not _fill(): return
	if not _barriers(): return
	_pin_bore()
	if not grid.solve(_advance,_ports if not source.field.pods.is_empty() else Callable()):
		if error.is_empty(): error = "O fluxo não convergiu. Altere o centro ou a extensão."
		return
	if not error.is_empty(): return
	grid.release_workspace()
	for port in ports:
		port.measure(grid)
		if port.resolved and absf(port.measured_kg_s-port.expected_kg_s)>1.e-6*maxf(port.expected_kg_s,1.e-9):
			error = "Vazão do motor incompatível com a grade."
			return
	if _cancel(.95): return
	for k in aperture_faces:
		bore_measured_m3s += grid.v[k]*grid.dx.x*grid.dx.z
	if not aperture_faces.is_empty() and absf(bore_measured_m3s-bore_target_m3s)>.00001*maxf(1.,absf(bore_target_m3s)):
		error = "Abertura parcialmente obstruída na grade."
		return
	_extract()
	if result and not _cancel(.985): lines.prepare(grid,origin,source.field)
	_cancel(1.)


func _fill() -> bool:
	var n := grid.n
	var h := grid.dx
	var j := grid.sy
	var k := grid.sz
	var field := source.field
	var u := grid.u
	var v := grid.v
	var w := grid.w
	var cell := grid.cell
	var pod_flow := not field.pods.is_empty()
	grid.ambient_rho = source.rho
	if pod_flow: grid.density.resize(cell.size())
	_ambient.resize(cell.size())
	var delta := Vector3.UP*h.y
	var pitch := h.y if field._generic else 0.
	var box := field.guide._bounds.grow(.0002) if field.guide else AABB()
	for z in n.z:
		if _cancel(.2*z/n.z): return false
		for x in n.x:
			var a := origin+Vector3(h.x*x,0.,h.z*z)
			var span := PackedVector2Array()
			if field.guide and a.x>=box.position.x and a.x<=box.end.x and a.z>=box.position.z and a.z<=box.end.z:
				span = field.guide.occlusion(a,Vector3.UP,field._hole,pitch)
			var base := grid.index(x,0,z)
			for y in n.y:
				var p := a+delta*y
				var i := base+y*j
				# No plano central usar exatamente o mesmo arredondamento
				# da primeira leitura, em especial na borda do recorte.
				var sample := -1
				if source.plane==0 and x==MIDDLE: sample = z+Slice.W*(Slice.H-1-y)
				elif source.plane==1 and z==MIDDLE: sample = x+Slice.W*(Slice.H-1-y)
				elif source.plane==2 and y==MIDDLE: sample = x+Slice.W*z
				if sample>=0:
					if not source.mask[sample]:
						cell[i] = 0
						continue
				elif not span.is_empty() and Surface.masked(span,p.y-a.y):
					var d := p-field.bore_arm
					if field._bore_radius<=0. or absf(d.y)>=.24 or Vector2(d.x,d.z).length()>=field._bore_radius:
						cell[i] = 0
						continue
				if pod_flow and sample<0 and field.inside_pod(p):
					cell[i] = 0
					continue
				var speed := source.flow[sample] if sample>=0 else field.velocity(p)
				if not speed.is_finite():
					error = "Velocidade inválida na amostra."
					return false
				_ambient[i] = speed
				max_speed = maxf(max_speed,speed.length())
				if pod_flow:
					grid.density[i] = source.density_at(sample) if sample>=0 else field.density(p)
					if not is_finite(grid.density[i]) or grid.density[i]<=0.:
						error = "Densidade local inválida."
						return false
					speed *= grid.density[i]/source.rho
				# Interpolação centrada nas faces comuns. No contorno
				# externo usa-se o valor da célula interna vizinha.
				u[i] += speed.x*(1. if x==n.x-1 else .5)
				u[i-1] += speed.x*(1. if x==0 else .5)
				v[i] += speed.y*(1. if y==n.y-1 else .5)
				v[i-j] += speed.y*(1. if y==0 else .5)
				w[i] += speed.z*(1. if z==n.z-1 else .5)
				w[i-k] += speed.z*(1. if z==0 else .5)
	return true


func _barriers() -> bool:
	# Uma chapa pode ser mais fina que a distância entre centros.
	# Fechar a face entre os centros quando a malha cruza a ligação.
	var skin := source.field.guide
	if not skin: return true
	var n := grid.n
	var strides := Vector3i(1,grid.sy,grid.sz)
	for axis in 3:
		var b := (axis+1)%3
		var c := (axis+2)%3
		var unit := Vector3.ZERO
		unit[axis] = 1.
		var pitch := grid.dx[axis]
		var advance := unit*maxf(1.e-6,.0005*pitch)
		var span := unit*((n[axis]+1)*pitch)
		var a: PackedFloat64Array = [grid.bx,grid.by,grid.bz][axis]
		var flux: PackedFloat64Array = [grid.u,grid.v,grid.w][axis]
		for k in n[c]:
			if _cancel(.2+(axis+float(k)/n[c])*.033): return false
			var first := origin-unit*pitch
			first[c] += grid.dx[c]*k
			for j in n[b]:
				var p := first
				p[b] += grid.dx[b]*j
				var end := p+span
				if skin._bounds.grow(.0002).intersects_segment(p,end)==null: continue
				var start := grid.index(0,0,0)+j*strides[b]+k*strides[c]
				var count := 0
				while p[axis]<end[axis]:
					var hit := skin._first(p,end,source.field._hole)
					if hit.is_empty(): break
					var point: Vector3 = hit.position
					var link := clampi(floori((point[axis]-origin[axis])/pitch+.00001),-1,n[axis]-1)
					var id := start+link*strides[axis]
					if a[id]: walls += 1
					a[id] = 0.
					flux[id] = 0.
					# Progredir mesmo com coordenadas grandes ou faces
					# coincidentes. Acima do limite, indicar a incerteza.
					var q := point+advance
					if q[axis]<=p[axis] or count>=64:
						error = "Muitas paredes no corte. Aproxime a sonda."
						return false
					p = q
					count += 1
	return true


func _ports() -> void:
	var owners := {}
	for pod in source.field.pods:
		for outlet in [true,false]:
			var port := Port.new()
			port.impose(grid,origin,pod,outlet,source.field.guide,source.field._hole)
			if not port.intersects: continue
			for i in port.ids.size():
				var key := 3*port.ids[i]+port.axes[i]
				if owners.has(key):
					error = "Bocas de motor sobrepostas. Separe os motores."
					return
				owners[key] = true
			ports.append(port)


func _pin_bore() -> void:
	# A área da máscara em degraus difere de πr². A condição sobre
	# as faces internas preserva o volume total calculado no PT-SDV.
	var field := source.field
	var r := field._bore_radius
	var h := grid.dx
	var d := field.bore_arm-origin
	var y := floori(d.y/h.y)
	if r<2.*maxf(h.x,h.z) or y<0 or y+1>=grid.n.y: return
	if minf(d.x,d.z)<r or d.x+r>h.x*(grid.n.x-1) or d.z+r>h.z*(grid.n.z-1): return
	for z in grid.n.z:
		for x in grid.n.x:
			if Vector2(x*h.x-d.x,z*h.z-d.z).length_squared()>=r*r: continue
			var k := grid.index(x,y,z)
			if grid.by[k] and grid.cell[k] and grid.cell[k+grid.sy]: aperture_faces.append(k)
	if aperture_faces.is_empty(): return
	bore_target_m3s = signf(field._bore_axis.y)*field._bore_speed*PI*r*r
	var v := bore_target_m3s/(aperture_faces.size()*h.x*h.z)
	for k in aperture_faces:
		grid.v[k] = v
		grid.by[k] = 0.


func _layer(point: Vector3) -> Slice:
	var layer := Slice.new()
	layer.center = point
	layer.plane = source.plane
	layer.step = source.step
	layer.rho = source.rho
	layer.field = source.field
	layer.progress = Slice.W
	layer.mask.resize(Slice.H*Slice.W)
	layer.flow.resize(Slice.H*Slice.W)
	if not grid.density.is_empty(): layer.density.resize(Slice.H*Slice.W)
	layer.limits = PackedVector2Array([Vector2(INF,-INF),Vector2(INF,-INF),Vector2(INF,-INF)])
	return layer


func _extract() -> void:
	var plane := source.plane
	var center := (grid.n-Vector3i.ONE)/2
	var normal := Vector3i(Slice.NORMAL[plane])
	var right := Vector3i(Slice.AXIS_H[plane])
	var up := Vector3i(Slice.AXIS_V[plane])
	var stride := grid.index(right.x,right.y,right.z)-grid.index(0,0,0)
	var cells := grid.cell
	var density := grid.density
	var variable_density := not density.is_empty()
	limits = source.limits.duplicate()
	for z in DEPTH:
		if _cancel(.95+.034*z/DEPTH): return
		var shift := normal*(z-MIDDLE)
		var layer := _layer(source.center+Vector3(shift)*grid.dx)
		var base := source if z==MIDDLE else _layer(layer.center)
		for j in Slice.H:
			var cell := center+shift+up*(Slice.MID.y-j)-right*Slice.MID.x
			var first := grid.index(cell.x,cell.y,cell.z)
			for i in Slice.W:
				var k := first+stride*i
				if cells[k]!=1: continue
				var id := i+j*Slice.W
				if variable_density:
					layer.density[id] = density[k]
					if z!=MIDDLE: base.density[id] = density[k]
				layer.add_value(id,grid.velocity(k))
				if z!=MIDDLE: base.add_value(id,_ambient[k])
		if layer.samples==0: layer.limits.fill(Vector2.ZERO)
		if base.samples==0: base.limits.fill(Vector2.ZERO)
		for row in [layer,base]:
			if row.samples==0: continue
			for j in 3:
				limits[j] = Vector2(minf(limits[j].x,row.limits[j].x),maxf(limits[j].y,row.limits[j].y))
		sections.append(layer)
		bases.append(base)
	_ambient.clear()
	if sections[MIDDLE].samples==0: error = "A seção está fechada para o ar externo."
	else: result = sections[MIDDLE]


func bounds(metric: int) -> Vector2:
	return Slice.scale(limits[metric],metric)
