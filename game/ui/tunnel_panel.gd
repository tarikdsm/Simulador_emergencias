# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Organização e unidades do painel do laboratório. O modelo não lê a UI.
const Lab := preload("res://sim/tunnel.gd")
const Mount := preload("res://ui/tunnel_mount.gd")
const GROUPS := ["Vento","Atmosfera","Comandos","Motor","Avaria","Modelo","Sonda 3D"]
const TITLES := ["Fluxo de entrada","Propriedades do ar","Superfícies móveis","Propulsão","Asa esquerda","Corpo de prova","Perfil do vento"]
const AIR_MODES := ["Padrão ISA","Pressão e T","Densidade e T","Pressão e ρ"]
const DRIVES := ["Hélice PT-SDV","Um turbojato","Dois turbojatos","Sem motor"]
var items: Array[Dictionary] = []
var b: Lab
var group := 0
var cursor := 0
var hint := ""
var applied := false
var kind := 0
var mount: Mount
var channels := PackedStringArray()
var max_flap := 0.
var dimensions := false
var thermal := false
var tuning := false
var positioning := false
var jet_id := 0
var probe := preload("res://sim/flow_probe.gd").new()


func _slider(id: StringName, name_: String, v: float, lo: float, hi: float, increment: float,
		unit: String, digits := 1) -> void:
	items.append({"id":id,"label":name_,"value":v,"low":lo,"high":hi,"step":increment,
		"unit":unit,"digits":digits,"type":&"number"})


func _choose(id: StringName, name_: String, choice: String) -> void:
	items.append({"id":id,"label":name_,"value":choice,"type":&"choice"})


func _action(id: StringName, name_: String) -> void:
	items.append({"id":id,"label":name_,"type":&"action"})


func rebuild() -> void:
	items.clear()
	if b.drive!=Lab.PISTON: thermal = false
	if b.drive==Lab.BARE: tuning = false
	if b.jets.is_empty(): positioning = false
	if b.drive!=Lab.TWIN_JET: jet_id = 0
	match group:
		0:
			_slider(&"speed","Velocidade",b.speed,0.,100.,.5,"m/s")
			_slider(&"azimuth","Origem horizontal",rad_to_deg(b.azimuth),-180.,180.,1.,"°",0)
			_slider(&"incidence","Fluxo vertical",rad_to_deg(b.incidence),-90.,90.,.5,"°")
			_slider(&"gust","Amplitude da rajada",b.gust,0.,30.,.5,"m/s")
			_slider(&"period","Período",b.period,.5,20.,.25,"s",2)
			if not b.generic: _slider(&"height","Altura sobre o solo",b.height,1.25,1000.,.25,"m",2)
			_action(&"still","Zerar vento e rajadas")
			_action(&"archive","Salvar ou abrir condição…")
			hint = "0° vem do nariz. +90° vem da direita. Fluxo vertical positivo sobe sob o modelo."
		1:
			_choose(&"mode","Vínculo",AIR_MODES[b.gas_mode])
			_slider(&"altitude","Altitude",b.altitude,-500.,11000.,50.,"m",0)
			_slider(&"pressure","Pressão",b.pressure*.01,120.,1800.,1.,"hPa")
			_slider(&"rho","Densidade",b.rho,.113,3.484,.005,"kg/m³",3)
			_slider(&"temperature","Temperatura",b.temperature-273.15,-93.15,96.85,.5,"°C")
			_slider(&"gravity","Gravidade",b.gravity,.5,25.,.05,"m/s²",3)
			_action(&"apply_air","Restaurar voo livre" if applied else "Usar no voo livre")
			hint = "p = ρRT. Ajuste dois valores e o terceiro acompanha. A altitude controla o modo ISA."
		2:
			if b.generic and channels.is_empty():
				_action(&"trainer","Voltar ao PT-SDV")
				_action(&"glider","Montar planador de ensaio")
				hint = "Malha estática. O planador demonstra um GLB com comandos articulados."
			elif b.generic:
				if "aileron" in channels: _slider(&"aileron","Ailerons",b.aileron*100.,-100.,100.,5.,"%",0)
				if "elevator" in channels: _slider(&"elevator","Profundor",b.elevator*100.,-100.,100.,5.,"%",0)
				if "rudder" in channels: _slider(&"rudder","Leme de direção",b.rudder*100.,-100.,100.,5.,"%",0)
				if "flaps" in channels: _slider(&"flaps","Flaps",rad_to_deg(b.flap_angle),0.,rad_to_deg(max_flap),1.,"°",1)
				_action(&"neutral","Neutralizar superfícies")
				hint = "O GLB define o eixo e o curso de cada peça. A balança usa a posição de cada painel."
				if b.lifting: hint = "A linha sustentadora usa o sentido e o curso das peças do GLB para calcular a carga em cada seção."
			else:
				_slider(&"aileron","Ailerons",b.aileron*100.,-100.,100.,5.,"%",0)
				_slider(&"elevator","Profundor",b.elevator*23.,-23.,23.,.5,"°")
				_slider(&"rudder","Leme de direção",b.rudder*22.,-22.,22.,.5,"°")
				_slider(&"flaps","Flaps",rad_to_deg(b.flap_angle),0.,30.,1.,"°",0)
				_action(&"neutral","Neutralizar superfícies")
				_action(&"trim","Equilibrar no suporte")
				hint = "Valores positivos inclinam à direita, levantam o nariz e aplicam pedal direito. Flaps positivos descem."
		3:
			if positioning:
				if b.jets.size()==2: _choose(&"jet_id","Motor","Esquerdo" if jet_id==0 else "Direito")
				var jet := b.jets[jet_id]
				var limit := .65*b.diameter
				var step := .0001 if limit<1. else .01
				for i in 3:
					_slider([&"jet_x",&"jet_y",&"jet_z"][i],"Posição "+"XYZ"[i],jet.arm[i],-limit,limit,step,"m",4 if limit<1. else 2)
				_slider(&"jet_yaw","Direção",rad_to_deg(jet.heading()),-30.,30.,.5,"°")
				if b.jets.size()==2: _slider(&"jet_span","Braço simétrico",b.jet_span,.05*b.diameter,.45*b.diameter,.05,"m",2)
				else: _action(&"factory","Restaurar turbojato")
				_action(&"positioning","Voltar à propulsão")
				hint = "X à direita, Y acima, Z atrás. Direção positiva à direita. Braço simétrico ajusta X nos dois motores."
				cursor = clampi(cursor,0,items.size()-1)
				return
			if tuning:
				if b.drive==Lab.PISTON:
					_slider(&"rating","Potência nominal",b.f.rotor.rating*.001,60.,180.,1.,"kW",2)
					_slider(&"disk","Diâmetro",b.f.rotor.diameter,1.68,2.12,.01,"m",4)
					_slider(&"inertia","Inércia do eixo",b.f.rotor.inertia,.6,3.,.05,"kg·m²",2)
					_action(&"factory","Restaurar motor de série")
					_action(&"equilibrate","Estabilizar rotação")
					hint = "Hélice de passo fixo. A carga das pás muda com o diâmetro. O motor é avaliado a 2.700 rpm."
				else:
					if b.jets.size()==2: _choose(&"jet_id","Parâmetros","Esquerdo" if jet_id==0 else "Direito")
					var jet := b.jets[jet_id]
					_slider(&"area","Área do bocal",jet.area_m2*10000.,30.,180.,1.,"cm²",0)
					_slider(&"ratio","Razão de pressão",jet.pressure_ratio,1.8,10.,.1,"",1)
					_slider(&"hot","Entrada da turbina",jet.turbine_limit_k,960.,1520.,10.,"K",0)
					_slider(&"tilt","Inclinação",rad_to_deg(asin(jet.axis.y)),-20.,20.,.5,"°")
					_slider(&"response","Tempo de resposta",jet.response_s,.35,5.,.05,"s",2)
					if b.jets.size()==1: _action(&"factory","Restaurar turbojato")
					hint = "A inclinação positiva aponta a tração para cima. Use E para estabilizar os eixos."
				_action(&"tuning","Voltar à propulsão")
				cursor = clampi(cursor,0,items.size()-1)
				return
			if thermal:
				_slider(&"power","Manete",b.throttle*100.,0.,100.,1.,"%",0)
				_slider(&"mixture","Mistura",b.mixture*100.,0.,100.,1.,"%",0)
				_choose(&"valve","Combustível","Aberto" if b.valve else "Fechado")
				_choose(&"pump","Bomba auxiliar","Ligada" if b.pump else "Desligada")
				_action(&"rupture","Romper linha de combustível" if b.rupture_s<0. else "Reparar e aquecer motor")
				_action(&"cold","Reiniciar com escape frio")
				_action(&"thermal","Voltar à propulsão")
				hint = "O escape precisa estar quente. A linha rompida libera combustível enquanto houver alimentação e pressão."
				cursor = clampi(cursor,0,items.size()-1)
				return
			_choose(&"drive","Instalação",DRIVES[b.drive])
			if b.drive!=Lab.BARE:
				var twin := b.drive == Lab.TWIN_JET
				_choose(&"ignition","Motor esquerdo" if twin else "Motor","Ligado" if b.ignition else "Cortado")
				_slider(&"power","Manete E" if twin else "Manete",b.throttle*100.,0.,100.,1.,"%",0)
				if b.drive == Lab.PISTON:
					_slider(&"mixture","Mistura",b.mixture*100.,0.,100.,1.,"%",0)
				if twin:
					_choose(&"ignition_r","Motor direito","Ligado" if b.ignition_r else "Cortado")
					_slider(&"power_r","Manete D",b.throttle_r*100.,0.,100.,1.,"%",0)
				if not b.jets.is_empty(): _action(&"positioning","Posição dos motores")
				if not twin: _action(&"equilibrate","Estabilizar rotação")
				if b.drive==Lab.PISTON: _action(&"thermal","Ensaio de vazamento")
				_action(&"tuning","Parâmetros do motor")
			hint = "O eixo responde ao torque das pás. O corte permite observar a autorrotação." if b.drive == Lab.PISTON else "Montagem experimental. A balança mantém a massa do corpo de prova e mede a ação de cada propulsor."
			if b.has_motor_fault(): hint = b.motor_status()+". Use Ensaio de vazamento para reparar o conjunto."
		4:
			if b.generic:
				_action(&"trainer","Voltar ao PT-SDV")
				hint = "O recorte estrutural está definido no vão da asa esquerda do PT-SDV."
			else:
				_slider(&"diameter","Diâmetro do furo",b.bore_diameter*100.,0.,50.,1.,"cm",0)
				_slider(&"span","Distância do eixo",-b.bore_center.x,3.82,4.42,.01,"m",2)
				_slider(&"chord","Posição longitudinal",b.bore_center.z,.03,.19,.01,"m",2)
				_action(&"inspect","Inspecionar por cima")
				_action(&"below","Inspecionar por baixo")
				_action(&"compare_hole","Comparar com asa íntegra")
				_action(&"repair","Restaurar asa íntegra")
				hint = "O recorte atravessa as duas chapas. As longarinas limitam o diâmetro. O jato segue a diferença de pressão."
		5:
			if mount:
				_choose(&"units","Unidade",Mount.UNITS[mount.unit])
				_choose(&"upright","Para cima",Mount.AXES[mount.up])
				_choose(&"nose","Frente",Mount.AXES[mount.front])
				_action(&"mount","Montar modelo")
				_action(&"import","Escolher outro arquivo…")
				_action(&"cancel","Cancelar")
				hint = "Indique a unidade e os eixos do arquivo. O túnel usa metros, +Y acima e −Z à frente."
				cursor = clampi(cursor,0,items.size()-1)
				return
			if b.generic and dimensions:
				var small := b.diameter<1.
				for i in 3:
					_slider([&"cg_x",&"cg_y",&"cg_z"][i],"Centro de massa · "+"XYZ"[i],b.cg[i],-b.diameter*.5,b.diameter*.5,.0001 if small else .01,"m",4 if small else 2)
				var size2 := b.diameter*b.diameter
				var fine: bool = b.generic.area<.05
				_slider(&"ref_area","Área de referência",b.ref_area,minf(b.generic.area,.0001*size2),size2*2.,.000001 if fine else .01,"m²",6 if fine else 2)
				_slider(&"ref_length","Comprimento",b.ref_length,b.diameter*.005,b.diameter*2.,.0001 if small else .01,"m",4 if small else 2)
				_action(&"default_dimensions","Restaurar referências")
				_action(&"dimensions","Voltar ao modelo")
				hint = "O centro altera momentos. Área e comprimento definem os coeficientes e o número de Reynolds."
				cursor = clampi(cursor,0,items.size()-1)
				return
			_choose(&"kind","Modelo",["PT-SDV","Paraquedas","Arquivo local","Planador"][kind])
			_action(&"import","Abrir GLB, OBJ ou STL…")
			if b.generic:
				var maximum := clampf(5000.*pow(b.diameter/11.,3.),5000.,1.e6)
				_slider(&"mass","Massa",b.mass,.01,maximum,1. if maximum<10000. else 50.,"kg",2)
				_action(&"dimensions","Centro de massa e referências")
				if kind!=3: _action(&"glider","Montar planador de ensaio")
				_action(&"trainer","Voltar ao PT-SDV")
				if kind==2: _action(&"remount","Escala e orientação…")
				hint = "GLB articulado. Mova as peças em Comandos e confira a resposta por painéis." if not channels.is_empty() else "Estimativa por painéis da malha exposta. Confira as dimensões, a massa e o centro."
				if b.lifting: hint = "Linha sustentadora com a ficha do modelo. Confira a massa e o centro de gravidade."
			else:
				_slider(&"fuel","Combustível",b.fuel_l,0.,Lab.Flight.TANK_L,1.,"L")
				_slider(&"extra","Carga adicional",b.payload_kg,0.,150.,1.,"kg",0)
				_slider(&"arm_x","Carga · lateral",b.payload_arm.x,-.6,.6,.01,"m",2)
				_slider(&"arm_z","Carga · longitudinal",b.payload_arm.z,-1.7,1.7,.01,"m",2)
				_action(&"glider","Montar planador de ensaio")
				hint = "A carga desloca o centro de massa. X positivo aponta para a direita e Z positivo, para a cauda."
		6:
			if probe.name_.is_empty(): probe.place(b)
			_choose(&"station","Posição",probe.name_)
			var limit := b.diameter*.93 if b.generic else 9.
			var precision := 4 if limit<1. else 2
			var step := .0001 if limit<1. else .01
			for i in 3:
				_slider([&"px",&"py",&"pz"][i],"Coordenada "+"XYZ"[i],probe.point[i],-limit,limit,step,"m",precision)
			_choose(&"axis","Perfil",["X · lateral","Y · vertical","Z · longitudinal"][probe.axis])
			_slider(&"width","Extensão",probe.width,b.diameter*.005,b.diameter*1.5,step,"m",precision)
			_action(&"profile","Salvar perfil em CSV")
			hint = "Arraste a mira para medir a velocidade. Os trechos ocultos ficam em branco na curva."
	cursor = clampi(cursor,0,items.size()-1)


func set_value(item: Dictionary, x: float) -> void:
	x = clampf(x,item.low,item.high)
	match item.id:
		&"speed": b.speed = x
		&"azimuth": b.azimuth = deg_to_rad(x)
		&"incidence": b.incidence = deg_to_rad(x)
		&"gust": b.gust = x
		&"period": b.period = x
		&"height": b.height = x
		&"altitude": b.altitude = x
		&"pressure":
			if b.gas_mode in [Lab.ISA,Lab.RT]: b.gas_mode = Lab.PT
			b.pressure = x*100.
		&"rho":
			if b.gas_mode in [Lab.ISA,Lab.PT]: b.gas_mode = Lab.RT
			b.rho = x
		&"temperature":
			if b.gas_mode in [Lab.ISA,Lab.PR]: b.gas_mode = Lab.PT
			b.temperature = x+273.15
		&"gravity": b.gravity = x
		&"aileron": b.aileron = x*.01
		&"elevator": b.elevator = x/(100. if b.generic else 23.)
		&"rudder": b.rudder = x/(100. if b.generic else 22.)
		&"flaps": b.flap_angle = deg_to_rad(x)
		&"power": b.throttle = x*.01
		&"power_r": b.throttle_r = x*.01
		&"mixture": b.mixture = x*.01
		&"rating",&"disk",&"inertia":
			var config := b.f.rotor
			config.configure(x*1000. if item.id==&"rating" else config.rating,
				x if item.id==&"disk" else config.diameter,x if item.id==&"inertia" else config.inertia)
		&"area": b.jets[jet_id].area_m2 = x*.0001
		&"ratio": b.jets[jet_id].pressure_ratio = x
		&"hot": b.jets[jet_id].turbine_limit_k = x
		&"tilt": b.jets[jet_id].aim(deg_to_rad(x),b.jets[jet_id].heading())
		&"jet_yaw": b.jets[jet_id].aim(asin(b.jets[jet_id].axis.y),deg_to_rad(x))
		&"jet_x",&"jet_y",&"jet_z":
			var i := [&"jet_x",&"jet_y",&"jet_z"].find(item.id)
			b.jets[jet_id].offset[i] = x-b.nominal_arm(jet_id)[i]
		&"response": b.jets[jet_id].response_s = x
		&"jet_span":
			b.jet_span = x
			for jet in b.jets: jet.offset.x = 0.
		&"diameter": b.set_hole(x*.01)
		&"span",&"chord":
			if item.id==&"span": b.bore_center.x = -x
			else: b.bore_center.z = x
			b.set_hole(b.bore_diameter)
		&"fuel": b.set_load(x,b.payload_kg,b.payload_arm)
		&"extra": b.set_load(b.fuel_l,x,b.payload_arm)
		&"arm_x",&"arm_z":
			var arm := b.payload_arm
			arm[0 if item.id==&"arm_x" else 2] = x
			b.set_load(b.fuel_l,b.payload_kg,arm)
		&"mass": b.mass = x
		&"ref_area": b.ref_area = x
		&"ref_length": b.ref_length = x
		&"px",&"py",&"pz":
			probe.point[[&"px",&"py",&"pz"].find(item.id)] = x
			probe.name_ = "Livre"
		&"width": probe.width = x
		&"cg_x",&"cg_y",&"cg_z": b.cg[[&"cg_x",&"cg_y",&"cg_z"].find(item.id)] = x
	b.evaluate()
	rebuild()
