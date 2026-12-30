# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Visualização de campo reduzido em eixos do corpo. Cada linha guarda
## pontos em metros e velocidade local em m/s. A balança nunca lê as linhas.
const Tunnel := preload("res://sim/tunnel.gd")
const Bore := preload("res://sim/perforation.gd")
const Surface := preload("res://sim/lab_model_surface.gd")
const Wake := preload("res://sim/prop_wake.gd")
const Pod := preload("res://sim/jet_pod.gd")
const FREE := 0
const WAKE := 1
const LEAK := 2
var paths: Array[PackedVector4Array] = []
var _rays: Array[Callable] = []
var kinds := PackedInt32Array()
var jets: Array[Dictionary] = []
var pods: Array[Pod] = []
var propeller: Wake
var _pod_box := AABB()
var _rho := 0.
var bore_velocity := Vector3.ZERO
var bore_arm := Vector3.ZERO
var guide: Surface
var _hole := Vector4.ZERO
var _a := PackedVector3Array()
var _b := PackedVector3Array()
var _strength := PackedFloat32Array()
var _core := PackedFloat32Array()
var _wind := Vector3.ZERO
var _direction := Vector3.BACK
var _speed := 0.0
var _scale := 1.0
var _generic: RefCounted
var _bore_radius := 0.0
var _bore_axis := Vector3.UP
var _bore_speed := 0.
var _bore_drift := Vector3.ZERO
var _near_sq := 0.
var _aileron := 0.0
var _flap := 0.0
var _across := Vector3.RIGHT
var _up := Vector3.UP


func _vortex(a: Vector3, b: Vector3, gamma: float, core: float) -> void:
	_a.append(a)
	_b.append(b)
	_strength.append(gamma / (4. * PI))
	_core.append(core * core)


func _horseshoe(a: Vector3, b: Vector3, normal_force: float, density: float, core: float) -> void:
	# Circulação ligada, L = ρ V Γ b. Ramos de fuga de sinais opostos.
	if _speed < .1 or absf(normal_force) < .01: return
	var gamma := normal_force / (density * maxf(4.,_speed) * a.distance_to(b))
	var aft := _direction * (22.*_scale if _generic else 22.)
	_vortex(a,b,gamma,core)
	_vortex(b,b+aft,gamma,core*.72)
	_vortex(a+aft,a,gamma,core*.72)


func configure(t: Tunnel) -> void:
	_a.clear()
	_b.clear()
	_strength.clear()
	_core.clear()
	jets.clear()
	propeller = null
	pods.clear()
	_rho = t.rho
	_wind = t.wind
	_direction = t.wind_dir
	_across = t.side_dir
	_up = t.lift_dir
	_speed = _wind.length()
	_scale = t.diameter / 11.
	_generic = t.generic.flow_copy() if t.generic else null
	guide = _generic.surface if _generic else null
	_hole = t.f.perforation if not _generic else Vector4.ZERO
	_bore_radius = .5 * t.bore_diameter
	bore_arm = t.bore_center
	bore_velocity = Vector3.ZERO
	_bore_speed = 0.
	_aileron = t.aileron
	_flap = t.flap_angle
	if t.lifting:
		for point in t.points:
			if point.has("normal_load"):
				_horseshoe(point.a,point.b,point.normal_load,t.rho,point.core)
	elif not _generic:
		var aero := t.f._aero
		var lift_axis := _direction.cross(Vector3.RIGHT)
		var bound := Vector3(0.,.82,-.17)
		_horseshoe(bound+Vector3(-5.35,.12,0),bound,aero.left_reaction.dot(lift_axis),t.rho,.42)
		_horseshoe(bound,bound+Vector3(5.35,.12,0),aero.right_reaction.dot(lift_axis),t.rho,.42)
		for point in t.points:
			if point.id == &"elevator":
				_horseshoe(Vector3(-1.63,.23,4.84),Vector3(1.63,.23,4.84),point.force.dot(lift_axis),t.rho,.34)
			elif point.id == &"fin":
				_horseshoe(Vector3(0.,1.41,5.12),Vector3(0.,.22,5.12),point.force.dot(_direction.cross(Vector3.DOWN)),t.rho,.32)
		if _bore_radius > .0:
			var area := PI * _bore_radius * _bore_radius
			_bore_axis = Bore.normal(t.f,bore_arm)
			if t.f.hole_delta_pa<0.: _bore_axis = -_bore_axis
			_bore_speed = t.f.hole_flow_m3s/area
			bore_velocity = _bore_axis * _bore_speed
			_bore_drift = (_wind.slide(_bore_axis)/maxf(.01,_bore_speed)).limit_length(4.)
			# Limite conservador da região alterada por _orifice em ambos
			# os sentidos. turn ≤ 3/4 e a faixa externa termina em 1,5 r.
			var d := 3.*maxf(.045,_bore_radius*1.45)
			var radial := .75*d*_bore_drift.length()+1.5*(_bore_radius+.64*d)
			_near_sq = (.12+d)*(.12+d)+radial*radial
		if t.drive==Tunnel.PISTON and (absf(t.induced)>.00001 or absf(aero.blade_torque)>.00001):
			propeller = Wake.new(_wind,t.rho,t.f.rotor,aero.thrust,aero.blade_torque)
			var axis := Vector3.BACK if _wind.z+.5*t.induced>=0. else Vector3.FORWARD
			jets.append({"arm":Wake.HUB,"axis":axis,"speed":t.induced,"disk":true,"radius":propeller.radius})
	for jet in t.jets:
		var pod := Pod.new(jet,_wind,_rho)
		_pod_box = pod.bounds if pods.is_empty() else _pod_box.merge(pod.bounds)
		pods.append(pod)
		# O empuxo líquido pode ser negativo mesmo com o bocal soprando.
		if not pod.lit: continue
		jets.append({"arm":pod.outlet,"axis":pod.axis,"disk":false,"speed":pod.speed,"radius":pod.radius})


func inside_pod(p: Vector3) -> bool:
	for pod in pods:
		if pod.inside(p): return true
	return false


func _avoid_pods(p: Vector3,target: Vector3) -> Vector3:
	for pod in pods:
		if not pod.crosses(p,target): continue
		var next := _skin(pod.deflect(p,target))
		if guide: next = guide.advance(p,next,_direction,_hole)
		for other in pods:
			if other.crosses(p,next): return p
		return next
	return target


static func _relative_mass(f: float) -> float:
	# m_esteira / m_ambiente. A escala do ambiente é comum a todas as
	# esteiras. Um núcleo puro domina o ar, sem dividir por zero.
	return f/maxf(1.e-9,1.-f)


func density(p: Vector3) -> float:
	# Somar massas e volumes específicos com os mesmos pesos usados
	# para a velocidade. Na tomada de ar usa-se a densidade ambiente.
	if pods.is_empty(): return _rho
	if pods.size()==1:
		var f := pods[0].fraction(p)
		return 1./lerpf(1./_rho,1./pods[0].exit_rho,f) if f>0. else _rho
	var mass := 1.
	var volume := 1./_rho
	for pod in pods:
		var f := pod.stream(p).w
		if not f: continue
		var m := _relative_mass(absf(f))
		volume += m/(pod.exit_rho if f>0. else _rho)
		mass += m
	return mass/volume if mass>1. else _rho


func _mixed(p: Vector3,air: Vector3) -> Vector3:
	# Não aplicar interpolações sucessivas, que favorecem o último
	# motor. Acumular em precisão dupla e converter só no final.
	var x := air.x
	var y := air.y
	var z := air.z
	var mass := 1.
	for pod in pods:
		var v := pod.stream(p)
		if not v.w: continue
		var m := _relative_mass(absf(v.w))
		x += m*v.x
		y += m*v.y
		z += m*v.z
		mass += m
	return Vector3(x/mass,y/mass,z/mass) if mass>1. else air


func velocity(at: Vector3) -> Vector3:
	var out := _wind
	if _generic:
		out += _generic.flow_offset(at)
	elif _speed > .0:
		# Dubleto regularizado em torno da cabine, alongado na fuselagem.
		var rel := at - Vector3(0.,.07,clampf(at.z,-1.15,1.15))
		var r2 := rel.length_squared()
		if r2 < 20. and r2 > .001:
			out += (_wind - rel * (3. * rel.dot(_wind) / r2)) * (.5 * minf(1.,.254/(r2*sqrt(r2))))
	if not _a.is_empty():
		# Biot–Savart para segmentos de vórtice de núcleo finito.
		var circulation := Vector3.ZERO
		for i in _a.size():
			var u := at - _a[i]
			var v := at - _b[i]
			var a := sqrt(u.length_squared()+_core[i])
			var b := sqrt(v.length_squared()+_core[i])
			var ab := a*b
			circulation += u.cross(v) * (_strength[i]*(a+b)/(ab*(ab+u.dot(v)+_core[i])))
		out += circulation.limit_length(.72*_speed)
	if not pods.is_empty():
		out = pods[0].velocity(at,out) if pods.size()==1 else _mixed(at,out)
	elif propeller:
		out += propeller.velocity(at)
	return _with_bore(at,out)


func _with_bore(at: Vector3,out: Vector3) -> Vector3:
	return _orifice(at-bore_arm,out) if _bore_radius>0. and at.distance_squared_to(bore_arm)<_near_sq else out


func _orifice(r: Vector3, ambient: Vector3) -> Vector3:
	# Dentro da passagem a velocidade média é Q/A em toda a seção,
	# sem diluir a borda com o vento livre. Depois da chapa, a razão
	# entre vento tangencial e velocidade do jato curva a linha central.
	var h := r.dot(_bore_axis)
	var distance := maxf(0.,absf(h)-.115)
	var length := maxf(.045,_bore_radius*(1.45 if h>0. else .82))
	if distance>=length*3.: return ambient
	var turn := distance/(length+distance)
	var axis_offset := _bore_drift * (signf(h)*turn*distance)
	var radial := r-_bore_axis*h-axis_offset
	var radius := _bore_radius+distance*(.32 if h>0. else .64)
	if radial.length_squared()>2.25*radius*radius: return ambient
	var ratio := radial.length()/radius
	var inside := 1.-smoothstep(1.-.46*turn,1.1+.49*turn,ratio)
	if distance<=0.: return ambient.lerp(bore_velocity,inside)
	# Espalhamento aproximado. A componente normal decai com a área,
	# e a tangencial cresce com a derivada do deslocamento da linha.
	var normal_speed := _bore_speed*(_bore_radius*_bore_radius)/(radius*radius)
	var jet := (_bore_axis+_bore_drift*(turn*(2.-turn)))*normal_speed
	var mix := inside*(1.-smoothstep(.20,3.,distance/length))
	return ambient.lerp(jet,mix)


func _skin(point: Vector3) -> Vector3:
	if _generic: return point
	# Envoltória aproximada para não integrar caminhos pelo interior do sólido.
	var p := point
	var dx := absf(p.x)
	if dx < .88 and p.z > -2.3 and p.z < 5.95:
		var radius := (.68-.55*smoothstep(.45,5.95,p.z)) * (.5+.5*smoothstep(-2.3,-1.15,p.z))
		var base := Vector3(0.,.11+.13*smoothstep(.65,5.95,p.z),p.z)
		var delta := p-base
		if delta.length_squared() < radius*radius:
			p = base + (delta.normalized() if delta.length_squared()>.0001 else Vector3.UP) * radius
	if dx<5.5 and p.z>-.68 and p.z<.96:
		if _bore_radius>0. and Vector2(p.x-bore_arm.x,p.z-bore_arm.z).length()<_bore_radius*.85: return p
		var height := .78+.029*(dx-.46)
		var slope := _flap if dx<2.4 else -signf(p.x)*_aileron*.30
		height -= sin(slope)*maxf(0.,p.z-.55)
		var depth := .142-.064*absf(p.z)
		if absf(p.y-height)<depth: p.y = height + (depth if p.y>=height else -depth)
	return p


func _queue(start: Vector3, count: int, spacing: float, kind: int) -> void:
	kinds.append(kind)
	_rays.append(_path.bind(start,count,spacing,kind))


## Cada faixa grava somente suas posições na lista já dimensionada.
func integrate_lane(index: int, count: int) -> void:
	for i in range(index,_rays.size(),count):
		paths[i] = _rays[i].call()


## Sonda individual para ensaios com origens fora da grade regular.
func _trace(start: Vector3, count: int, spacing: float, kind: int) -> void:
	var line := _path(start,count,spacing,kind)
	if line.size() > 1:
		paths.append(line)
		kinds.append(kind)


func _path(start: Vector3, count: int, spacing: float, kind: int) -> PackedVector4Array:
	var line := PackedVector4Array()
	var p := start
	# Fora da caixa expandida, só um deslocamento acima de dois passos
	# poderia tocar na cápsula. Esse caso inclui correções junto à pele.
	var check_pods := not pods.is_empty()
	var guard := _pod_box.grow(2.*spacing)
	var limit := 4.*spacing*spacing
	for i in count:
		var v := velocity(p)
		if v.length_squared() < .0001: break
		line.append(Vector4(p.x,p.y,p.z,v.length()))
		var stride := spacing
		if kind == WAKE and i < 8: stride *= .35
		var next := _skin(p + v.normalized()*stride)
		if guide: next = guide.advance(p,next,_direction,_hole)
		if check_pods and (guard.has_point(p) or p.distance_squared_to(next)>limit):
			next = _avoid_pods(p,next)
		if next==p: break
		if kind==WAKE and i>0:
			# Parar em vez de oscilar ao cruzar o ponto de estagnação
			# de um jato contra o vento de cauda.
			var last := line[i-1]
			if next.distance_squared_to(Vector3(last.x,last.y,last.z))<.1*stride*stride: break
		p = next
	return line


func _jet_path(center: Vector3) -> PackedVector4Array:
	# Integrar do centro para os dois lados da abertura. A malha fina no
	# gargalo resolve a mudança de direção sem pular de uma chapa à outra.
	var line := PackedVector4Array()
	for sense in [-1.,1.]:
		var p := center
		for i in 43:
			var v := velocity(p)
			if v.length_squared()<.0001: break
			if i>0 or sense<0.: line.append(Vector4(p.x,p.y,p.z,v.length()))
			var distance := p.distance_to(center)
			var stride: float = sense * lerpf(.017,.14,smoothstep(.21,.86,distance))
			var mid := velocity(p+v.normalized()*(.5*stride))
			var next := _skin(p+mid.normalized()*stride)
			if guide: next = guide.advance(p,next,_direction,_hole)
			if not pods.is_empty(): next = _avoid_pods(p,next)
			if next==p: break
			p = next
		if sense<0.: line.reverse()
	return line


func rebuild(t: Tunnel, dense := false) -> void:
	configure(t)
	generate(dense)


func generate(dense: bool) -> void:
	prepare_lines(dense)
	integrate_lane(0,1)
	finish_lines()


func prepare_lines(dense: bool) -> void:
	_rays.clear()
	paths.clear()
	kinds.clear()
	if _speed > .05:
		var n := 8 if dense else 5
		var half := .5
		var origin := Vector3.ZERO
		if _generic:
			half = maxf(.06*_scale,.5*_up.abs().dot(_generic.bounds.size))
			origin = _generic.bounds.get_center()
		for i in range(-n,n+1):
			for j in range(-2 if dense else -1,3 if dense else 2):
				var level := .25 + (0.85 if dense else 1.35)*j
				if _generic: level = (.023+(.44 if dense else .72)*j)*half/_scale
				var start := origin+(_across*(float(i)*6.65/n)+_up*level-_direction*8.2)*_scale
				_queue(start,65 if dense else 51,(.28 if dense else .36)*_scale,FREE)
	for jet in jets:
		var axis: Vector3 = jet.axis
		var across := axis.cross(Vector3.UP).normalized()
		if across.is_zero_approx(): across = Vector3.RIGHT
		for i in 8:
			var radius: float = jet.radius * (.90 if jet.disk else .62)
			var at: Vector3 = jet.arm + across.rotated(axis,TAU*i/8.) * radius
			_queue(at,48,.21,WAKE)
	if bore_velocity.length_squared() > .001:
		var axis := bore_velocity.normalized()
		for i in 7:
			var delta := Vector3.ZERO if i == 6 else Vector3.RIGHT.slide(axis).normalized().rotated(axis,TAU*i/6.)*(_bore_radius*.56)
			kinds.append(LEAK)
			_rays.append(_jet_path.bind(bore_arm+delta))

	paths.resize(_rays.size())


func finish_lines() -> void:
	_rays.clear()
	for i in range(paths.size()-1,-1,-1):
		if paths[i].size()<2:
			paths.remove_at(i)
			kinds.remove_at(i)
