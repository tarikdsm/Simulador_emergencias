# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Balança de seis componentes com montagem rígida, independente de cena.
## Vento no corpo (para onde o ar vai), forças em N, momentos no CG em N m.
const Flight := preload("res://sim/flight.gd")
const Aero := preload("res://sim/aero.gd")
const Air := preload("res://sim/atmosphere.gd")
const Jet := preload("res://sim/turbojet.gd")
const Propeller := preload("res://sim/propeller.gd")
const Wake := preload("res://sim/prop_wake.gd")
const Bore := preload("res://sim/perforation.gd")
const Beam := preload("res://sim/structure.gd")
const Lifting := preload("res://sim/lifting_line.gd")
const MOTOR_FAULTS := [&"engine",&"partial",&"pump",&"alternator"]
const MOTOR_FIELDS := ["engine_running","power","rpm","prop_angle","fuel_flow_lph","exhaust_k",
	"ignition","fuel","pump","mixture","throttle","battery","volts","_starter_s","_start_air_s",
	"_power_rate","ignition_s","film_kg","line_flow_lps","fire"]
const PISTON := 0
const SINGLE_JET := 1
const TWIN_JET := 2
const BARE := 3
const ISA := 0
const PT := 1
const RT := 2
const PR := 3
const PRESETS := ["Decolagem","Cruzeiro","Pouso","Estol","Vento cruzado","Asa perfurada"]
const SETUPS := [
	# Velocidade relativa em m/s, elevação do fluxo, origem lateral, altitude,
	# distância do solo, manete, flaps, profundor.
	[31., 9., 0., 750., 1.8, 1., 10., .16],
	[54., 1.56991, 0., 1500., 800., .58072, 0., .003799],
	[32., 4., 0., 780., 4., .14, 30., .16],
	[27., 18., 0., 1200., 450., .25, 0., .68],
	[34., 6., 14., 760., 10., .26, 20., .12],
	[42., 6., 0., 1150., 400., .52, 0., .11]
]


class Chamber:
	var air := Vector3.ZERO
	var floor_height := -800.0

	func wind(_point: Vector3) -> Vector3: return air
	func ground(_x: float,_z: float) -> float: return floor_height
	func surface(_x: float,_z: float) -> StringName: return &"paved"
	func may_hit(_a: Vector3,_b: Vector3,_r: float) -> bool: return false
	func sweep(_a: Vector3,_b: Vector3,_r: float) -> Dictionary: return {}


var chamber := Chamber.new()
var f := Flight.new(chamber)
var ledger := Aero.Balance.new()
var jets: Array[Jet] = []
var points: Array[Dictionary] = []
var generic: RefCounted
var lifting: Lifting
var diameter := Aero.SPAN
var ref_area := Aero.S
var ref_length := Aero.CHORD
var mass := 0.0
var cg := Vector3.ZERO
var fuel_l := Flight.TANK_L
var payload_kg := 0.0
var payload_arm := Vector3.ZERO
var speed := 54.0
var incidence := 0.0
var azimuth := 0.0
var height := 800.0
var altitude := 1500.0
var gas_mode := ISA
var gravity := Air.G
var pressure := Air.P0
var temperature := Air.T0
var rho := Air.RHO0
var gust := 0.0
var period := 4.0
var elapsed := 0.0
var elevator := 0.0
var aileron := 0.0
var rudder := 0.0
var flap_angle := 0.0
var drive := PISTON
var throttle := 0.66
var throttle_r := 0.66
var ignition := true
var ignition_r := true
var mixture := 1.0
var valve := true
var pump := false
var rupture_s := -1.
var flame_s := -1.
var extinguished_s := -1.
var interlock := false
# O relógio da série começa em zero. A fase de uma falha intermitente
# parte do instante do voo. Não atribuir uma data inventada à ruptura.
var motor_origin_s := -1.
var carried_line := false
var motor_faults: int:
	get: return _faults(f)
	set(value):
		for i in MOTOR_FAULTS.size():
			if value & (1<<i): f.failures[MOTOR_FAULTS[i]] = true
			else: f.failures.erase(MOTOR_FAULTS[i])
var prop_damage: float:
	get: return f.damage.prop
	set(value): f.damage.prop = value
var jet_span := 1.95
var bore_diameter := 0.0
var bore_center := Bore.CENTER
var wind := Vector3.ZERO
var wind_dir := Vector3.BACK
var force := Vector3.ZERO
var moment := Vector3.ZERO
var propulsion := Vector3.ZERO
var weight := Vector3.ZERO
var aero_force := Vector3.ZERO
var lift_dir := Vector3.UP
var side_dir := Vector3.RIGHT
var lift := 0.0
var drag := 0.0
var side := 0.0
var thrust := 0.0
var dynamic_pa := 0.0
var mach := 0.0
var reynolds := 0.0
var cl := 0.0
var cd := 0.0
var cm := 0.0
var balance := 0.0
var power_w := 0.0
var induced := 0.0
var _motor_command := {}


func _init() -> void:
	preset(1)


static func _faults(source: Flight) -> int:
	var result := 0
	for i in MOTOR_FAULTS.size():
		if source.failures.has(MOTOR_FAULTS[i]): result |= 1<<i
	return result


func has_motor_fault() -> bool:
	return motor_faults!=0 or f.damage.engine>0. or prop_damage>0.


func motor_status() -> String:
	if f.failures.has(&"engine") or f.damage.engine>=.64: return "Motor inoperante"
	if prop_damage>=.64: return "Hélice inoperante"
	if f.failures.has(&"pump"): return "Falha da bomba mecânica"
	if f.failures.has(&"partial"): return "Potência irregular"
	if f.failures.has(&"alternator"): return "Falha do alternador"
	if f.damage.engine>0. or prop_damage>0.: return "Avaria no propulsor"
	return ""


func sample_flight(source: Flight) -> bool:
	# Instante da caixa-preta, agora em suporte estático e nivelado.
	# Copiar dados escalares, sem compartilhar estados mutáveis com o voo.
	# A célula é de referência, com o furo e o estado do propulsor.
	mount()
	return follow_flight(source)


## Sequência exclusiva de uma gravação na bancada da caixa-preta.
## Entre amostras não há alterações manuais. Recalcular a balança uma
## vez, reconstruindo a chapa e a instalação só se houver mudança.
func follow_flight(source: Flight) -> bool:
	var rel := source.air_local
	var horizontal := Vector2(rel.x,rel.z).length()
	var absent: bool = source.detached.engine or source.detached.prop
	if drive==BARE and not absent: mount()
	f.time_s = 0.
	speed = rel.length()
	incidence = atan2(-rel.y,horizontal) if speed>.0001 else 0.
	azimuth = atan2(rel.x,-rel.z) if horizontal>.0001 else 0.
	altitude = source.elevation+source.position.y
	height = clampf(source.agl_m,1.25,1000.)
	gravity = source.gravity
	gas_mode = ISA if source.air_profile.is_empty() else PT
	pressure = source._pressure()
	temperature = source.air_temperature()
	aileron = source.aileron
	elevator = source.elevator
	rudder = source.rudder
	flap_angle = deg_to_rad(source.flaps)
	throttle = source.throttle
	mixture = source.mixture
	ignition = source.ignition
	valve = source.fuel
	pump = source.pump
	_load_state(source.fuel_l,source.payload_kg,source.payload_arm)
	var opening := source.perforation
	if opening.w>0. and f.perforation!=opening:
		bore_center = Vector3(opening.x,opening.y,opening.z)
		# Vector4 armazena o raio mínimo de 15 mm como 0,01499999966.
		var smallest := Vector4(0.,0.,0.,Bore.MIN_RADIUS).w
		var radius := Bore.MIN_RADIUS if opening.w==smallest else opening.w
		set_hole(2.*radius)
	elif opening.w<=0. and bore_diameter>0.:
		bore_center = Bore.CENTER
		set_hole(0.)
	if absent:
		if drive!=BARE:
			# Desconsiderar os estados remanescentes do motor do voo.
			f.rotor = Propeller.Mount.new()
			f.battery = 1.
			f.volts = 28.
			f.prop_angle = 0.
			set_drive(BARE)
		else:
			f.throttle = throttle
			f.fuel = valve
			f.pump = pump
			f.ignition = ignition
			f.mixture = mixture
			equilibrate()
	else:
		f.failures.clear()
		f.line_source = &""
		carried_line = false
		rupture_s = -1.
		flame_s = -1.
		motor_origin_s = source.time_s
		f.time_s = motor_origin_s
		f.rotor.configure(source.rotor.rating,source.rotor.diameter,source.rotor.inertia)
		for key in MOTOR_FIELDS: f.set(key,source.get(key))
		motor_faults = _faults(source)
		f.damage.engine = source.damage.engine
		prop_damage = source.damage.prop
		if source.line_source!=&"":
			carried_line = true
			rupture_s = 0.
			f.line_source = &"flight"
			f.failures[&"fuel_line"] = true
			if source.fire>0.:
				flame_s = 0.
				f.failures[&"fire"] = true
	evaluate()
	return absf(source.rho-rho)<=.0001


func preset(index: int) -> void:
	var data: Array = SETUPS[clampi(index,0,SETUPS.size()-1)]
	speed = data[0]
	incidence = deg_to_rad(data[1])
	azimuth = deg_to_rad(data[2])
	altitude = data[3]
	height = data[4]
	throttle = data[5]
	throttle_r = throttle
	flap_angle = deg_to_rad(data[6])
	elevator = data[7]
	rudder = 0.
	aileron = 0.
	gravity = Air.G
	gas_mode = ISA
	gust = 0.
	period = 4.
	elapsed = 0.
	ignition = true
	ignition_r = true
	mixture = 1.
	valve = true
	pump = false
	bore_center = Bore.CENTER
	_configure_mount()
	set_hole(0.50 if index == 5 and not generic else 0.)
	set_drive(drive)
	equilibrate()


func _configure_mount() -> void:
	chamber.floor_height = -height
	f.configure_air({})
	f.elevation = altitude
	f.set_payload(payload_kg,payload_arm)
	f.reset(Vector3.ZERO,85.,0.,0.,0,fuel_l)
	f.position = Vector3.ZERO
	f.velocity = Vector3.ZERO
	f.basis = Basis.IDENTITY
	f.omega = Vector3.ZERO
	f.on_ground = false
	f.time_s = elapsed
	if not generic:
		mass = f.mass
		cg = f.cg_local


func set_load(fuel: float, kg: float, arm: Vector3) -> void:
	if not generic and _load_state(fuel,kg,arm): evaluate()


func _load_state(fuel: float, kg: float, arm: Vector3) -> bool:
	if not f.set_payload(kg,arm): return false
	fuel_l = clampf(fuel,0.,Flight.TANK_L)
	payload_kg = kg
	payload_arm = arm
	f._intact_payload()
	f.fuel_l = fuel_l
	f._mass_properties()
	mass = f.mass
	cg = f.cg_local
	return true


func mount(solver: RefCounted = null, kg := 0., centre := Vector3.ZERO, size := Aero.SPAN,
		line: Lifting = null) -> void:
	generic = solver
	lifting = line if solver else null
	f.rotor = Propeller.Mount.new()
	jets.clear()
	if solver:
		diameter = maxf(.01,size)
		ref_area = lifting.area if lifting else maxf(1.e-6,solver.area)
		ref_length = lifting.chord if lifting else diameter
		mass = maxf(.01,kg)
		cg = centre
		drive = BARE
		jet_span = diameter * .2
	else:
		diameter = Aero.SPAN
		ref_area = Aero.S
		ref_length = Aero.CHORD
		drive = PISTON
		jet_span = 1.95
	preset(1)


func set_hole(d: float) -> void:
	# Amostra pré-perfurada sem impulso de uma pedra nem enfraquecimento
	# cumulativo ao arrastar o controle. Respeitar as duas longarinas.
	var delta := (bore_center-Bore.CENTER).clamp(-Bore.TOLERANCE,Bore.TOLERANCE)
	bore_center = Bore.CENTER + Vector3(delta.x,delta.x * -.029,delta.z)
	var radius := 0.0 if generic or d < 2.*Bore.MIN_RADIUS else minf(.5*d,Bore.radius_limit(bore_center))
	bore_diameter = radius*2.
	f._structure.reset(Flight.Contacts.GEAR)
	f.perforation = Vector4.ZERO
	f.perforation_s = -1.
	f.hole_flow_m3s = 0.
	f.hole_lift_n = 0.
	f.hole_drag_n = 0.
	f.hole_delta_pa = 0.
	if radius > 0.:
		f._structure.left.perforate(bore_center,radius)
		f.perforation = Vector4(bore_center.x,bore_center.y,bore_center.z,radius)
		f.perforation_s = f.time_s - 1.
	evaluate()


func set_drive(kind: int) -> void:
	var previous := jets.duplicate() if drive==kind else []
	drive = BARE if generic and kind == PISTON else kind
	_reset_line()
	jets.clear()
	if drive in [SINGLE_JET,TWIN_JET]:
		for i in (2 if drive==TWIN_JET else 1): jets.append(Jet.new())
	for i in mini(jets.size(),previous.size()): jets[i].copy_specs(previous[i])
	equilibrate()


func _reset_line() -> void:
	motor_origin_s = -1.
	carried_line = false
	motor_faults = 0
	prop_damage = 0.
	f.time_s = elapsed
	f._starter_s = 0.
	f._start_air_s = 0.
	f._power_rate = 0.
	rupture_s = -1.
	flame_s = -1.
	extinguished_s = -1.
	interlock = false
	f.failures.erase(&"fuel_line")
	f.failures.erase(&"fire")
	f.damage.engine = 0.
	f.EngineBay.reset(f)


func rupture_line() -> void:
	if drive!=PISTON or rupture_s>=0.: return
	f.EngineBay.rupture(f,&"bench")
	rupture_s = elapsed


func service(cold := false) -> void:
	# Troca do motor na bancada. Não muda o vento, a asa ou a carga.
	if drive!=PISTON: return
	_reset_line()
	valve = true
	pump = false
	ignition = true
	f.battery = 1.
	f._starter_s = 0.
	equilibrate()
	if cold: f.exhaust_k = f.air_temperature()


func nominal_arm(index: int) -> Vector3:
	# A cápsula única fica sob o ventre, atrás do trem dianteiro. As
	# laterais passam abaixo das escoras. Em malhas sem encaixe definido,
	# partimos do plano traseiro da caixa de referência do modelo.
	var aft := Vector3.BACK*(.5*diameter)
	if drive==SINGLE_JET: return aft if generic else Vector3(0.,-.90,.85)
	var base := aft if generic else Vector3(0.,-.12,-.18)
	return base + Vector3.RIGHT * (jet_span if index==1 else -jet_span)


func _sync_motors() -> void:
	for i in jets.size():
		jets[i].target = throttle if i == 0 else throttle_r
		jets[i].running = ignition if i == 0 else ignition_r
		jets[i].arm = nominal_arm(i) + jets[i].offset


func profile() -> Dictionary:
	if gas_mode == ISA and is_equal_approx(gravity,Air.G): return {}
	return {"p":pressure,"t":temperature,"h":altitude,"g":gravity}


func _air() -> void:
	altitude = clampf(altitude,-500.,Air.LIMIT)
	gravity = clampf(gravity,.5,25.)
	match gas_mode:
		ISA:
			temperature = Air.standard_temperature(altitude)
			pressure = Air.standard_pressure(altitude)
			rho = Air.standard_density(altitude)
		PT:
			pressure = clampf(pressure,12000.,180000.)
			temperature = clampf(temperature,180.,370.)
			rho = pressure/(Air.R*temperature)
		RT:
			temperature = clampf(temperature,180.,370.)
			pressure = clampf(rho * Air.R * temperature,12000.,180000.)
			rho = pressure/(Air.R*temperature)
		PR:
			pressure = clampf(pressure,12000.,180000.)
			temperature = clampf(pressure/(maxf(.01,rho)*Air.R),180.,370.)
			rho = pressure/(Air.R*temperature)
	wind_dir = Vector3(-sin(azimuth)*cos(incidence),sin(incidence),cos(azimuth)*cos(incidence)).normalized()
	var amplitude := maxf(0.,speed + gust*sin(TAU*elapsed/maxf(.25,period)))
	wind = wind_dir * amplitude
	dynamic_pa = 0.5 * rho * amplitude * amplitude
	mach = amplitude / Air.sound_speed(temperature)
	reynolds = rho * amplitude * ref_length / Air.viscosity(temperature)
	side_dir = Vector3(cos(azimuth),0.,sin(azimuth))
	lift_dir = wind_dir.cross(side_dir).normalized()
	chamber.air = wind
	chamber.floor_height = -height
	f.elevation = altitude
	f.gravity = gravity
	f.flaps = rad_to_deg(flap_angle)
	f.flap_target = f.flaps
	f.aileron = aileron
	f.elevator = elevator
	f.rudder = rudder
	if gas_mode != ISA:
		f.air_profile = {"p":pressure,"t":temperature,"h":altitude,"g":gravity}
	elif not f.air_profile.is_empty():
		f.air_profile.clear()
	f._read_state()


func equilibrate() -> void:
	_air()
	_sync_motors()
	for jet in jets: jet.equilibrate()
	var delivery: bool = not f.failures.has(&"pump") or (pump and f.volts>0.)
	var capable: bool = not f.failures.has(&"engine") and f.damage.engine<.64 and prop_damage<.64
	f.engine_running = (drive==PISTON and ignition and valve and not interlock and fuel_l>0. and mixture>.075 and delivery and capable)
	f.throttle = throttle
	f.fuel = valve and not interlock
	f.pump = pump
	f.ignition = ignition
	f.mixture = mixture
	f.power = throttle*smoothstep(.075,.73,mixture) if f.engine_running else 0.
	f.power *= (1.-f.damage.engine)*(1.-prop_damage)*(1.-.42*f.EngineBay.active_fraction(f))
	if f.failures.has(&"partial"): f.power *= f.partial_ratio()
	f.rpm = f._rpm_target(false) if drive == PISTON else 0.
	if f.rpm < .01:
		f.engine_running = false
		f.power = 0.
	f.fuel_flow_lph = f._burn_rate()
	if rupture_s<0.: f.EngineBay.reset(f)
	_measure()


func step(dt: float) -> void:
	if dt <= 0.: return
	elapsed += dt
	f.time_s = maxf(0.,motor_origin_s)+elapsed
	_air()
	if drive == PISTON:
		f.events.clear()
		_motor_command.throttle = throttle
		_motor_command.mixture = mixture
		_motor_command.ignition = ignition
		_motor_command.fuel = valve and not interlock
		_motor_command.pump = pump
		_motor_command.starter = ignition and valve and not interlock and mixture>.075 and not f.engine_running and f.rpm < 500.0 and fuel_l > 0.0
		f._systems(dt,_motor_command)
		if rupture_s>=0.:
			for ev in f.events:
				if ev.type==&"ignition":
					flame_s = elapsed
					extinguished_s = -1.
				elif ev.type==&"extinction": extinguished_s = elapsed
			# Proteção da bancada aos 64% de avaria que imobilizam o motor.
			if f.damage.engine>=.64:
				interlock = true
				valve = false
				ignition = false
		# A balança mantém a massa selecionada com reposição do consumo.
		f.fuel_l = fuel_l
		f._mass_properties()
		f.prop_angle = fposmod(f.prop_angle - dt * TAU * f.rpm / 60., TAU)
	elif not jets.is_empty():
		_sync_motors()
		for jet in jets: jet.advance(dt)
	_measure()


func evaluate() -> void:
	_air()
	_sync_motors()
	_measure()


func _measure() -> void:
	points.clear()
	propulsion = Vector3.ZERO
	power_w = 0.
	induced = 0.
	if generic:
		var source := generic
		if lifting:
			generic.evaluate(wind,rho,true)
			lifting.evaluate(wind,rho,Vector4(aileron,elevator,rudder,flap_angle))
			source = lifting
		else:
			generic.evaluate(wind,rho)
		force = source.force
		moment = source.moment
		points.append_array(source.points)
		ledger.couple = Vector3.ZERO
		for point in points: ledger.couple += point.get("couple",Vector3.ZERO)
	else:
		var a := f._aero
		a.evaluate(f,ledger,drive==PISTON)
		force = a.force
		moment = a.moment
		points.append_array(ledger.points)
		if drive == PISTON:
			propulsion = Vector3.FORWARD * a.thrust
			power_w = a.shaft_torque * f.rpm * TAU / 60.
			induced = Wake.induced(wind.z,rho,f.rotor,a.thrust)
	for i in jets.size():
		var jet := jets[i]
		var reaction := jet.evaluate(-wind,pressure,temperature)
		points.append({"id":&"thrust","label":("Jato E" if i==0 else "Jato D") if jets.size()==2 else "Jato","arm":jet.arm,"force":reaction})
		force += reaction
		propulsion += reaction
		moment += jet.arm.cross(reaction)
	moment -= cg.cross(force)
	aero_force = force - propulsion
	weight = Vector3.DOWN * (mass * gravity)
	balance = force.y + weight.y
	thrust = propulsion.dot(Vector3.FORWARD)
	lift = aero_force.dot(lift_dir)
	drag = aero_force.dot(wind_dir)
	side = aero_force.dot(side_dir)
	var qs := dynamic_pa * ref_area
	cl = lift/qs if qs > 1.e-5 else 0.
	cd = drag/qs if qs > 1.e-5 else 0.
	cm = moment.x/(qs * ref_length) if qs > 1.e-5 else 0.


## Repartição das cargas aerodinâmicas nos mesmos nós da viga usada no
## voo. A perda por perfuração só chega aos nós adjacentes à abertura.
func wing_stations() -> PackedVector3Array:
	var stations := PackedVector3Array()
	if generic: return stations
	var aero := f._aero
	for i in 2:
		var total := aero.left_reaction if i==0 else aero.right_reaction
		var loss := f._structure.left.hole_force if i==0 and bore_diameter>0. else Vector3.ZERO
		var weights := f._structure.left.hole_weights
		var reaction := total-loss
		stations.append(reaction*(1.-Beam.DISTRIBUTION.dot(Vector4.ONE)))
		for j in 4:
			stations.append(reaction*Beam.DISTRIBUTION[j]+loss*weights[j])
	return stations


func tip_mach() -> float:
	if drive!=PISTON: return 0.
	# Maior velocidade helicoidal na ponta do disco, incluindo o avanço
	# azimutal da pá contra o vento transversal.
	var tangential := PI*f.rotor.diameter*f.rpm/60. + Vector2(wind.x,wind.y).length()
	return Vector2(tangential,wind.z).length()/Air.sound_speed(temperature)


func snapshot() -> Dictionary:
	var row := {"speed":wind.length(),"alpha":deg_to_rad(f.aoa_deg),"beta":deg_to_rad(f.slip_deg),"pressure_pa":pressure,
		"temperature_k":temperature,"rho":rho,"gravity":gravity,"q_pa":dynamic_pa,"mass_kg":mass,
		"lift_n":lift,"drag_n":drag,"side_n":side,"thrust_n":thrust,"vertical_n":balance,
		"fx_n":force.x,"fy_n":force.y,"fz_n":force.z,"mx_nm":moment.x,"my_nm":moment.y,"mz_nm":moment.z,
		"cl":cl,"cd":cd,"cm":cm,"mach":mach,"re":reynolds,"hole_d":bore_diameter,
		"dp_pa":f.hole_delta_pa,"flow_m3s":signf(f.hole_delta_pa)*f.hole_flow_m3s,
		"rpm":f.rpm,"shaft_w":power_w,"throttle":throttle,"throttle_r":throttle_r,"flap_rad":flap_angle,
		"aileron":aileron,"elevator":elevator,"rudder":rudder,
		"elevation_rad":incidence,"azimuth_rad":azimuth,"altitude_m":altitude,"ground_m":height,
		"wind_x_ms":wind.x,"wind_y_ms":wind.y,"wind_z_ms":wind.z,"ref_area_m2":ref_area,"ref_length_m":ref_length,
		"cg_x_m":cg.x,"cg_y_m":cg.y,"cg_z_m":cg.z,"fuel_l":fuel_l if not generic else 0.,"drive":drive,
		"hole_x_m":bore_center.x,"hole_z_m":bore_center.z,"lost_lift_n":f.hole_lift_n,"extra_drag_n":f.hole_drag_n,
		"mixture":mixture,"piston_lph":f.fuel_flow_lph,"exhaust_k":f.exhaust_k,"wake_ms":induced,
		"line_lps":f.line_flow_lps,"film_kg":f.film_kg,"fire":f.fire,"valve":int(valve),
		"rupture_s":rupture_s,"flame_s":flame_s,"extinguished_s":extinguished_s,"engine_damage":f.damage.engine,
		"motor_origin_s":motor_origin_s,"carried_line":int(carried_line),"interlock":int(interlock),
		"prop_damage":prop_damage,"motor_faults":motor_faults,"ignition_s":f.ignition_s,
		"rated_w":f.rotor.rating,"prop_d_m":f.rotor.diameter,"inertia_kgm2":f.rotor.inertia,"tip_mach":tip_mach(),
		"pump":int(pump),"ignition":int(ignition),"ignition_r":int(ignition_r),
		"elapsed_s":elapsed,"gravity_y_n":weight.y,"jet_span_m":jet_span,"generic":int(generic!=null),
		"gust_ms":gust,"period_s":period,"wind_set_ms":speed,"gas_mode":gas_mode,
		"payload_kg":payload_kg if not generic else 0.,"projected_m2":generic.projected_area if generic else 0.,
		"engine_running":int(f.engine_running),"piston_power":f.power,"starter_s":f._starter_s,
		"shaft_nm":f._aero.shaft_torque if drive==PISTON else 0.,"blades_nm":f._aero.blade_torque if drive==PISTON else 0.}
	for i in 2:
		var jet := jets[i] if i<jets.size() else null
		var key := "jet%d_" % (i+1)
		row[key+"n"] = jet.thrust_n if jet else 0.
		row[key+"arm_m"] = jet.arm.x if jet else 0.
		row[key+"arm_y_m"] = jet.arm.y if jet else 0.
		row[key+"arm_z_m"] = jet.arm.z if jet else 0.
		row[key+"heading_rad"] = jet.heading() if jet else 0.
		row[key+"choked"] = int(jet.choked) if jet else 0
		row[key+"gross_n"] = jet.gross_n if jet else 0.
		row[key+"ram_n"] = jet.ram_n if jet else 0.
		row[key+"pressure_n"] = jet.pressure_n if jet else 0.
		row[key+"n1"] = jet.spool if jet else 0.
		row[key+"air_kgs"] = jet.air_kg_s if jet else 0.
		row[key+"fuel_kgs"] = jet.fuel_kg_s if jet else 0.
		row[key+"exit_ms"] = jet.exit_ms if jet else 0.
		row[key+"exit_pa"] = jet.exit_pa if jet else 0.
		row[key+"exit_k"] = jet.exhaust_k if jet else 0.
		row[key+"ratio"] = jet.pressure_ratio if jet else 0.
		row[key+"nozzle_m2"] = jet.area_m2 if jet else 0.
		row[key+"t4_k"] = jet.turbine_limit_k if jet else 0.
		row[key+"tilt_rad"] = asin(jet.axis.y) if jet else 0.
		row[key+"response_s"] = jet.response_s if jet else 0.
	var stations := wing_stations()
	for i in 10:
		var key := ("left" if i<5 else "right")+"_%d_lift_n" % (i%5)
		row[key] = stations[i].dot(lift_dir) if not stations.is_empty() else 0.
	return row
