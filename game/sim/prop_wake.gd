# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Esteira no túnel. A tração e o torque vêm do mapa das pás. A cada
## seção, normaliza o perfil misturado pelo impulso axial e pelo momento
## angular transportados. O balanço é do disco isolado antes das paredes.
const Rotor := preload("res://sim/propeller.gd")
const HUB := Vector3(0.,0.,-2.30)
var radius := 0.
var primary: Disk
var brake: Disk


static func jump(thrust: float,u: float,rho: float,diameter: float) -> float:
	# T = ρ A (u + Δv/2) Δv. Raiz de indução fraca, inclusive quando
	# as pás retiram energia do ar. Evitar cancelamento perto de T=0.
	var source := 8.*thrust/(rho*PI*diameter*diameter)
	var total := sqrt(maxf(0.,u*u+source))+u
	return source/total if total>0. else 0.


static func induced(wind_z: float,rho: float,mount: Rotor.Mount,thrust: float) -> float:
	if wind_z>=0.: return jump(thrust,wind_z,rho,mount.diameter)
	var passive := Rotor.loads(0.,wind_z/mount.diameter,rho,mount).x
	return jump(maxf(0.,thrust-passive),0.,rho,mount.diameter)-jump(-passive,-wind_z,rho,mount.diameter)


class Disk:
	var u := 0.
	var r := 0.
	var dv := 0.
	var sign_z := 1.
	var volume := 0.
	var torque := 0.
	var skew := Vector2.ZERO
	var outside := 0.

	func _init(rad: float,wind: Vector3,axis: float,increment: float,specific_torque: float) -> void:
		r = rad
		u = maxf(0.,wind.z*axis)
		dv = increment
		sign_z = axis
		volume = r*r*(u+.5*dv)
		torque = specific_torque
		skew = (Vector2(wind.x,wind.y)/maxf(1.,u+dv)).limit_length(2.)
		outside = maxf(r,sqrt(volume/maxf(1.e-9,u+dv)))+.04*r

	func velocity(rel: Vector3) -> Vector3:
		var z := rel.z*sign_z
		if z< -2.*r: return Vector3.ZERO
		var travel := maxf(0.,z)
		var radial := Vector2(rel.x,rel.y)-skew*travel
		var d2 := radial.length_squared()
		var limit := outside+.24*travel
		if d2>=limit*limit: return Vector3.ZERO
		# O raio do tubo varia pela continuidade de massa. Com arrasto
		# no disco a seção cresce, enquanto com tração ela se contrai.
		var fraction := smoothstep(-2.*r,2.*r,z)
		var w := fraction*dv
		var size := sqrt(volume/(u+w)) if z>0. else r
		var layer := .04*r+.24*travel
		var c := maxf(0.,size-.5*layer)
		if d2>=(c+layer)*(c+layer): return Vector3.ZERO
		var shape := 1.-smoothstep(c,c+layer,sqrt(d2))
		# Fator π comum omitido. A1 e A2 são as integrais de φ e φ²
		# na seção. Para w<0, escolher a raiz que não inverte o vento.
		var cc := c*c
		var cl := c*layer
		var ll := layer*layer
		var a1 := cc+cl+.30*ll
		var a2 := cc+(26.*cl+6.*ll)/35.
		var target := w*(volume if z>0. else r*r*(u+w))
		var a := u*a1
		var center := 0.
		if target!=0.:
			center = 2.*target/(a+sqrt(maxf(0.,a*a+4.*a2*target)))
		# vθ = Ω r φ. Usar os segundos momentos polares da mesma
		# camada. A rotação do ar muda de sinal quando ele move as pás.
		var spin := 0.
		if z>-.08*r and torque!=0.:
			var b1 := cc*(.5*cc+cl+.9*ll)+ll*(.4*cl+ll/14.)
			var b2 := cc*(.5*cc+(26.*cl+18.*ll)/35.)+ll*(76.*cl+11.*ll)/420.
			var rate := u*b1+center*b2
			if rate>1.e-12: spin = torque*smoothstep(-.08*r,.08*r,z)/rate
		# Derivada da indução axial no núcleo do tubo.
		var f := z/(2.*r)
		var inward := -.1875*dv*maxf(0.,1.-f*f)/r
		return Vector3(inward*radial.x-spin*radial.y,inward*radial.y+spin*radial.x,center*sign_z)*shape


func _init(wind: Vector3,rho: float,mount: Rotor.Mount,thrust: float,resistant: float) -> void:
	radius = .5*mount.diameter
	# As pás giram em torno de −Z. O fluido recebe o oposto do torque
	# que exerce sobre elas. O eixo inclui atrito e inércia, por isso
	# usar o esforço aerodinâmico das pás e não o torque do motor.
	if wind.z<0.:
		# Vento de cauda. Separar o arrasto passivo e o sopro gerado
		# pela rotação. A superposição não resolve anel de vórtices.
		var passive := Rotor.loads(0.,wind.z/mount.diameter,rho,mount)
		brake = Disk.new(radius,wind,-1.,jump(-passive.x,-wind.z,rho,mount.diameter),-passive.y/(PI*rho))
		thrust = maxf(0.,thrust-passive.x)
		resistant -= passive.y
	if thrust!=0. or (wind.z>0. and resistant!=0.):
		var delta := jump(thrust,maxf(0.,wind.z),rho,mount.diameter)
		primary = Disk.new(radius,wind,1.,delta,-resistant/(PI*rho))


func velocity(point: Vector3) -> Vector3:
	var rel := point-HUB
	var flow := primary.velocity(rel) if primary else Vector3.ZERO
	if brake: flow += brake.velocity(rel)
	return flow
