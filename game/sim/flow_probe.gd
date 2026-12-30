# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Travessia virtual da seção. Mede o campo de visualização, sem alterar
## o cálculo de forças. Uma amostra a cada 1/48 da extensão selecionada.
const Tunnel := preload("res://sim/tunnel.gd")
const Field := preload("res://sim/flow_field.gd")
const Surface := preload("res://sim/lab_model_surface.gd")
const HALF := 24
const COUNT := HALF*2+1
const AXES := [Vector3.RIGHT,Vector3.UP,Vector3.BACK]
var point := Vector3.ZERO
var axis := 1
var width := 2.
var name_ := ""
var field := Field.new()
var samples := PackedVector3Array()
var visible := PackedByteArray()
var speed := 0.
var pressure := 0.
var maximum := 0.
var minimum := 0.
var available := false
var velocity := Vector3.ZERO
var rho := 0.
var density := PackedFloat32Array()


func density_at(i: int) -> float:
	return rho if density.is_empty() else density[i]


## A leitura anterior guarda uma cópia da superfície e pode ficar
## oculta por várias trocas de modelo antes de ser consultada de novo.
func reset_mount() -> void:
	name_ = ""
	field = Field.new()


func anchors(b: Tunnel) -> Dictionary:
	var d := b.diameter
	var items := {}
	if b.generic:
		var box: AABB = b.generic.bounds
		items["Frente"] = box.get_center()-Vector3.BACK*(box.size.z*.5+.08*d)
		items["Acima"] = box.get_center()+Vector3.UP*(box.size.y*.5+.08*d)
		items["Abaixo"] = box.get_center()-Vector3.UP*(box.size.y*.5+.08*d)
		items["Atrás"] = box.get_center()+Vector3.BACK*(box.size.z*.5+.08*d)
	else:
		if b.bore_diameter>0.: items["Abertura"] = b.bore_center
		items["Sobre a asa E"] = Vector3(-3.1,1.27,.16)
		items["Sobre a asa D"] = Vector3(3.1,1.27,.16)
		items["Ponta da asa E"] = Vector3(-5.68,.9,.9)
		items["Empenagem"] = Vector3(-.73,.62,4.45)
		if b.drive==Tunnel.PISTON:
			# A 70% do raio, pouco depois do plano médio do disco.
			items["Hélice"] = Field.Wake.HUB+Vector3(-.70,0.,.15)*(.5*b.f.rotor.diameter)
	for i in b.jets.size():
		var jet := b.jets[i]
		items["Admissão %d" % (i+1)] = jet.inlet()+jet.axis*.015
	for i in b.jets.size():
		var jet := b.jets[i]
		# Afastar o cursor do plano do bocal sem sair do núcleo inicial.
		items["Jato %d" % (i+1)] = jet.outlet()-jet.axis*.025
	return items


func place(b: Tunnel, index := 0) -> void:
	var list := anchors(b)
	name_ = list.keys()[wrapi(index,0,list.size())]
	point = list[name_]
	axis = 1
	width = b.diameter*.4 if b.generic else 2.
	if name_=="Abertura":
		width = aperture_extent(b.bore_diameter)
	elif name_=="Hélice":
		# O raio ocupa 20 células. No plano frontal os dois extremos
		# ficam dentro do mapa, com folga vertical de quatro células.
		width = 1.2*b.f.rotor.diameter
	elif name_.begins_with("Admissão"):
		# A janela cobre a admissão sem alcançar a saída da cápsula.
		width = (COUNT-1.)*Tunnel.Jet.INLET_RADIUS*sqrt(PI/325.)
	elif name_.begins_with("Jato"):
		# No eixo nominal o disco cobre exatamente 37 centros da grade.
		var motor: int = list.keys().find(name_)-(list.size()-b.jets.size())
		width = (COUNT-1.)*sqrt(b.jets[motor].area_m2/37.)


static func aperture_extent(diameter: float) -> float:
	# Em furos pequenos, usar o maior disco digital com pelo menos
	# 34 cm de extensão vertical, para incluir o ar acima e abaixo.
	# Para cada um desses N, o círculo de raio sqrt(N/π) centrado
	# na grade contém N centros. Assim N h² = π r² sem ajustar Q.
	if diameter<.10:
		for cells in [45.,37.,29.,21.,13.]:
			var extent := HALF*diameter*sqrt(PI/cells)
			if extent>=.34: return extent
	return maxf(.65,diameter*2.4)


func position(i: int) -> Vector3:
	return point+AXES[axis]*(width*(i-HALF)/(COUNT-1.))


func sample(b: Tunnel, skin: Surface = null) -> void:
	field.configure(b)
	rho = b.rho
	if not b.generic: field.guide = skin
	var mask := PackedVector2Array()
	var direction: Vector3 = AXES[axis]
	if field.guide:
		mask = field.guide.occlusion(point,direction,b.f.perforation,width/(COUNT-1.) if b.generic else 0.)
	maximum = 0.
	minimum = INF
	samples.resize(COUNT)
	visible.resize(COUNT)
	density.resize(COUNT if not field.pods.is_empty() else 0)
	var radius := .5*b.bore_diameter
	for i in COUNT:
		var x := width*(i-HALF)/(COUNT-1.)
		var pos := point+direction*x
		if not density.is_empty():
			if field.inside_pod(pos):
				density[i] = 0.
				visible[i] = 0
				samples[i] = Vector3.ZERO
				continue
			density[i] = field.density(pos)
		if not mask.is_empty() and Surface.masked(mask,x):
			var rel := pos-b.bore_center
			if radius<=0. or absf(rel.y)>=.24 or Vector2(rel.x,rel.z).length()>=radius:
				if not density.is_empty(): density[i] = 0.
				visible[i] = 0
				samples[i] = Vector3.ZERO
				continue
		var v := field.velocity(pos)
		visible[i] = 1
		samples[i] = v
		var mag := v.length()
		maximum = maxf(maximum,mag)
		minimum = minf(minimum,mag)
	velocity = samples[HALF]
	available = is_finite(minimum)
	if not available: minimum = 0.
	speed = velocity.length()
	pressure = .5*density_at(HALF)*velocity.length_squared()
