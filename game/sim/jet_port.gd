# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Condição de contorno do volume local, após identificar o ar conectado.
## Cada face conecta exatamente uma célula de ar e uma da cápsula.
const Pod := preload("res://sim/jet_pod.gd")
const Grid := preload("res://sim/flux_projection.gd")
const Surface := preload("res://sim/lab_model_surface.gd")
var outlet := true
var expected_kg_s := 0.
var measured_kg_s := 0.
var projected_m2 := 0.
var resolved := false
var intersects := false
var clipped := false
var blocked := false
var ids := PackedInt32Array()
var axes := PackedByteArray()
var _direction := Vector3.ZERO


func impose(g: Grid,origin: Vector3,pod: Pod,is_exit: bool,skin: Surface = null,hole := Vector4.ZERO) -> void:
	outlet = is_exit
	expected_kg_s = pod.out_kg_s if outlet else pod.air_kg_s
	if expected_kg_s<=0.: return
	var center := pod.outlet if outlet else pod.inlet
	var radius := pod.radius if outlet else pod.inlet_radius
	_direction = pod.axis
	var normal := _direction if outlet else -_direction
	var r := Vector3.ZERO
	# Caixa envolvente da seção circular inclinada.
	for i in 3: r[i] = radius*sqrt(maxf(0.,1.-normal[i]*normal[i]))
	var last := origin+Vector3(g.n-Vector3i.ONE)*g.dx
	for i in 3:
		if center[i]+r[i]<origin[i] or center[i]-r[i]>last[i]: return
		if center[i]-r[i]<origin[i] or center[i]+r[i]>last[i]: clipped = true
	intersects = true
	var stride := Vector3i(1,g.sy,g.sz)
	for i in 3:
		if absf(normal[i])<.00001: continue
		var j := (i+1)%3
		var k := (i+2)%3
		var d := center-origin
		var u0 := maxi(0,ceili((d[j]-r[j])/g.dx[j]))
		var u1 := mini(g.n[j]-1,floori((d[j]+r[j])/g.dx[j]))
		var v0 := maxi(0,ceili((d[k]-r[k])/g.dx[k]))
		var v1 := mini(g.n[k]-1,floori((d[k]+r[k])/g.dx[k]))
		# A contribuição de uma face em degraus à área real é
		# |n_i| vezes sua área. Um corte inclinado usa os três eixos.
		var part := absf(normal[i])*g.dx[j]*g.dx[k]
		for v in range(v0,v1+1):
			var y := v*g.dx[k]-d[k]
			for u in range(u0,u1+1):
				var x := u*g.dx[j]-d[j]
				var z := -(x*normal[j]+y*normal[k])/normal[i]
				if x*x+y*y+z*z>radius*radius: continue
				var link := floori((d[i]+z-Pod.TOL/normal[i])/g.dx[i])
				if link<0 or link+1>=g.n[i]: continue
				var point := Vector3i.ZERO
				point[i] = link
				point[j] = u
				point[k] = v
				var id := g.index(point.x,point.y,point.z)
				var air := id+stride[i] if normal[i]>0. else id
				var body := id if normal[i]>0. else id+stride[i]
				if normal[i]<0.: point[i] += 1
				var inner := origin+Vector3(point)*g.dx
				if not pod.inside(inner): continue
				# Uma obstrução externa não pode se tornar uma válvula só
				# porque também faz parte da máscara de sólidos.
				if g.cell[air]!=1:
					blocked = true
					continue
				if g.cell[body]!=0: continue
				if skin:
					var outer := inner
					outer[i] += signf(normal[i])*g.dx[i]
					var mouth := inner
					mouth[i] = center[i]+z
					if not skin._first(mouth,outer,hole).is_empty():
						blocked = true
						continue
				ids.append(id)
				axes.append(i)
				projected_m2 += part
	if ids.is_empty(): return
	# Não concentrar toda a massa em uma parcela visível do disco, nem
	# forçar o fluxo total se uma obstrução fechar a maior parte da seção.
	var area := PI*radius*radius
	var ratio := projected_m2/area
	resolved = not clipped and not blocked and ids.size()>=7 and ratio>=.68 and ratio<=1.36
	var loading := expected_kg_s/(projected_m2 if resolved else maxf(area,projected_m2))/g.ambient_rho
	for m in ids.size():
		var i := axes[m]
		var id := ids[m]
		var value := _direction[i]*loading
		match i:
			0: g.u[id] = value
			1: g.v[id] = value
			2: g.w[id] = value


func measure(g: Grid) -> void:
	# Integral independente sobre as faces depois da projeção.
	measured_kg_s = 0.
	for m in ids.size():
		var i := axes[m]
		var id := ids[m]
		var q := g.u[id] if i==0 else (g.v[id] if i==1 else g.w[id])
		measured_kg_s += signf(_direction[i])*q*g.ambient_rho*g.dx[(i+1)%3]*g.dx[(i+2)%3]
