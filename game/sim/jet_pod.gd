# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Fotografia da cápsula para consultas nas linhas, sonda e volume local.
## O eixo aponta para o escape. A geometria acompanha TunnelStage._make_pod.
const Jet := preload("res://sim/turbojet.gd")
const Air := preload("res://sim/atmosphere.gd")
const INLET_Z := Jet.INLET_Z
const TOL := .00001
var center: Vector3
var axis: Vector3
var inlet: Vector3
var outlet: Vector3
var radius: float
var inlet_radius := Jet.INLET_RADIUS
var inlet_speed: float
var bounds: AABB
var speed: float
var exit_rho: float
var air_kg_s: float
var out_kg_s: float
var active: bool
var lit: bool
var drift: Vector3
var _rho_ratio: float
var _spread: float
var _shell := PackedVector4Array()


func _init(j: Jet,wind: Vector3,ambient_rho := Air.RHO0) -> void:
	center = j.arm
	axis = -j.axis
	inlet = j.inlet()
	outlet = j.outlet()
	radius = j.nozzle_radius()
	bounds = AABB(inlet,Vector3.ZERO).expand(outlet).grow(maxf(.255,radius)+TOL)
	speed = j.exit_ms
	air_kg_s = j.air_kg_s
	inlet_speed = air_kg_s/(ambient_rho*PI*inlet_radius*inlet_radius)
	out_kg_s = j.air_kg_s+j.fuel_kg_s
	exit_rho = j.exit_pa/(Air.R*j.exhaust_k) if j.exhaust_k>0. else 0.
	_rho_ratio = exit_rho/ambient_rho
	active = out_kg_s>0. and speed>0.
	lit = j.fuel_kg_s>0.
	drift = (wind.slide(axis)/maxf(.1,speed)).limit_length(2.) if active else Vector3.ZERO
	_spread = .27+drift.length()
	# Cada segmento usa (z inicial, z final, raio inicial, raio final).
	_shell = PackedVector4Array([
		Vector4(INLET_Z,-.535,inlet_radius,inlet_radius),
		Vector4(-.535,-.465,.255,.255),
		Vector4(-.465,-.30,.24,.24),
		Vector4(-.30,-.24,.245,.245),
		Vector4(-.24,.51,.24,.24),
		Vector4(.51,.755,lerpf(.23,.11,(.51-.465)/.29),.11),
		Vector4(.755,Jet.EXIT_Z,radius,radius)])


func inside(p: Vector3) -> bool:
	if not bounds.has_point(p): return false
	var relative := p-center
	var z := relative.dot(axis)
	# Os dois planos de medição permanecem livres mesmo com Vector3 em float32.
	if z<=INLET_Z+TOL or z>=Jet.EXIT_Z-TOL: return false
	var d2 := (relative-axis*z).length_squared()
	for part in _shell:
		if z>part.y: continue
		var r := lerpf(part.z,part.w,(z-part.x)/(part.y-part.x))
		return d2<r*r
	return false


## Verificar o segmento inteiro. Duas extremidades no ar podem ficar em
## lados opostos do bocal quando o passo de integração excede o diâmetro.
func crosses(a: Vector3,b: Vector3) -> bool:
	if not bounds.has_point(a) and bounds.intersects_segment(a,b)==null: return false
	var rel := a-center
	var delta := b-a
	var start := rel.dot(axis)
	var step := delta.dot(axis)
	var low := minf(start,start+step)
	var high := maxf(start,start+step)
	if high<=INLET_Z+TOL or low>=Jet.EXIT_Z-TOL: return false
	var u := rel-axis*start
	var v := delta-axis*step
	var uv := u.dot(v)
	var vv := v.length_squared()
	var nearest := clampf(-uv/maxf(1.e-18,vv),0.,1.)
	if (u+v*nearest).length_squared()>maxf(.255,radius)**2: return false
	for part in _shell:
		if low>part.y or high<part.x: continue
		var first := 0.
		var last := 1.
		if absf(step)>1.e-8:
			var t0 := (part.x-start)/step
			var t1 := (part.y-start)/step
			first = maxf(0.,minf(t0,t1))
			last = minf(1.,maxf(t0,t1))
		var slope := (part.w-part.z)/(part.y-part.x)
		var r := part.z+slope*(start-part.x)
		var dr := step*slope
		# Mínimo de ‖u+t v‖² − (r+t dr)² no trecho coberto.
		var aa := vv-dr*dr
		var bb := uv-r*dr
		var t := clampf(-bb/aa,first,last) if aa>0. else (first if 2.*bb+aa*(first+last)>0. else last)
		var size := r+t*dr
		if (u+v*t).length_squared()<size*size: return true
	return false


func deflect(a: Vector3,b: Vector3) -> Vector3:
	var v := b-a
	var step := v.dot(axis)
	var z := (a-inlet).dot(axis)
	if z<=TOL and step>0.:
		var mouth := a+v*clampf(-z/step,0.,1.)
		if mouth.distance_squared_to(inlet)<=inlet_radius*inlet_radius: return mouth
	var outward := (a-center).slide(axis).normalized()
	if outward.is_zero_approx(): return a
	var span := v.length()
	var tangent := v.slide(outward)
	for gain in [.25,.75,2.]:
		var target: Vector3 = a+(tangent+outward*(span*gain)).normalized()*span
		if not crosses(a,target): return target
	return a


## Fração do gás de escape e desvio local da tangente. A densidade e
## a velocidade recebem exatamente a mesma diluição na camada de mistura.
func _profile(delta: Vector3,z: float) -> Vector2:
	var travel := maxf(0.,z-radius)
	# Raio externo conservador, incluindo todo o desvio transversal.
	var bound := radius+travel*_spread
	if delta.length_squared()>z*z+bound*bound+.000001: return Vector2.ZERO
	var turn := travel/(travel+4.*radius)
	var d2 := (delta-axis*z-drift*(travel*turn)).length_squared()
	var core := maxf(0.,radius-.10*travel)
	var layer := .27*travel
	if d2>(core+layer)*(core+layer): return Vector2.ZERO
	var mix := 1. if d2<=core*core else 1.-smoothstep(core,core+maxf(.00001,layer),sqrt(d2))
	# Integral radial do quadrado do perfil cúbico, à densidade de saída.
	var effective := sqrt(core*core+layer*(26.*core+6.*layer)/35.)
	var f := mix*minf(1.,radius/effective)
	# Recuperar uma fração a compatível com ρ(a) a² = ρe f².
	# Usar a raiz positiva da quadrática com mistura de volume específico.
	var h := .5*(1.-_rho_ratio)*f
	var a := f*(h+sqrt(h*h+_rho_ratio))
	return Vector2(a,turn*(2.-turn))


func fraction(p: Vector3) -> float:
	if not active: return 0.
	var delta := p-outlet
	var z := delta.dot(axis)
	return 0. if z< -TOL else _profile(delta,z).x


## Velocidade do gás antes de diluir. O módulo de W é a fração
## local em relação ao ambiente. Negativo identifica a captação de ar.
func stream(p: Vector3) -> Vector4:
	if not active: return Vector4.ZERO
	var delta := p-outlet
	var z := delta.dot(axis)
	if z>=-TOL:
		# Velocidade axial na saída. Depois de um raio, arraste pelo vento.
		var profile := _profile(delta,z)
		if profile.x<=0.: return Vector4.ZERO
		var jet := (axis+drift*profile.y).normalized()*speed
		return Vector4(jet.x,jet.y,jet.z,profile.x)
	# A seção de entrada é calibrada pela vazão de ar, sem o combustível.
	# A captura é aproximada por um tubo que se alarga para a frente.
	delta = p-inlet
	z = -delta.dot(axis)
	if z< -TOL or z>2.*inlet_radius: return Vector4.ZERO
	var radial := delta+axis*z
	var t := smoothstep(.025,2.*inlet_radius,z)
	var ratio := 1.+.65*t
	var extent := inlet_radius*ratio
	var rim := 1.-smoothstep(extent,extent+maxf(TOL,t*inlet_radius),radial.length())
	if rim<=0.: return Vector4.ZERO
	var local := (axis-radial*(t/extent))*(inlet_speed/(ratio*ratio))
	return Vector4(local.x,local.y,local.z,-rim*(1.-t))


func velocity(p: Vector3,ambient: Vector3) -> Vector3:
	var v := stream(p)
	if not v.w: return ambient
	return ambient.lerp(Vector3(v.x,v.y,v.z),absf(v.w))
