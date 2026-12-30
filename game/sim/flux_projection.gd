# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Projeção discreta da velocidade em uma caixa de volumes finitos.
## Cada face interna pertence aos dois vizinhos. A amostra u[k] fica
## entre k e k+1, v[k] entre k e k+sy, w[k] entre k e k+sz.
## A camada externa tem potencial zero. Cada face usa a condutância do
## eixo ou zero. Zero fixa o fluxo (nulo na parede, prescrito no furo).
const TOLERANCE := .000018
const MAX_ITER := 180
const MIC := .94
const OUT := 2
var n := Vector3i.ZERO
var dx := Vector3.ONE
var sy := 0
var sz := 0
var cell := PackedByteArray() # 0 sólido, 1 interior, 2 camada de contorno
var u := PackedFloat64Array()
var v := PackedFloat64Array()
var w := PackedFloat64Array()
var bx := PackedFloat64Array()
var by := PackedFloat64Array()
var bz := PackedFloat64Array()
# Com densidade prescrita, projetar o fluxo de massa dividido pela
# densidade ambiente. As mesmas faces e o mesmo operador são usados.
var ambient_rho := 1.
var density := PackedFloat32Array()
var initial := 0.
var residual := 0.
var flux_error := 0.
var iterations := 0
var reference := 0.
var blocked := 0
var enclosed := 0
var active := PackedInt32Array()
var _a := 1.
var _b := 1.
var _c := 1.
var _p := PackedFloat64Array()
var _r := PackedFloat64Array()
var _d := PackedFloat64Array()
var _t := PackedFloat64Array()
var _diag := PackedFloat64Array()
var _m := PackedFloat64Array()
var _ordinary := PackedByteArray()
var _runs := PackedInt32Array()


func create(size: Vector3i, step: Vector3) -> bool:
	if not step.is_finite() or step[step.min_axis_index()]<=0.: return false
	if size[size.min_axis_index()]<1 or size[size.max_axis_index()]>256: return false
	if size.x*size.y*size.z>600000: return false
	n = size
	density.clear()
	ambient_rho = 1.
	dx = step
	sy = n.x+2
	sz = sy*(n.y+2)
	var count := sz*(n.z+2)
	var h := step[step.min_axis_index()]
	_a = h/step.x
	_b = h/step.y
	_c = h/step.z
	cell.resize(count)
	cell.fill(OUT)
	for z in n.z:
		for y in n.y:
			var first := index(0,y,z)
			for i in range(first,first+n.x): cell[i] = 1
	for array: PackedFloat64Array in [u,v,w,bx,by,bz]:
		array.resize(count)
		array.fill(0.)
	bx.fill(_a*_a)
	by.fill(_b*_b)
	bz.fill(_c*_c)
	active.clear()
	return true


func index(x: int,y: int,z: int) -> int:
	return x+1+sy*(y+1)+sz*(z+1)


func _wall(k: int) -> void:
	bx[k] = 0.
	bx[k-1] = 0.
	by[k] = 0.
	by[k-sy] = 0.
	bz[k] = 0.
	bz[k-sz] = 0.
	u[k] = 0.
	u[k-1] = 0.
	v[k] = 0.
	v[k-sy] = 0.
	w[k] = 0.
	w[k-sz] = 0.


func _connected() -> void:
	# Câmaras seladas não têm condição externa. Removê-las evita uma
	# pressão indeterminada e evita desenhar um interior não observado.
	var border := PackedInt32Array()
	var seen := PackedByteArray()
	seen.resize(cell.size())
	blocked = 0
	enclosed = 0
	for z in n.z:
		for y in n.y:
			var start := index(0,y,z)
			for i in range(start,start+n.x):
				if not cell[i]:
					blocked += 1
					_wall(i)
				elif (cell[i-1]==OUT and bx[i-1]) or (cell[i+1]==OUT and bx[i]) \
						or (cell[i-sy]==OUT and by[i-sy]) or (cell[i+sy]==OUT and by[i]) \
						or (cell[i-sz]==OUT and bz[i-sz]) or (cell[i+sz]==OUT and bz[i]):
					seen[i] = 1
					border.append(i)
	var cur := 0
	while cur<border.size():
		var i := border[cur]
		cur += 1
		if not seen[i-1] and cell[i-1]==1 and bx[i-1]:
			seen[i-1] = 1
			border.append(i-1)
		if not seen[i+1] and cell[i+1]==1 and bx[i]:
			seen[i+1] = 1
			border.append(i+1)
		if not seen[i-sy] and cell[i-sy]==1 and by[i-sy]:
			seen[i-sy] = 1
			border.append(i-sy)
		if not seen[i+sy] and cell[i+sy]==1 and by[i]:
			seen[i+sy] = 1
			border.append(i+sy)
		if not seen[i-sz] and cell[i-sz]==1 and bz[i-sz]:
			seen[i-sz] = 1
			border.append(i-sz)
		if not seen[i+sz] and cell[i+sz]==1 and bz[i]:
			seen[i+sz] = 1
			border.append(i+sz)
	active.clear()
	for i in cell.size():
		if cell[i]!=1: continue
		if seen[i]: active.append(i)
		else:
			cell[i] = 0
			enclosed += 1
			_wall(i)


func difference(i: int) -> float:
	# Divergência × menor espaçamento, em m/s.
	return _a*(u[i]-u[i-1])+_b*(v[i]-v[i-sy])+_c*(w[i]-w[i-sz])


func _matrix() -> void:
	var m := _m
	var ax := bx
	var ay := by
	var az := bz
	var j := sy
	var k := sz
	var aa := _a*_a
	var bb := _b*_b
	var cc := _c*_c
	# Guardar as células sem faces modificadas. Junto às paredes e às
	# vazões prescritas, usar os seis coeficientes individuais.
	_ordinary.resize(cell.size())
	initial = 0.
	reference = .001
	for i: int in active:
		var r := -difference(i)
		_r[i] = r
		initial = maxf(initial,absf(r))
		reference = maxf(reference,maxf(maxf(absf(u[i]),absf(u[i-1])),maxf(
			maxf(absf(v[i]),absf(v[i-j])),maxf(absf(w[i]),absf(w[i-k])))))
		var diagonal := ax[i]+ax[i-1]+ay[i]+ay[i-j]+az[i]+az[i-k]
		_diag[i] = diagonal
		_ordinary[i] = int(ax[i]==aa and ax[i-1]==aa and ay[i]==bb and ay[i-j]==bb and az[i]==cc and az[i-k]==cc)
		# Cholesky incompleta modificada de nível zero. A diagonal
		# mantém uma fração das contribuições diagonais perdidas.
		var t := diagonal
		t -= m[i-1]*ax[i-1]*(ax[i-1]+MIC*(ay[i-1]+az[i-1]))
		t -= m[i-j]*ay[i-j]*(ay[i-j]+MIC*(ax[i-j]+az[i-j]))
		t -= m[i-k]*az[i-k]*(az[i-k]+MIC*(ax[i-k]+ay[i-k]))
		m[i] = 1./(diagonal if t<.25*diagonal else t)


# Intervalos [início, fim) contíguos e do mesmo tipo. A travessia
# preserva a ordem de active, inclusive na substituição reversa.
func _classify_runs() -> void:
	_runs.clear()
	var full := _ordinary
	var first := active[0]
	var last := first-1
	for i: int in active:
		if i!=last+1 or full[i]!=full[first]:
			_runs.append(first)
			_runs.append(last+1)
			first = i
		last = i
	_runs.append(first)
	_runs.append(last+1)


func _precondition() -> float:
	var j := sy
	var k := sz
	var ax := bx
	var ay := by
	var az := bz
	var m := _m
	var t := _t
	var r := _r
	var aa := _a*_a
	var bb := _b*_b
	var cc := _c*_c
	var dot := 0.
	var runs := _runs
	var full := _ordinary
	for q in range(0,runs.size(),2):
		var start := runs[q]
		var stop := runs[q+1]
		if full[start]:
			var left := t[start-1]
			for i in range(start,stop):
				left = m[i]*(r[i]+aa*left+bb*t[i-j]+cc*t[i-k])
				t[i] = left
		else:
			for i in range(start,stop):
				t[i] = m[i]*(r[i]+ax[i-1]*t[i-1]+ay[i-j]*t[i-j]+az[i-k]*t[i-k])
	for q in range(runs.size()-2,-1,-2):
		var start := runs[q]
		var stop := runs[q+1]
		if full[start]:
			var right := t[stop]
			for i in range(stop-1,start-1,-1):
				right = t[i]+m[i]*(aa*right+bb*t[i+j]+cc*t[i+k])
				t[i] = right
				dot += r[i]*right
		else:
			for i in range(stop-1,start-1,-1):
				t[i] += m[i]*(ax[i]*t[i+1]+ay[i]*t[i+j]+az[i]*t[i+k])
				dot += r[i]*t[i]
	return dot


func _multiply() -> float:
	var j := sy
	var k := sz
	var ax := bx
	var ay := by
	var az := bz
	var d := _d
	var t := _t
	var aa := _a*_a
	var bb := _b*_b
	var cc := _c*_c
	var diag := _diag
	var regular := aa+aa+bb+bb+cc+cc
	var dot := 0.
	var runs := _runs
	var full := _ordinary
	for q in range(0,runs.size(),2):
		var start := runs[q]
		var stop := runs[q+1]
		if full[start]:
			var left := d[start-1]
			var center := d[start]
			for i in range(start,stop):
				var right := d[i+1]
				var x := regular*center-aa*right-aa*left-bb*d[i+j]-bb*d[i-j]-cc*d[i+k]-cc*d[i-k]
				t[i] = x
				dot += x*center
				left = center
				center = right
		else:
			for i in range(start,stop):
				var center := d[i]
				var x := diag[i]*center-ax[i]*d[i+1]-ax[i-1]*d[i-1]-ay[i]*d[i+j]-ay[i-j]*d[i-j]-az[i]*d[i+k]-az[i-k]*d[i-k]
				t[i] = x
				dot += x*center
	return dot


func _correct() -> void:
	var j := sy
	var k := sz
	var p := _p
	for i: int in active:
		if bx[i]: u[i] += _a*(p[i]-p[i+1])
		if by[i]: v[i] += _b*(p[i]-p[i+j])
		if bz[i]: w[i] += _c*(p[i]-p[i+k])
		if cell[i-1]==OUT and bx[i-1]: u[i-1] -= _a*p[i]
		if cell[i-j]==OUT and by[i-j]: v[i-j] -= _b*p[i]
		if cell[i-k]==OUT and bz[i-k]: w[i-k] -= _c*p[i]
	residual = 0.
	var sum := 0.
	for i: int in active:
		var diff := difference(i)
		residual = maxf(residual,absf(diff))
		sum += diff
	flux_error = sum*dx.x*dx.y*dx.z/dx[dx.min_axis_index()]


## Após a convergência, os cortes, as linhas e a exportação precisam
## apenas do campo corrigido. Outra chamada a solve prepara nova área.
func release_workspace() -> void:
	for array: PackedFloat64Array in [_p,_r,_d,_t,_diag,_m]:
		array.clear()
	_ordinary.clear()
	_runs.clear()


func solve(interrupted := Callable(),fixed_faces := Callable()) -> bool:
	if n==Vector3i.ZERO: return false
	iterations = 0
	flux_error = 0.
	for array: PackedFloat64Array in [_p,_m,_r,_t]:
		array.resize(cell.size())
		array.fill(0.)
	_diag.resize(cell.size())
	# _d recebe a primeira direção somente se houver resíduo a corrigir.
	_connected()
	if active.is_empty(): return false
	# As paredes fechadas têm coeficiente e fluxo nulos. Uma abertura
	# pode prescrever fluxo a partir daqui sem entrar na matriz.
	if fixed_faces.is_valid(): fixed_faces.call()
	_matrix()
	residual = initial
	if not is_finite(initial) or not is_finite(reference): return false
	var goal := TOLERANCE*reference
	if initial>goal:
		_classify_runs()
		var dot := _precondition()
		_d = _t.duplicate()
		var p := _p
		var d := _d
		var r := _r
		var t := _t
		for iteration in MAX_ITER:
			if interrupted.is_valid() and interrupted.call(iteration,residual/reference): return false
			iterations = iteration+1
			var div := _multiply()
			if div<=0. or not is_finite(div): return false
			var alpha := dot/div
			var largest := 0.
			for i: int in active:
				p[i] += alpha*d[i]
				var value := r[i]-alpha*t[i]
				r[i] = value
				largest = maxf(largest,absf(value))
			residual = largest
			if residual<=goal: break
			var next := _precondition()
			var beta := next/dot
			for i: int in active: d[i] = t[i]+beta*d[i]
			dot = next
	_correct()
	return residual<=goal*1.001


func velocity(i: int) -> Vector3:
	if not density.is_empty():
		if cell[i]!=1: return Vector3.ZERO
		# Converter cada face pela densidade média interpolada antes
		# da média entre faces. Na fronteira, usar o lado do fluido.
		var d := density[i]
		return Vector3(
			u[i]/(d+(density[i+1] if cell[i+1]==1 else d))+u[i-1]/(d+(density[i-1] if cell[i-1]==1 else d)),
			v[i]/(d+(density[i+sy] if cell[i+sy]==1 else d))+v[i-sy]/(d+(density[i-sy] if cell[i-sy]==1 else d)),
			w[i]/(d+(density[i+sz] if cell[i+sz]==1 else d))+w[i-sz]/(d+(density[i-sz] if cell[i-sz]==1 else d))
		)*ambient_rho
	return Vector3(u[i]+u[i-1],v[i]+v[i-sy],w[i]+w[i-sz])*.5
