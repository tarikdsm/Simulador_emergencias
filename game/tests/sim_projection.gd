# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Teste do operador de fluxo sem renderizador, malhas ou cache de classes.
const Box := preload("res://sim/flux_projection.gd")
var checks := 0
var failures := 0


func check(ok: bool,msg: String) -> void:
	checks += 1
	if ok: return
	print("FAIL ",msg)
	failures += 1


func _init() -> void:
	for h in [Vector3.ONE,Vector3(2.,1.,1.),Vector3(1.,2.,1.),Vector3(1.,1.,2.)]:
		_manufactured(h)
	_boundaries()
	_rows()
	_stratified()
	for radius in [3,5,7]:
		_sphere(radius)
	print("PROJECTION checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))


func _stratified() -> void:
	# Mesma vazão de massa em cada fileira. A velocidade axial precisa
	# crescer onde o gás é menos denso, inclusive junto ao contorno.
	var b := Box.new()
	var n := Vector3i(7,8,9)
	check(b.create(n,Vector3.ONE*.02),"grade com densidade variável")
	b.ambient_rho = 1.225
	b.density.resize(b.cell.size())
	for z in n.z:
		for y in n.y:
			for x in n.x: b.density[b.index(x,y,z)] = .4+.1*y
	b.w.fill(4.)
	check(b.solve() and b.iterations==0 and b.residual==0.,"massa constante entre seções")
	var worst := 0.
	for id in b.active:
		var flux := b.velocity(id)*b.density[id]
		worst = maxf(worst,flux.distance_to(Vector3.BACK*(4.*b.ambient_rho)))
	check(worst<.000001,"velocidade inversa à densidade")
	check(b.create(n,Vector3.ONE) and b.density.is_empty() and b.ambient_rho==1.,"limpar densidade ao reiniciar")


func _manufactured(h: Vector3) -> void:
	var box := Box.new()
	var n := Vector3i(13,17,9)
	check(box.create(n,h),"caixa")
	var free := Vector3(2.,-3.,1.)
	box.u.fill(free.x)
	box.v.fill(free.y)
	box.w.fill(free.z)
	check(box.solve() and box.iterations==0 and box.residual==0.,"preservar vento uniforme")
	var phi := PackedFloat64Array()
	phi.resize(box.cell.size())
	for z in n.z:
		for y in n.y:
			for x in n.x:
				phi[box.index(x,y,z)] = 4.*sin(PI*(x+1)/(n.x+1))*sin(PI*(y+1)/(n.y+1))*sin(PI*(z+1)/(n.z+1))
	for i in range(0,phi.size()-box.sz):
		box.u[i] += (phi[i+1]-phi[i])/h.x
		box.v[i] += (phi[i+box.sy]-phi[i])/h.y
		box.w[i] += (phi[i+box.sz]-phi[i])/h.z
	# Autovalor do laplaciano da caixa discreta nesta onda.
	var expected := 0.
	for j in 3: expected += 8.*(1.-cos(PI/(n[j]+1)))/(h[j]*h[j])
	check(box.solve() and absf(box.initial-expected)<1.e-10,"divergência inicial conhecida")
	var worst := 0.
	for i in box.active: worst = maxf(worst,box.velocity(i).distance_to(free))
	check(worst<.0001,"remover campo gradiente")
	check(box.residual<.0001*box.reference,"balanço local")
	var once := box.u.duplicate()
	var center := box.index(6,8,4)
	var velocity := box.velocity(center)
	var residual := box.residual
	box.release_workspace()
	check(box._p.is_empty() and box._m.is_empty() and box._r.is_empty() and box._d.is_empty() and
		box._t.is_empty() and box._diag.is_empty() and box._ordinary.is_empty() and box._runs.is_empty(),"liberar matrizes temporárias")
	check(box.velocity(center)==velocity and box.residual==residual,"manter os dados do corte")
	check(box.solve() and box.u==once,"idempotência")
	print("GRADIENT step=",h," max=",worst)


func _rows() -> void:
	# Paredes internas separam trechos com faces regulares, inclusive
	# um trecho de uma célula. A cavidade remove um índice da fileira.
	var b := Box.new()
	var n := Vector3i(29,6,5)
	check(b.create(n,Vector3(1.,2.,1.)),"grade mista com paredes")
	var phi := PackedFloat64Array()
	phi.resize(b.cell.size())
	for z in n.z:
		for y in n.y:
			for x in n.x: phi[b.index(x,y,z)] = sin(.3*x+.7*y-1.1*z)
	for i in range(phi.size()-b.sz):
		b.u[i] = phi[i+1]-phi[i]
		b.v[i] = .5*(phi[i+b.sy]-phi[i])
		b.w[i] = phi[i+b.sz]-phi[i]
	for z in n.z:
		for y in n.y:
			for x in [1,4,6,7,15]:
				var face := b.index(x,y,z)
				b.bx[face] = 0.
				b.u[face] = 0.
	b.cell[b.index(11,2,1)] = 0
	check(b.solve() and b.blocked==1,"convergência entre paredes")
	var worst := 0.
	for i in b.active: worst = maxf(worst,b.velocity(i).length())
	check(worst<.0002,"remover gradiente nas duas extremidades dos trechos")


func _boundaries() -> void:
	var b := Box.new()
	check(not b.create(Vector3i.ONE,Vector3.ZERO) and not b.create(Vector3i.ONE*500,Vector3.ONE),"limite geométrico")
	check(b.create(Vector3i(7,8,9),Vector3.ONE),"malha mista")
	var id := b.index(3,4,5)
	b.bx[id] = 0.
	b.bx[id-1] = 0.
	b.by[id] = 0.
	b.by[id-b.sy] = 0.
	b.bz[id] = 0.
	b.bz[id-b.sz] = 0.
	b.u.fill(10.)
	b.u[id] = 0.
	b.u[id-1] = 0.
	b.u[id+1] = 0.
	b.bx[id+1] = 0.
	check(b.solve() and b.enclosed==1 and not b.cell[id],"descartar caixa hermética")
	check(b.u[id+1]==0.,"parede fina")
	var unbalanced := b.index(1,1,1)
	b.u[unbalanced] = 12.75
	b.bx[unbalanced] = 0.
	check(b.solve() and b.u[unbalanced]==12.75,"vazão prescrita")
	b.release_workspace()
	b.u[id+2] = -12.
	var notice := PackedFloat64Array()
	var done := b.solve(func(i: int,r: float) -> bool:
		notice.append(i)
		notice.append(r)
		return true)
	check(not done and b.u[id+2]==-12.,"interrupção sem aplicar a correção")
	check(notice.size()==2 and notice[0]==0. and notice[1]==b.initial/b.reference,"progresso inicial")
	check(b.solve() and b.u[unbalanced]==12.75,"repetir a projeção cancelada")
	b.cell.fill(0)
	check(not b.solve(),"sem células de ar")


func _sphere(r: int) -> void:
	var b := Box.new()
	var half := 4*r
	var side := 2*half+1
	check(b.create(Vector3i.ONE*side,Vector3.ONE/r),"esfera")
	b.u.fill(1.)
	for z in range(-half,half+1):
		for y in range(-half,half+1):
			for x in range(-half,half+1):
				if x*x+y*y+z*z<r*r: b.cell[b.index(x+half,y+half,z+half)] = 0
	check(b.solve(),"solução na esfera")
	var sum := 0.
	var peak := 0.
	var wall := 0.
	var measured := 0
	for i in b.active:
		if not b.cell[i+1]: wall = maxf(wall,absf(b.u[i]))
		if not b.cell[i-1]: wall = maxf(wall,absf(b.u[i-1]))
		if not b.cell[i+b.sy]: wall = maxf(wall,absf(b.v[i]))
		if not b.cell[i-b.sy]: wall = maxf(wall,absf(b.v[i-b.sy]))
		if not b.cell[i+b.sz]: wall = maxf(wall,absf(b.w[i]))
		if not b.cell[i-b.sz]: wall = maxf(wall,absf(b.w[i-b.sz]))
		var p := Vector3(i%b.sy-1-half,(i%b.sz)/b.sy-1-half,i/b.sz-1-half)/r
		var distance := p.length()
		if distance<1.5 or distance>2.5: continue
		var exact := Vector3.RIGHT+(Vector3.RIGHT-p*(3.*p.x/p.length_squared()))*(.5/pow(distance,3.))
		var err := b.velocity(i).distance_to(exact)
		peak = maxf(peak,err)
		sum += err*err
		measured += 1
	var rms := sqrt(sum/measured)
	print("SPHERE radius=%d samples=%d rms=%.7f peak=%.7f wall=%.8f residual=%.8f flux=%.8f" % [r,measured,rms,peak,wall,b.residual,b.flux_error])
	check(measured>800 and rms<.03 and peak<.1,"comparação com escoamento potencial")
	check(b.residual/b.reference<.0001 and absf(b.flux_error)<.001,"diferença de vazão")
	check(wall==0.,"sem fluxo normal nas paredes")
