# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Reproduz ensaios de balança, leva a mesma condição ao núcleo de voo e
## verifica parcelas, direção das respostas e invariantes geométricos.
const T := preload("res://sim/tunnel.gd")
const Flow := preload("res://sim/flow_field.gd")
const Probe := preload("res://sim/flow_probe.gd")
const Section := preload("res://sim/flow_slice.gd")
const Surface := preload("res://sim/lab_model_surface.gd")
const Scan := preload("res://sim/tunnel_scan.gd")
const Model := preload("res://aircraft/lab_model.gd")
const STEP := 1./120.
var checks := 0
var failures := 0
var max_delta := Vector2.ZERO


func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		if failures<16: printerr("FAIL ",label)
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_ledger()
	_surfaces()
	_air()
	_power()
	_installations()
	_jets()
	_wakes()
	_capsules()
	_piston_map()
	_bay()
	_hole()
	_analysis()
	_other()
	print("TUNNEL checks=%d residual=%.6f N %.6f Nm failures=%d" % [checks,max_delta.x,max_delta.y,failures])
	quit(int(failures!=0))


func _sum(b: T) -> void:
	var force := Vector3.ZERO
	var moment := b.ledger.couple
	for p in b.points:
		force += p.force
		moment += (p.arm-b.cg).cross(p.force)
	var delta := Vector2(force.distance_to(b.force),moment.distance_to(b.moment))
	max_delta = max_delta.max(delta)
	check(delta.x<.08 and delta.y<.1,"parcelas "+str(delta))
	check(b.force.is_finite() and b.moment.is_finite() and b.drag>-.01,"forças físicas")
	check(b.wind.dot(b.lift_dir)<.001 and absf(b.wind.dot(b.side_dir))<.001,"eixos do vento")
	var rebuilt := b.lift_dir*b.lift + b.side_dir*b.side + b.wind_dir*b.drag + b.propulsion
	check(rebuilt.distance_to(b.force)<.2,"decomposição "+str(rebuilt-b.force))


func _ledger() -> void:
	var b := T.new()
	for i in T.PRESETS.size():
		b.preset(i)
		var f := b.f
		_sum(b)
		var force := b.force
		var moment := b.moment
		f._aero.evaluate(f)
		check(f._aero.force == force and f._aero.moment - f.cg_local.cross(force)==moment,"mesma física %d" % i)
		for tick in 240: b.step(STEP)
		check(f.position==Vector3.ZERO and f.velocity==Vector3.ZERO and f.omega==Vector3.ZERO and f.basis==Basis.IDENTITY,"fixação rígida")
		check(is_equal_approx(f.time_s,2.) and f.fuel_l==b.fuel_l,"tempo e massa")
		check(absf(f.rpm-b.f._rpm_target(false))<.1,"regime estacionário %d" % i)
	b.set_load(17.,72.,Vector3(.4,0.,-.6))
	check(b.cg.x>0. and b.mass==b.f.mass,"carga assimétrica")
	for drive in 4:
		b.set_drive(drive)
		for a in [-90.,-55.,-10.,0.,7.,13.,17.,60.,90.]:
			for az in range(-180,181,30):
				b.incidence = deg_to_rad(a)
				b.azimuth = deg_to_rad(az)
				b.equilibrate()
				_sum(b)
			var before := b.force
			b.azimuth = -PI
			b.equilibrate()
			check(b.force.distance_to(before)<.1,"continuidade em 180°")
	b.speed = 0.
	b.equilibrate()
	check(b.force.length()<.01 and b.moment.length()<.01,"sem vento e sem motor")
	var field := Flow.new()
	field.rebuild(b)
	check(field.paths.is_empty(),"vento ausente")


func _surfaces() -> void:
	var b := T.new()
	b.set_drive(T.BARE)
	b.elevator = 0.
	b.evaluate()
	var v := b.moment
	var lift := b.lift
	var drag := b.drag
	b.aileron = .5
	b.evaluate()
	check(b.moment.z<v.z and b.f._aero.left_lift>b.f._aero.right_lift,"aileron positivo rola à direita")
	b.aileron = 0.
	b.elevator = .35
	b.evaluate()
	check(b.moment.x>v.x,"profundor puxa o nariz")
	b.elevator = 0.
	b.rudder = .5
	b.evaluate()
	check(b.moment.y<v.y,"pedal direito")
	b.rudder = 0.
	b.flap_angle = deg_to_rad(20.)
	b.evaluate()
	check(b.lift>lift and b.drag>drag,"flaps")
	b.azimuth = PI*.5
	b.incidence = 0.
	b.evaluate()
	check(b.wind.x<0. and b.force.x<0. and b.drag>0.,"vento pela direita")
	b.azimuth = PI
	b.evaluate()
	check(b.wind.z<0. and b.force.z<0.,"vento pela cauda")
	b.speed = 24.
	b.gust = 20.
	b.period = 2.
	b.elapsed = .50
	b.evaluate()
	check(absf(b.wind.length()-44.)<.01,"pico da rajada")
	b.elapsed = 1.5
	b.evaluate()
	check(absf(b.wind.length()-4.)<.01,"vale da rajada")


func _air() -> void:
	var b := T.new()
	b.set_drive(T.BARE)
	b.altitude = 0.
	b.evaluate()
	check(b.profile().is_empty() and absf(b.rho-1.225)<.0001,"padrão")
	var before := b.force
	var weight := b.weight
	b.gravity *= .5
	b.evaluate()
	check(b.force==before and b.weight==weight*.5,"gravidade separada das forças aerodinâmicas")
	b.gas_mode = T.PT
	b.pressure *= .5
	b.evaluate()
	check(b.force.distance_to(before*.5)<.02 and absf(b.f.rho-b.rho)<1.e-6,"pressão à temperatura fixa")
	b.gas_mode = T.RT
	b.rho = .96
	b.temperature = 320.
	b.evaluate()
	check(absf(b.pressure-.96*320.*T.Air.R)<.01 and b.mach>0. and b.reynolds>1.e6,"densidade e temperatura")
	b.gas_mode = T.PR
	b.pressure = 101325.
	b.rho = 1.225
	b.evaluate()
	check(absf(b.temperature-288.15)<1.e-4,"temperatura calculada")
	for p in [12000.,180000.]:
		for rho in [.113,3.484]:
			b.pressure = p
			b.rho = rho
			b.evaluate()
			check(T.Air.valid(b.profile()) and absf(b.rho*b.temperature*T.Air.R-p)<.01,"envelope de gás ideal")


func _power() -> void:
	var b := T.new()
	b.speed = 0.
	b.throttle = 1.
	b.equilibrate()
	check(b.thrust>1000. and b.induced>1. and b.f.rpm>1600. and b.power_w>30000.,"tração estática")
	var field := Flow.new()
	field.rebuild(b)
	check(field.kinds.has(Flow.WAKE) and not field.kinds.has(Flow.FREE),"esteira sem vento externo")
	b.ignition = false
	for i in 1440: b.step(STEP)
	check(b.f.rpm<1. and b.thrust<.5 and b.f.fuel_flow_lph==0.,"parada física")
	b.speed = 60.
	b.equilibrate()
	check(b.thrust<0. and b.f.rpm>300. and b.f.fuel_flow_lph==0.,"autorrotação")
	b.preset(1)
	b.set_drive(T.TWIN_JET)
	for jet in b.jets:
		check(jet.thrust_n>0. and jet.air_kg_s>0. and jet.exhaust_k>b.temperature,"turbina")
		check(absf(jet.thrust_n-((jet.air_kg_s+jet.fuel_kg_s)*jet.exit_ms-jet.ram_n+jet.pressure_n))<.001,"balanço de quantidade de movimento")
	var n := b.jets[0].thrust_n
	var yaw := b.moment.y
	b.throttle_r = .1
	b.step(STEP)
	check(b.jets[1].thrust_n<n and b.jets[1].thrust_n>n*.8,"inércia do eixo")
	for i in 600: b.step(STEP)
	check(absf(b.jets[0].thrust_n-n)<.01 and b.moment.y<yaw-200.,"guinada assimétrica")
	check(absf(b.moment.y-yaw-b.jet_span*(b.jets[1].thrust_n-n))<.01,"braço dos motores")
	field.rebuild(b)
	check(field.jets.size()==2 and field.kinds.count(Flow.WAKE)==16,"esteiras independentes")
	b.ignition_r = false
	b.equilibrate()
	check(b.jets[1].fuel_kg_s==0. and absf(b.jets[1].thrust_n)<.1,"corte do motor direito")
	b.set_drive(T.SINGLE_JET)
	check(b.jets.size()==1 and b.thrust>0.,"motor único")


func _hole() -> void:
	# A perfuração de 3 cm troca de precisão em Vector4 ao passar do voo ao suporte.
	var source := T.new()
	source.set_hole(.03)
	var copy := T.new()
	check(copy.sample_flight(source.f) and copy.bore_diameter==.03 and copy.f.perforation==source.f.perforation,
		"transferência da abertura mínima do voo")
	check(copy.f.hole_flow_m3s>0. and absf(copy.f.hole_flow_m3s-source.f.hole_flow_m3s)<1.e-5,"vazão da abertura mínima")
	source.set_hole(.029999)
	copy.sample_flight(source.f)
	check(copy.bore_diameter==0. and copy.f.perforation.w==0.,"abaixo do diâmetro mínimo continua íntegra")
	var b := T.new()
	b.preset(5)
	var path := Flow.new()
	var flow := b.f.hole_flow_m3s
	var intact := Vector3.ZERO
	check(flow>.01 and b.f.hole_delta_pa>0. and absf(b.bore_diameter-.50)<.001,"perfuração e fluxo")
	var wounded := b.force
	var roll := b.moment.z
	b.set_hole(.25)
	check(absf(flow/b.f.hole_flow_m3s-4.)<.01,"vazão proporcional à área")
	b.set_hole(0.)
	intact = b.force
	check(b.f.hole_flow_m3s==0. and intact.y>wounded.y and roll>b.moment.z,"perda local e momento")
	b.set_hole(.5)
	check(b.force.distance_to(wounded)<.01,"sem dano cumulativo")
	for lateral in [-.8,0.,.8]:
		b.aileron = lateral
		b.evaluate()
		var stations := b.wing_stations()
		for side in 2:
			var expected := b.f._aero.left_reaction if side==0 else b.f._aero.right_reaction
			var force := Vector3.ZERO
			var roll_n_m := 0.
			for i in 5:
				var v := stations[i+5*side]
				force += v
				roll_n_m += (T.Beam.ROOT_X+T.Beam.SPACING*i)*v.y
			var lost := b.f._structure.left.hole_force.y if side==0 else 0.
			var first := T.Aero.SEMI_ARM*(expected.y-lost)+lost*absf(b.bore_center.x)
			check(expected.distance_to(force)<.01 and absf(first-roll_n_m)<.01,"sustentação e braço por estação")
	b.aileron = 0.
	for sign_ in [1.,-1.]:
		b.incidence = deg_to_rad(9.*sign_)
		b.equilibrate()
		path.rebuild(b)
		check(b.f.hole_delta_pa*sign_>0. and path.bore_velocity.y*sign_>0.,"sentido da vazão")
		check(path.velocity(b.bore_center).distance_to(path.bore_velocity)<.01,"velocidade no centro")
		check(absf(path.bore_velocity.length()*.25*PI*b.bore_diameter*b.bore_diameter-b.f.hole_flow_m3s)<1.e-4,"continuidade da vazão")
		var crossings := 0
		for i in path.paths.size():
			if path.kinds[i]!=Flow.LEAK: continue
			var line := path.paths[i]
			var bottom := false
			var top := false
			for p in line:
				if Vector2(p.x-b.bore_center.x,p.z-b.bore_center.z).length()>=b.bore_diameter*.5: continue
				var y: float = (p.y-b.bore_center.y)*sign_
				if y<-.10: bottom = true
				if y>.10 and bottom: top = true
			if top: crossings += 1
		check(crossings==7,"linhas atravessam as duas chapas, total %d" % crossings)
	b.speed = 0.
	b.equilibrate()
	check(b.f.hole_flow_m3s==0. and b.f.hole_delta_pa==0.,"sem vazão residual")
	b.bore_center.x = -100.
	b.bore_center.z = 22.
	b.set_hole(1.)
	check(b.bore_center.x>=-4.421 and b.bore_diameter<=2.*T.Bore.radius_limit(b.bore_center)+1.e-5,"limites da estrutura")


func _bay() -> void:
	var b := T.new()
	b.service(true)
	b.rupture_line()
	for i in 480: b.step(STEP)
	check(b.f.exhaust_k<b.f.EngineBay.HOT_K and b.f.line_flow_lps>0. and b.f.fire==0.,"ruptura a frio")
	b.service()
	b.rupture_line()
	for i in 120: b.step(STEP)
	check(b.flame_s>b.rupture_s and b.f.fire>0. and b.f.line_flow_lps>0.,"ruptura a quente")
	b.set_load(80.,115.,Vector3(.6,0.,1.7))
	check(b.payload_kg==115. and b.f.fire>0. and b.f.line_source==&"bench","carga não reinicia motor")
	b.valve = false
	for i in 480: b.step(STEP)
	check(b.f.fire==0. and b.f.line_flow_lps==0. and b.extinguished_s>b.flame_s,"extinção na bancada")
	b.service()
	b.rupture_line()
	for i in 50*120: b.step(STEP)
	check(b.interlock and not b.valve and not b.ignition and not b.f.detached.engine and b.f.fire==0.,"intertravamento de ensaio")
	b.service()
	check(b.rupture_s<0. and b.f.fire==0. and b.f.line_source==&"" and b.f.damage.engine==0. and b.valve,"troca do motor")


func _installations() -> void:
	var b := T.new()
	var m := b.f.rotor
	var prop := T.Propeller
	var nominal := m.rating
	var speed := 35.
	var a := prop.loads(speed,0.,1.225,m)
	m.configure(nominal,2.12,2.)
	var c := prop.loads(speed,0.,1.225,m)
	check(absf(c.x/a.x-pow(2.12/prop.DIAMETER,4.))<1.e-5 and absf(c.y/a.y-pow(2.12/prop.DIAMETER,5.))<1.e-5,"semelhança de hélices")
	b.speed = 0.
	b.throttle = 1.
	b.equilibrate()
	var full := b.thrust
	m.configure(nominal*.6,m.diameter,.85)
	b.equilibrate()
	check(b.thrust>0. and b.thrust<full and b.power_w<nominal*.6,"potência nominal")
	var delta := 0.
	for inertia in [.85,1.7]:
		m.configure(nominal,1.94,inertia)
		b.throttle = 1.
		b.equilibrate()
		b.throttle = .2
		var rpm := b.f.rpm
		b.step(STEP)
		if delta==0.: delta = rpm-b.f.rpm
		else: check(is_equal_approx(delta,2.*(rpm-b.f.rpm)),"inércia de eixo")
	b.preset(1)
	var scan := Scan.new()
	scan.begin(b)
	check(scan.probe.f.rotor.diameter==m.diameter and scan.probe.f.rotor.inertia==m.inertia,"instalação da varredura")
	b.set_drive(T.TWIN_JET)
	var left := b.jets[0]
	var right := b.jets[1]
	var reference := left.thrust_n
	left.area_m2 *= 1.5
	b.evaluate()
	check(absf(left.thrust_n/reference-1.5)<.0001 and right.thrust_n==reference,"área de saída por eixo")
	left.axis = Vector3.FORWARD.rotated(Vector3.RIGHT,deg_to_rad(15.))
	left.pressure_ratio = 5.3
	left.turbine_limit_k = 1260.
	left.response_s = 2.5
	b.evaluate()
	_sum(b)
	check(b.propulsion.y>0. and right.axis.y==0. and right.response_s!=left.response_s,"vetoração e independência")
	var torque_before := b.moment
	var force_before := b.force
	var displacement := Vector3(-.4,.57,-.6)
	left.offset = displacement
	b.evaluate()
	check(b.force==force_before and (b.moment-torque_before).distance_to(displacement.cross(left.reaction))<.002,"momento com deslocamento do jato")
	left.aim(.12,-.36)
	b.evaluate()
	check(is_equal_approx(left.heading(),-.36) and b.propulsion.x<0. and absf(left.axis.length()-1.)<1.e-6,"empuxo lateral")
	_sum(b)
	b.preset(0)
	scan.begin(b)
	scan.advance()
	check(scan.probe.jets[0].arm==left.arm and scan.probe.jets[0].heading()==left.heading(),"varredura preserva os pontos de fixação")
	check(scan.probe.jets[0].axis==left.axis and scan.probe.jets[0].turbine_limit_k==1260. and scan.probe.jets[1].axis.y==0.,"preserva instalação na polar")
	for ratio in [1.8,4.6,10.]:
		for limit in [960.,1190.,1520.]:
			for temp in [180.,288.15,370.]:
				for p in [12000.,101325.,180000.]:
					for s in [0.,.4,.7,1.]:
						var jet := T.Jet.new()
						jet.pressure_ratio = ratio
						jet.turbine_limit_k = limit
						jet.spool = s
						var thrust := jet.evaluate(Vector3.FORWARD*50.,p,temp)
						check(thrust.is_finite() and jet.exit_pa>=p and jet.air_kg_s>=0. and jet.fuel_kg_s>=0.,"mapa termodinâmico")


func _wakes() -> void:
	var b := T.new()
	b.speed = 0.
	b.incidence = 0.
	b.altitude = 0.
	b.throttle = 1.
	b.throttle_r = 1.
	b.equilibrate()
	var field := Flow.new()
	field.configure(b)
	# Anéis de igual área. Somente a componente normal atravessa o disco.
	var mean := 0.
	var hub := Vector3(0.,0.,-2.3)
	for i in 1000:
		var r := .5*b.f.rotor.diameter*sqrt((i+.5)/1000.)
		mean += field.velocity(hub+Vector3.RIGHT*r).z/1000.
	var disk := b.rho*.25*PI*b.f.rotor.diameter*b.f.rotor.diameter*mean*b.induced
	check(absf(disk/b.thrust-1.)<.02,"tração pela vazão no disco")
	check(field.velocity(hub+Vector3.RIGHT*.7).y<0.,"ar gira no sentido das pás")
	var skin: Surface
	if "--jet-skin" in OS.get_cmdline_user_args():
		# O ensaio numérico padrão também funciona sem importação do GLB.
		var plane: Node3D = load("res://aircraft/trainer.gd").new()
		var body: RefCounted = load("res://aircraft/lab_skin.gd").new()
		root.add_child(plane)
		plane.sync(b.f,STEP,false)
		body.extract(plane)
		skin = body.assemble(body.poses(plane))
		plane.free()
	var probe := Probe.new()
	var max_flux_error := 0.
	var initial_mass := b.mass
	for drive in [T.SINGLE_JET,T.TWIN_JET]:
		b.set_drive(drive)
		if skin:
			for j in b.jets: _clearance(skin,j)
		for angle in [-1.,0.,90.,180.]:
			b.speed = 0. if angle<0. else 60.
			b.azimuth = deg_to_rad(maxf(angle,0.))
			b.equilibrate()
			_sum(b)
			field.configure(b)
			field.guide = skin
			field.generate(false)
			check(field.kinds.count(Flow.WAKE)==8*b.jets.size(),"oito linhas por bocal")
			for i in b.jets.size():
				var j := b.jets[i]
				var expected := -j.axis*j.exit_ms
				probe.place(b,i-b.jets.size())
				probe.sample(b,skin)
				check(probe.visible[Probe.HALF] and probe.velocity.distance_to(expected)<.002,"sonda livre no núcleo do jato")
				check(field.velocity(j.outlet()).distance_to(expected)<.002,"escape axial com vento oblíquo")
				var wake := 0
				for n in field.paths.size():
					if field.kinds[n]!=Flow.WAKE: continue
					var line := field.paths[n]
					var first := Vector3(line[0].x,line[0].y,line[0].z)
					if first.distance_to(j.outlet())>j.nozzle_radius(): continue
					check(line.size()>=4 and absf(line[0].w-j.exit_ms)<.002,"linha sai pela boca do motor")
					wake += 1
				check(wake==8,"distribuição por motor")
				if angle>=0.: continue
				check(b.mass==initial_mass,"massa fixa da bancada")
				if drive==T.SINGLE_JET:
					check(b.moment.distance_to((j.arm-b.cg).cross(j.reaction))<.01,"momento real do suporte ventral")
					for z in [0.,.3,.5,1.,2.,5.]:
						var error := _jet_flux(field,j,z)
						check(error<.001,"fluxo de momento axial "+str(z))
						max_flux_error = maxf(max_flux_error,error)
		for j in b.jets: j.aim(.15,-.21)
		b.equilibrate()
		probe.place(b,-1)
		probe.sample(b,skin)
		var last := b.jets[-1]
		check(probe.visible[Probe.HALF] and probe.velocity.distance_to(-last.axis*last.exit_ms)<.002,"bocal inclinado")
		b.ignition = false
		b.ignition_r = false
		b.equilibrate()
		field.configure(b)
		check(field.jets.is_empty(),"corte suprime a esteira dos jatos")
		b.ignition = true
		b.ignition_r = true
	print("WAKE disk_ms=%.4f jet_max_relative_error=%.8f skin=%s" % [mean,max_flux_error,skin!=null])


func _jet_flux(field: Flow,j: T.Jet,z: float) -> float:
	# Jato isolado em repouso. Integrar a densidade local da mistura
	# e comparar com o empuxo bruto, antes de pressão e admissão.
	var radius := j.nozzle_radius()+.3*z
	var gross := 0.
	for i in 800:
		var r := radius*sqrt((i+.5)/800.)
		var point := j.outlet()+Vector3(r,0.,z)
		var v := field.velocity(point)
		gross += v.z*v.z*field.density(point)*PI*radius*radius/800.
	return absf(gross/j.gross_n-1.)


func _capsules() -> void:
	var b := T.new()
	b.incidence = 0.
	b.altitude = 0.
	b.throttle = 1.
	b.throttle_r = 1.
	b.set_drive(T.TWIN_JET)
	var probe := Probe.new()
	var cut := Section.new()
	var worst := 0.
	# Na grade nominal alinhada, a entrada cobre 325 células e a saída, 37.
	for area in [.003,.008,.018]:
		b.jets[0].area_m2 = area
		for heading in [-1.,0.,90.,180.]:
			b.speed = 0. if heading<0. else 60.
			b.azimuth = deg_to_rad(maxf(0.,heading))
			b.equilibrate()
			for station in range(-4,0):
				probe.place(b,station)
				probe.sample(b)
				var field := probe.field
				var j := b.jets[wrapi(station,0,2)]
				var pod := field.pods[wrapi(station,0,2)]
				var entry := station< -2
				var speed := pod.inlet_speed if entry else pod.speed
				var density := b.rho if entry else pod.exit_rho
				var normal := pod.axis
				var r := pod.inlet_radius if entry else pod.radius
				var target := pod.air_kg_s if entry else pod.out_kg_s
				check(probe.name_.begins_with("Admissão" if entry else "Jato"),"ordem das estações de motor")
				check(probe.velocity.distance_to(normal*speed)<.001 and absf(probe.density_at(Probe.HALF)-density)<1.e-6,"estado local na boca")
				check(absf(probe.pressure-.5*density*speed*speed)<.03,"pressão dinâmica com densidade local")
				cut.begin(b,probe.point,probe.width,1)
				cut.advance(Section.W)
				check(cut.quantity(cut.index(Section.MID),2)==probe.pressure,"mesma pressão em corte e sonda")
				var mass := 0.
				var count := 0
				var cells := ceili(r/cut.step)
				for x in range(-cells,cells+1):
					for y in range(-cells,cells+1):
						if Vector2(x,y).length()*cut.step>=r: continue
						var k := cut.index(Section.MID+Vector2i(x,y))
						if not cut.mask[k]: continue
						count += 1
						mass += cut.density_at(k)*cut.flow[k].dot(normal)*cut.step*cut.step
				var error := absf(mass/target-1.)
				worst = maxf(worst,error)
				check(count==(325 if entry else 37) and error<.00001,"integral da vazão em cada abertura")
				check(pod.crosses(j.inlet(),j.outlet()) and not pod.crosses(j.outlet(),j.outlet()-j.axis),"colisão longitudinal")
				check(pod.inside(j.arm) and pod.crosses(j.arm-Vector3.RIGHT,j.arm+Vector3.RIGHT),"colisão transversal")
				check(not pod.inside(j.inlet()) and not pod.inside(j.outlet()),"plano de medição visível")
				if entry: continue
				var near := field.density(j.outlet()+normal*.8)
				var far := field.density(j.outlet()+normal*8.)
				check(near>=pod.exit_rho and far>=near and far<=b.rho,"mistura do escape")
	b.ignition = false
	b.ignition_r = false
	b.speed = 60.
	b.azimuth = 0.
	b.equilibrate()
	probe.place(b,-1)
	probe.sample(b)
	var pod := probe.field.pods[-1]
	check(pod.active and not pod.lit and pod.out_kg_s==pod.air_kg_s and probe.field.jets.is_empty(),"ar frio sem combustível")
	check(absf(probe.speed-b.speed)<.001 and absf(probe.pressure-b.dynamic_pa)<.01,"passagem de ar ao vento")
	probe.point = pod.center
	probe.sample(b)
	cut.begin(b,probe.point,probe.width,0)
	cut.advance(Section.W)
	check(not probe.visible[Probe.HALF] and not cut.mask[cut.index(Section.MID)],"interior da cápsula fria oculto")
	b.set_drive(T.BARE)
	probe.sample(b)
	cut.begin(b,probe.point,probe.width,0)
	check(probe.density.is_empty() and cut.density.is_empty() and probe.density_at(0)==b.rho and cut.density_at(0)==b.rho,"sem memória da cápsula")
	print("POD mass_sections=48 max_relative_error=%.9f" % worst)


func _clearance(skin: Surface,j: T.Jet) -> void:
	# Envoltória da cápsula em posição inicial, sem o tirante que a fixa.
	var collisions := 0
	for i in 120:
		var z := lerpf(-.545,j.EXIT_Z,i/119.)
		var radius := .255 if z<.49 else lerpf(.23,.11,(z-.49)/.29)
		var center := j.arm+Vector3.BACK*z
		var mask := skin.occlusion(center,Vector3.UP,Vector4.ZERO)
		if Surface.masked(mask,0.): collisions += 1
		for k in 24:
			var tip := center+Vector3.UP.rotated(Vector3.BACK,k*TAU/24.)*radius
			if not skin.first_hit(center,tip).is_empty(): collisions += 1
	check(collisions==0,"casco da cápsula livre da célula")
	for k in 9:
		var r := Vector3.ZERO if k==8 else Vector3.RIGHT.rotated(Vector3.BACK,k*TAU/8.)*sqrt(.018/PI)
		var point := j.outlet()+r
		check(skin.first_hit(point,point+Vector3.BACK*7.).is_empty(),"caminho livre para o escape")


func _jet_balance(j: T.Jet,v: Vector3,p: float,t: float) -> void:
	var force := j.evaluate(v,p,t)
	var flux := j.air_kg_s+j.fuel_kg_s
	var expected := j.axis*(flux*j.exit_ms+j.area_m2*(j.exit_pa-p))-v*j.air_kg_s
	check(force.distance_to(expected)<.004 and absf(force.dot(j.axis)-j.thrust_n)<.004,"reação vetorial da admissão")
	var mach := j.exit_ms/T.Air.sound_speed(j.exhaust_k)
	check((absf(mach-1.)<1.e-6 and j.exit_pa>=p) if j.choked else (mach<1. and j.exit_pa==p),"regime do bocal")
	# Balanço global de entalpia. A expansão já inclui o trabalho de pressão.
	var h := j.CP*t+.5*v.length_squared()
	var ratio := 1.+(j.pressure_ratio-1.)*j.spool*j.spool
	var compressor := j.air_kg_s*h*(pow(ratio,j.EXPONENT)-1.)/.78
	var input := j.air_kg_s*h+.97*j.LHV*j.fuel_kg_s
	var output := flux*(j.CP*j.exhaust_k+.5*j.exit_ms*j.exit_ms)+compressor*(1./.98-1.)
	check(absf(input-output)<1.e-5,"balanço de energia do jato")


func _jets() -> void:
	var j := T.Jet.new()
	j.target = 1.
	j.equilibrate()
	for p in [12000.,T.Air.P0,180000.]:
		for t in [180.,T.Air.T0,370.]:
			for v in [Vector3.ZERO,Vector3.FORWARD*100.,Vector3.RIGHT*60.,Vector3.BACK*60.]:
				_jet_balance(j,v,p,t)
	j.evaluate(Vector3.RIGHT*60.,T.Air.P0,T.Air.T0)
	check(j.reaction.x < -90. and absf(j.ram_n)<.001,"força lateral do ar captado")
	j.evaluate(Vector3.BACK*60.,T.Air.P0,T.Air.T0)
	check(j.ram_n < -90. and j.thrust_n>j.gross_n+j.pressure_n,"admissão assinada com vento de cauda")
	j.evaluate(Vector3.ZERO,12000.,180.)
	var thin := j.thrust_n
	check(j.spool==1. and thin>200. and j.choked and j.pressure_n>0.,"alta rotação com baixa pressão")
	j.evaluate(Vector3.ZERO,180000.,180.)
	check(absf(j.thrust_n/thin-15.)<1.e-6,"vazão e força proporcionais à pressão")
	j.pressure_ratio = 10.
	j.turbine_limit_k = 960.
	j.evaluate(Vector3.ZERO,T.Air.P0,370.)
	check(j.air_kg_s==0. and j.fuel_kg_s==0. and j.thrust_n==0.,"sem pressão disponível para o bocal")
	for response in [.35,1.3,5.]:
		j = T.Jet.new()
		j.target = 1.
		j.response_s = response
		j.equilibrate()
		j.evaluate(Vector3.ZERO,T.Air.P0,T.Air.T0)
		var full := j.thrust_n
		var peak := 0.
		var mass := 0.
		j.running = false
		for i in 24:
			var last := j.thrust_n
			j.advance(STEP)
			_jet_balance(j,Vector3.ZERO,T.Air.P0,T.Air.T0)
			mass += j.fuel_kg_s*STEP
			peak = maxf(peak,absf(last-j.thrust_n))
		check(peak<.2*full and mass>.001 and mass<.003,"curso da válvula e combustível durante o corte")
		check(j.spool>0. and j.fuel_valve==0. and j.thrust_n==0. and j.fuel_kg_s==0.,"eixo em desaceleração sem queima")
		j.equilibrate()
		j.running = true
		for i in ceili(3.*response/STEP): j.advance(STEP)
		_jet_balance(j,Vector3.ZERO,T.Air.P0,T.Air.T0)
		check(j.fuel_valve==1. and j.thrust_n>full*.85 and j.thrust_n<full,"partida com resposta de cada eixo")


func _piston_map() -> void:
	var b := T.new()
	b.gas_mode = T.PT
	b.incidence = 0.
	var count := 0
	var peak := 0.
	var residual := 0.
	var maximum := 0.
	var limit := 0
	for p in [12000.,60000.,101325.,180000.]:
		for k in [180.,288.15,370.]:
			b.pressure = p
			b.temperature = k
			for watts in [60000.,134226.,180000.]:
				for dia in [1.68,1.9304,2.12]:
					b.f.rotor.configure(watts,dia,1.45)
					for u in range(-100,101,5):
						b.azimuth = PI if u<0 else 0.
						b.speed = absf(u)
						for th in [0.,.03,.10,.25,.5,.75,1.]:
							b.throttle = th
							b.equilibrate()
							var f := b.f
							var chemical := f.fuel_flow_lph*.72*43.e6/3600.
							if f.rpm>1.:
								residual = maxf(residual,absf(f._aero.shaft_torque-f._aero.blade_torque))
							if f.rpm>4199.: limit += 1
							maximum = maxf(maximum,f.rpm)
							peak = maxf(peak,b.power_w/maxf(.001,chemical))
							count += 1
							if not is_finite(b.power_w) or not is_finite(f.rpm) or not b.propulsion.is_finite():
								check(false,"valor não finito no mapa do pistão")
								return
	check(count==30996 and limit==0,"eixo não saturou")
	check(residual<.01,"torque do eixo fecha sem limitador")
	check(peak>.30 and peak<=.360001,"limite de trabalho por energia do combustível")
	print("PISTON_MAP samples=%d capped=%d max_rpm=%.2f max_eta=%.6f torque_residual_nm=%.7f" % [count,limit,maximum,peak,residual])


func _analysis() -> void:
	var b := T.new()
	var scan := Scan.new()
	for speed in [42.,50.,54.,58.,60.]:
		b.speed = speed
		check(scan.trim(b) and absf(b.balance)<.2 and absf(b.force.z)<.2 and absf(b.moment.x)<.2,"equilíbrio a "+str(speed))
	b.speed = 12.
	b.evaluate()
	var before := b.snapshot()
	check(not scan.trim(b) and b.snapshot()==before,"sem solução mantém ensaio")
	b.preset(5)
	b.gust = 7.
	for i in 100: b.step(STEP)
	before = b.snapshot()
	scan.begin(b)
	while not scan.advance(24): pass
	check(scan.samples.size()==81 and scan.best>=0 and scan.samples[0].cl<0.,"varredura")
	check(b.snapshot()==before and absf(scan.samples[-1].speed-b.wind.length())<.001,"varredura congela rajadas e não desloca o ponto")
	check(scan.samples[50].cl>scan.samples[-1].cl,"estol")


func _other() -> void:
	var b := T.new()
	var model := Model.new()
	model.make_canopy()
	b.mount(model.solver,model.mass_kg,model.cg_local,model.diameter)
	b.speed = 6.1
	b.incidence = PI*.5
	b.altitude = 0.
	b.equilibrate()
	_sum(b)
	check(b.drive==T.BARE and absf(b.balance)<3. and b.drag>875. and absf(b.lift)<2.,"equilíbrio vertical do paraquedas")
	var before := b.snapshot()
	var scan := Scan.new()
	scan.begin(b)
	while not scan.advance(8): pass
	check(b.snapshot()==before and scan.samples.size()==61,"ensaio independente de malha")
	b.set_drive(T.TWIN_JET)
	_sum(b)
	b.mount()
	check(not b.generic and b.drive==T.PISTON and b.f.position==Vector3.ZERO,"voltar à aeronave")
	model.free()
