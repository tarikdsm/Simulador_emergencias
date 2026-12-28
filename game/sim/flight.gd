extends RefCounted
## Simulação local de um avião leve, independente da árvore de cenas.
## A convenção pública de eixos, estados e comandos está em API.md.

const Aero := preload("res://sim/aero.gd")
const Propeller := preload("res://sim/propeller.gd")
const Contacts := preload("res://sim/contact.gd")
const Structure := preload("res://sim/structure.gd")
const Airframe := preload("res://sim/airframe.gd")
const Perforation := preload("res://sim/perforation.gd")
const METEOR_CENTER := Perforation.CENTER
const METEOR_TOLERANCE := Perforation.TOLERANCE
const METEOR_RADIUS := Perforation.RADIUS
const Fragment := preload("res://sim/fragment.gd")
const Balance := preload("res://sim/mass_balance.gd")
const BASE_ELEVATION := 750.0
const TANK_L := 200.6
const FIXED_MASS := Balance.EMPTY
const PARTS := [&"wing_l", &"wing_r", &"tail", &"engine", &"prop", &"fuselage",
		&"gear_l", &"gear_r", &"gear_n"]
const FAILURES := [&"engine", &"partial", &"pump", &"fuel_leak", &"fire",
		&"alternator", &"pitot", &"flaps", &"elevator", &"aileron", &"brake_l", &"brake_r"]

var env
var position := Vector3.ZERO
var basis := Basis.IDENTITY
var velocity := Vector3.ZERO
var omega := Vector3.ZERO
var wind := Vector3.ZERO
var air_local := Vector3.ZERO
var rho := Aero.RHO0
var mass := 1156.66
var inertia := Vector3(2180.0, 3060.0, 1540.0)
var cg_local := Vector3.ZERO
var tensor := Basis.IDENTITY
var inv_tensor := Basis.IDENTITY
var ballast_arm := Vector3.ZERO
var offset_mass := false
var _dry_mass := FIXED_MASS
var _dry_first := Vector3.ZERO
var _dry_tensor := Basis.IDENTITY
var elevation := BASE_ELEVATION
var time_s := 0.0
var ias_kt := 0.0
var cas_kt := 0.0
var tas_kt := 0.0
var gs_kt := 0.0
var agl_m := 0.0
var alt_ft := 0.0
var vsi_fpm := 0.0
var pitch_deg := 0.0
var bank_deg := 0.0
var heading_deg := 0.0
var aoa_deg := 0.0
var slip_deg := 0.0
var load_g := 1.0
var surface: StringName = &"paved"
var stalled := false
var stall_warning := false
var overspeed := false

var assisted := true
var assist_kt := 74.0
var elevator := 0.0
var aileron := 0.0
var rudder := 0.0
var flaps := 0.0
var flap_target := 0.0
var throttle := 0.0
var mixture := 1.0
var brake_l := 0.0
var brake_r := 0.0
var pump := false
var fuel := true
var ignition := true
var pitot_heat := false
var fuel_l := TANK_L
var fuel_flow_lph := 0.0
var engine_running := true
var power := 0.0
var rpm := 0.0
var dynamic_propulsion := true
var battery := 1.0
var volts := 28.0
var fire := 0.0
var failures := {}

var on_ground := true
var in_water := false
var ditch_entry := Vector3.ZERO
var ditch_speed := Vector3.ZERO
var ditch_time := -1.0
var crashed := false
var touchdowns := 0
var touchdown_fpm := 0.0
var worst_fpm := 0.0
var touchdown_kt := 0.0
var impact := 0.0
var damage := {}
var detached := {}
var fragments := {}
var prop_angle := 0.
var _integrating := false
var dents := {}
var soil := {}
var compression := {}
var flex: Dictionary[StringName, PackedVector4Array] = {}
var frame_flex: Dictionary[StringName, PackedVector4Array] = {}
var perforation := Vector4.ZERO
var perforation_s := -1.0
var hole_flow_m3s := 0.0
var hole_lift_n := 0.0
var hole_drag_n := 0.0
var hole_water_l := 0.0
var hail_asymmetry := 0.0
var _hole_skin := 0.0
var events: Array[Dictionary] = []

var _aero := Aero.new()
var _contacts := Contacts.new()
var _structure := Structure.new()
var _frame := Airframe.new()
var _neutral := 0.0
var _stuck_elevator := 0.0
var _heat_s := 0.0
var _starter_s := 0.0
var _start_air_s := 0.0
var _pitot_pa := 0.0
var _pending: Array[Dictionary] = []
var _dent_severity := {}
var _true_ias := 0.0
var _departing := false
var _lateral_trim := 0.0
var _nose_trim := 0.0
var _power_rate := 0.0


func _init(environment) -> void:
	env = environment
	reset(Vector3.ZERO)


func reset(spawn: Vector3, speed_kt := 0.0, course_deg := 0.0, descent_fpm := 0.0,
		flap_deg := 0, initial_fuel_l := TANK_L) -> void:
	time_s = 0.0
	events.clear()
	_pending.clear()
	failures.clear()
	fragments.clear()
	_dry_mass = FIXED_MASS
	_dry_first = Vector3.ZERO
	_dry_tensor = Basis.from_scale(Balance.DRY_I)
	ballast_arm = Vector3.ZERO
	prop_angle = 0.
	_integrating = false
	for part in PARTS:
		damage[part] = 0.0
		detached[part] = false
		dents[part] = Vector3.ZERO
		soil[part] = Vector4.ZERO
		_dent_severity[part] = 0.0
	compression = {&"gear_l": 0.0, &"gear_r": 0.0, &"gear_n": 0.0}
	for id in [&"wing_l", &"wing_r", &"gear_l", &"gear_r", &"gear_n"]:
		var stations := PackedVector4Array()
		stations.resize(5 if id in [&"wing_l", &"wing_r"] else 1)
		flex[id] = stations
	_contacts.reset()
	_structure.reset(Contacts.GEAR)
	_frame.reset(frame_flex)
	perforation = Vector4.ZERO
	perforation_s = -1.0
	hole_flow_m3s = 0.0
	hole_lift_n = 0.0
	hole_drag_n = 0.0
	hole_water_l = 0.0
	hail_asymmetry = 0.0
	_hole_skin = 0.0
	touchdowns = 0
	touchdown_fpm = 0.0
	worst_fpm = 0.0
	touchdown_kt = 0.0
	impact = 0.0
	load_g = 1.0
	on_ground = speed_kt <= 0.0
	_departing = false
	_lateral_trim = 0.0
	_nose_trim = 0.0
	_power_rate = 0.0
	in_water = false
	ditch_entry = Vector3.ZERO
	ditch_speed = Vector3.ZERO
	ditch_time = -1.0
	crashed = false
	stalled = false
	stall_warning = false
	overspeed = false
	assisted = true
	brake_l = 0.0
	brake_r = 0.0
	fuel = true
	fuel_l = clampf(initial_fuel_l, 0.0, TANK_L)
	mixture = 1.0
	engine_running = fuel_l > 0.0
	ignition = true
	pump = false
	pitot_heat = false
	fire = 0.0
	volts = 28.0
	battery = 1.0
	_starter_s = 0.0
	_start_air_s = 0.0
	_heat_s = 0.0
	_pitot_pa = 0.0
	_stuck_elevator = 0.0
	flaps = clampf(flap_deg, 0.0, 30.0)
	flap_target = flaps
	position = spawn
	if on_ground:
		position.y = env.ground(position.x, position.z) + Contacts.REST_HEIGHT
	wind = env.wind(position)
	omega = Vector3.ZERO
	velocity = Vector3.ZERO
	basis = Basis(Vector3.UP, -deg_to_rad(course_deg))
	_mass_properties()
	_neutral = 0.045
	assist_kt = 74.0
	throttle = 0.0
	if not on_ground:
		rho = Aero.density(elevation + position.y)
		var speed := Aero.calibrated(speed_kt, flaps) * Aero.KT * sqrt(Aero.RHO0 / rho)
		var qs := 0.5 * rho * speed * speed * Aero.S
		var gamma := asin(clampf(-descent_fpm * Aero.FT / (60.0 * speed), -0.98, 0.98))
		var weight := mass * Aero.G
		var a := Aero.trim_alpha(qs, weight * cos(gamma), flaps)
		velocity = -basis.z * speed * cos(gamma) + Vector3.UP * speed * sin(gamma) + wind
		var cl := weight * cos(gamma) / qs
		var drag := Aero.section_drag(cl, flaps, 1.0) * qs
		var required := drag + weight * sin(gamma)
		if dynamic_propulsion:
			# A tração faz ângulo alfa com a velocidade. A componente
			# normal alivia a asa e modifica o arrasto induzido. A polar
			# limpa já é da aeronave inteira. Considerar a carga adicional
			# da cauda com flapes e sua projeção na trajetória.
			var balance := qs * 0.003 * flaps * Aero.CHORD / Aero.TAIL_ARM
			for i in 3:
				var lift := weight * cos(gamma) - required * sin(a) - balance * (1.0 - cos(a))
				a = Aero.trim_alpha(qs, lift, flaps)
				drag = Aero.section_drag(lift / qs, flaps, 1.0) * qs - balance * sin(a)
				required = (drag + weight * sin(gamma)) / cos(a)
			throttle = Propeller.throttle_for(speed * cos(a), rho, required)
		else:
			throttle = clampf(required / maxf(1.0, Aero.max_thrust(speed, rho)), 0.0, 1.0)
		basis *= Basis(Vector3.RIGHT, a + gamma)
		_neutral = Aero.trim_elevator(a, flaps) * qs / (qs + 1.55 * maxf(0.0, required))
		assist_kt = clampf(speed_kt, 58.0, 130.0)
	power = throttle if engine_running else 0.0
	elevator = _neutral
	aileron = 0.0
	rudder = 0.0
	_read_state()
	fuel_flow_lph = _burn_rate()
	rpm = _rpm_target(false)
	_aero.evaluate(self)


## Deslocamento da célula em metros locais. O ponto de consulta é dado
## na geometria de repouso em relação ao CG, inclusive após uma ruptura.
func frame_offset(id: StringName, point: Vector3, old := false) -> Vector3:
	if id == &"prop":
		id = &"engine"
		point = Airframe.HUB
	if not frame_flex.has(id):
		return Vector3.ZERO
	return Airframe.offset(_frame.previous[id] if old else frame_flex[id], id, point)


func meteor_hit(centre: Vector3, relative_local: Vector3, rock_mass: float, rock_radius: float) -> Dictionary:
	return Perforation.hit(self, centre, relative_local, rock_mass, rock_radius)


func fail(id: StringName) -> void:
	if id not in FAILURES or failures.has(id):
		return
	failures[id] = true
	match id:
		&"engine":
			engine_running = false
		&"fire":
			fire = 0.42
		&"pitot":
			_heat_s = 0.0
			_pitot_pa = _pressure() + 0.5 * rho * air_local.length_squared()
		&"elevator":
			_stuck_elevator = elevator
	_pending.push_back(_event(&"failure", id, position, 1.0, id))


func _event(type: StringName, part: StringName, point: Vector3, value: float, kind: StringName) -> Dictionary:
	return {"type": type, "part": part, "position": point, "at_s": time_s,
			"severity": clampf(value, 0.0, 1.0), "kind": kind}


func mark_crash(part: StringName, point: Vector3, kind: StringName) -> void:
	if not crashed:
		crashed = true
		events.push_back(_event(&"crash", part, point, 1.0, kind))


func impact_external(part: StringName, point: Vector3, severity: float, kind: StringName) -> void:
	# Cenários podem aplicar danos entre passos. Guardar somente os eventos
	# novos, inclusive falhas em cascata, sem repetir o passo já concluído.
	var before := events.size()
	strike(part, point, severity, kind)
	for i in range(before, events.size()):
		_pending.push_back(events[i])
	events.resize(before)


func strike(part: StringName, point: Vector3, amount: float, kind: StringName) -> void:
	if amount <= 0.0 or detached[part]:
		return
	var before: float = damage[part]
	var after := minf(1.0, before + amount)
	damage[part] = after
	if amount >= _dent_severity[part]:
		_dent_severity[part] = amount
		dents[part] = basis.transposed() * (point - position)
	if amount >= 0.01 or int(before * 10.0) < int(after * 10.0):
		events.push_back(_event(&"damage", part, point, amount, kind))
	if after >= 1.0 and part != &"fuselage":
		detached[part] = true
		if not _integrating:
			_frame.release(part)
			Balance.separate(self, part, Fragment.release(self,part,0.))
		events.push_back(_event(&"detach", part, point, 1.0, kind))
		if part == &"engine":
			strike(&"prop", point, 1.0, kind)
		if part in [&"wing_l", &"wing_r", &"engine", &"tail"]:
			mark_crash(part, point, kind)
	if part == &"fuselage" and after >= 0.72:
		mark_crash(part, point, kind)
	if part in [&"prop", &"engine"] and after >= 0.64:
		engine_running = false


func record_touchdown(point: Vector3, kind: StringName, part: StringName) -> void:
	touchdowns += 1
	touchdown_fpm = maxf(0.0, -velocity.y * 60.0 / Aero.FT)
	worst_fpm = maxf(worst_fpm, touchdown_fpm)
	touchdown_kt = Vector2(velocity.x, velocity.z).length() / Aero.KT
	events.push_back(_event(&"touchdown", part, point, touchdown_fpm / 1350.0, kind))


func _mass_properties() -> void:
	var fuel_mass := fuel_l * Balance.FUEL_KG_L
	# A peça ainda participa do choque até sua soltura ao fim do passo.
	offset_mass = not fragments.is_empty() or hole_water_l > 0.0
	if offset_mass:
		Balance.update(self, fuel_mass)
		return
	mass = FIXED_MASS + fuel_mass
	cg_local = Vector3.ZERO
	var lateral := 2.8 * fuel_mass
	inertia = Vector3(2180.0, 2656.0 + lateral, 1136.0 + lateral)
	tensor = Basis.from_scale(inertia)
	inv_tensor = Basis.from_scale(Vector3.ONE / inertia)


func cg_position() -> Vector3:
	return position + basis * cg_local


func cg_velocity() -> Vector3:
	return velocity + basis * omega.cross(cg_local)


func inverse_moment(axis: Vector3) -> Vector3:
	return inv_tensor * axis if offset_mass else axis / inertia


func apply_local_impulse(arm: Vector3, j: Vector3) -> void:
	var dw := inverse_moment((arm - cg_local).cross(j))
	omega += dw
	velocity += basis * j / mass
	if offset_mass:
		velocity -= basis * dw.cross(cg_local)


## A água parada se incorpora de forma inelástica. A que sai leva consigo
## a velocidade da seção. A força de arrasto da água exterior é independente.
func exchange_water(litres: float, arm: Vector3) -> void:
	var added := litres - hole_water_l
	if added == 0.0:
		return
	if hole_water_l <= 0.0:
		ballast_arm = arm
	hole_water_l = litres
	_mass_properties()
	if added > 0.0:
		var entrained := basis.transposed() * velocity + omega.cross(ballast_arm)
		apply_local_impulse(ballast_arm, -entrained * added)
	elif litres <= 0.0:
		ballast_arm = Vector3.ZERO


## Separar o impulso das forças da rotação livre. Em ambas as fases,
## position e velocity acompanham O, que pode girar em torno de C.
func _kick(force: Vector3, moment: Vector3, dt: float) -> void:
	var dw := inv_tensor * (moment - cg_local.cross(force)) * dt
	velocity += (basis * force / mass + Vector3.DOWN * Aero.G) * dt - basis * dw.cross(cg_local)
	omega += dw


func _drift(dt: float) -> void:
	var centre_speed := cg_velocity()
	var old_arm := basis * cg_local
	if omega.length_squared() > 1.e-12:
		var count := clampi(ceili(omega.length() * dt / .20), 1, 16)
		var h := dt / count
		for i in count:
			var mid := Balance.midpoint(omega, tensor, inv_tensor, h)
			omega += (inv_tensor * (tensor * mid).cross(mid)) * h
			basis = Basis((basis.get_rotation_quaternion() * Balance.turn(mid,h)).normalized())
	position += centre_speed * dt + (old_arm - basis * cg_local)
	velocity = centre_speed - basis * omega.cross(cg_local)


func _pressure() -> float:
	return 101325.0 * pow(1.0 - 0.0065 * clampf(elevation + position.y, -500.0, 11000.0) / 288.15, 5.25588)


func _read_state() -> void:
	wind = env.wind(position)
	rho = Aero.density(elevation + position.y)
	surface = env.surface(position.x, position.z)
	agl_m = position.y - env.ground(position.x, position.z)
	alt_ft = (position.y + elevation) / Aero.FT
	vsi_fpm = velocity.y * 60.0 / Aero.FT
	gs_kt = Vector2(velocity.x, velocity.z).length() / Aero.KT
	air_local = basis.transposed() * (velocity - wind)
	tas_kt = air_local.length() / Aero.KT
	cas_kt = tas_kt * sqrt(rho / Aero.RHO0)
	_true_ias = Aero.indicated(cas_kt, flaps)
	if failures.has(&"pitot"):
		var trapped := sqrt(2.0 * maxf(0.0, _pitot_pa - _pressure()) / Aero.RHO0)
		ias_kt = Aero.indicated(trapped / Aero.KT, flaps)
	else:
		ias_kt = _true_ias
	pitch_deg = rad_to_deg(asin(clampf(-basis.z.y, -1.0, 1.0)))
	bank_deg = rad_to_deg(atan2(-basis.x.y, basis.y.y))
	heading_deg = fposmod(rad_to_deg(atan2(-basis.z.x, basis.z.z)), 360.0)
	var longitudinal := Vector2(air_local.y, air_local.z).length()
	aoa_deg = rad_to_deg(atan2(-air_local.y, -air_local.z)) if longitudinal > 0.4 else 0.0
	slip_deg = rad_to_deg(atan2(air_local.x, longitudinal)) if tas_kt > 1.0 else 0.0
	overspeed = _true_ias > 163.0 or (flaps > 0.1 and _true_ias > (85.0 if flaps > 10.0 else 110.0))


func _rpm_target(start: bool) -> float:
	if detached[&"prop"] or detached[&"engine"] or in_water:
		return 0.0
	var u := maxf(0.0, -air_local.z)
	if dynamic_propulsion:
		return Propeller.equilibrium(u, rho, power, engine_running, start)
	var windmill := clampf(32.0 * u - 170.0, 0.0, 2900.0)
	if not engine_running:
		return maxf(260.0 if start else 0.0, windmill)
	var static_rpm := 725.0 + 1625.0 * sqrt(power)
	return maxf(windmill, static_rpm + 5.4 * u)


func _burn_rate() -> float:
	return 4.0 + 45.0 * power * (rho / Aero.RHO0) if engine_running else 0.0


func _systems(dt: float, c: Dictionary) -> void:
	throttle = clampf(c.get("throttle", throttle), 0.0, 1.0)
	mixture = clampf(c.get("mixture", mixture), 0.0, 1.0)
	fuel = c.get("fuel", fuel)
	ignition = c.get("ignition", ignition)
	pump = c.get("pump", pump)
	pitot_heat = c.get("pitot_heat", pitot_heat)
	flap_target = clampf(c.get("flaps", flap_target), 0.0, 30.0)
	var generating := engine_running and not failures.has(&"alternator")
	var moving := not failures.has(&"flaps") and not is_equal_approx(flaps, flap_target)
	var start: bool = c.get("starter", false) and not engine_running and battery > 0.05
	var amps := 8.0 + 6.0 * int(pump) + 8.0 * int(pitot_heat) + 9.0 * int(moving) + 92.0 * int(start)
	# Autonomia elétrica abreviada para os cenários de jogo.
	battery = clampf(battery + dt * (0.012 if generating else -amps / 2200.0), 0.0, 1.0)
	volts = 28.0 if generating else (20.0 + 4.6 * battery if battery > 0.0 else 0.0)
	if moving and volts > 0.0:
		flaps = move_toward(flaps, flap_target, dt * 4.2)
	if failures.has(&"pitot"):
		_heat_s = move_toward(_heat_s, 11.0 if pitot_heat and volts > 0 else 0.0, dt)
		if _heat_s >= 10.0:
			failures.erase(&"pitot")
	var delivery: bool = (not failures.has(&"pump") or (pump and volts > 0.0)) and c.get("supply",true)
	var feeding := fuel and fuel_l > 0.0 and mixture > 0.075 and delivery
	if fire > 0.0:
		fire = clampf(fire + dt * (0.055 if feeding else -0.19), 0.0, 1.0)
		strike(&"engine", position - basis.z * 1.65, fire * dt * 0.023, &"fire")
		if fire <= 0.0:
			failures.erase(&"fire")
	var capable: bool = not (failures.has(&"engine") or in_water or damage[&"prop"] >= 0.64 or damage[&"engine"] >= 0.64)
	_starter_s = _starter_s + dt if start else 0.0
	if not feeding or not ignition or not capable:
		engine_running = false
		_start_air_s = 0.0
	elif rpm > 500.0 or _starter_s > 0.76:
		# One-button start includes a brief partial throttle opening on the
		# stand. Do not change the lever, bypass an engine fault, or apply
		# this during a windmilling relight in the air.
		if dynamic_propulsion and not engine_running and start and on_ground and gs_kt<3.0:
			_start_air_s = 1.35
		engine_running = true
	var requested := 0.0
	if engine_running:
		var opening := throttle
		if _start_air_s>0.0:
			opening = maxf(opening,0.12*smoothstep(0.0,0.63,_start_air_s))
			_start_air_s = maxf(0.0,_start_air_s-dt)
		requested = minf(opening,c.get("power_limit",1.0)) * smoothstep(0.075, 0.73, mixture)
		requested *= (1.0 - damage[&"engine"]) * (1.0 - damage[&"prop"]) * (1.0 - 0.42 * fire)
		if failures.has(&"partial"):
			requested *= 0.38 + 0.045 * sin(11.1 * time_s) + 0.033 * sin(23.0 * time_s)
	var response := 10.0 if dynamic_propulsion else 3.8
	_power_rate = clampf(response * (requested - power), -0.4, 0.4) if engine_running else 0.0
	power = lerpf(power, requested, 1.0 - exp(-dt * (response if engine_running else 7.0)))
	# Uma ruptura por fogo neste passo ainda precisa entregar a rotação
	# do eixo ao fragmento antes de zerar a leitura do tacômetro.
	if not detached.prop or fragments.has(&"prop"):
		if dynamic_propulsion:
			rpm = Propeller.advance(self, start, dt)
		else:
			rpm = lerpf(rpm, _rpm_target(start), 1.0 - exp(-dt * 3.7))
	fuel_flow_lph = _burn_rate()
	var leak: float = 1.25 if failures.has(&"fuel_leak") else 0.0
	fuel_l = maxf(0.0, fuel_l - dt * (fuel_flow_lph / 3600.0 + leak))
	_mass_properties()


func _assisted_pitch(input: float, dt: float) -> float:
	if on_ground and power > 0.66 and _true_ias > 28.0:
		_departing = true
	if agl_m > 24.0 or _true_ias >= 69.0 or power < 0.6:
		_departing = false
	if on_ground or (agl_m < 1.5 and _true_ias < 40.0):
		var rotation := deg_to_rad(12.0 * input) * smoothstep(23.0, 48.0, _true_ias)
		return 3.0 * (rotation - deg_to_rad(pitch_deg)) - 1.15 * omega.x + 0.045
	# O assistente pede um ângulo de trajetória compatível com o excesso de
	# potência disponível e o arrasto. Toda a resposta passa pelo profundor.
	assist_kt = clampf(assist_kt - input * dt * 5.0, 55.0, 130.0)
	var target := assist_kt
	if power < 0.09:
		target = lerpf(68.0 - flaps * 0.205, target, power / 0.09)
	elif flaps > 0.0:
		target = minf(target, 76.0 - 0.41 * flaps)
	var stall_speed := sqrt(2.0 * mass * Aero.G / (Aero.RHO0 * Aero.S * Aero.max_cl(flaps))) / Aero.KT
	var bank_factor := maxf(0.53, cos(deg_to_rad(bank_deg)))
	var v := maxf(Aero.calibrated(target, flaps), stall_speed * 1.13 / sqrt(bank_factor))
	var qs := 0.5 * Aero.RHO0 * Aero.S * (v * Aero.KT) ** 2
	var weight := mass * Aero.G
	var cl := weight / (qs * bank_factor)
	var target_a := Aero.trim_alpha(qs, weight / bank_factor, flaps)
	var drag := qs * Aero.section_drag(cl, flaps, 1.0)
	var expected := Propeller.predicted_thrust(self, 0.35) if dynamic_propulsion else _aero.thrust
	var gamma := clampf((expected - drag) / weight, -0.29, 0.21)
	var feedback := clampf((cas_kt - v) * 0.009, -0.22, 0.20)
	var target_pitch := target_a + gamma + feedback + input * deg_to_rad(12.4)
	if _departing:
		# Acelerar para Vy sem apontar o nariz para a pista ao aliviar
		# o manche. A rotação no solo ainda depende do comando do piloto.
		var departure_pitch := deg_to_rad(11.9 + 2.5 * maxf(input, 0.0) + 13.0 * minf(input, 0.0))
		target_pitch = lerpf(departure_pitch, target_pitch, smoothstep(58.0, 69.0, _true_ias))
	target_pitch = clampf(target_pitch, -0.45, 0.46)
	var error := target_pitch - deg_to_rad(pitch_deg)
	var feed := Aero.trim_elevator(clampf(_aero.alpha, -0.25, 0.26), flaps)
	feed *= qs / (qs + maxf(0.0, _aero.thrust) * 1.55)
	return feed + 3.35 * error - 1.38 * omega.x


func _controls(dt: float, c: Dictionary) -> void:
	var pitch := clampf(c.get("pitch", 0.0), -1.0, 1.0)
	var roll := clampf(c.get("roll", 0.0), -1.0, 1.0)
	var yaw := clampf(c.get("yaw", 0.0), -1.0, 1.0)
	var trim := clampf(c.get("trim", 0.0), -1.0, 1.0)
	var brake := clampf(c.get("brake", 0.0), 0.0, 1.0)
	brake_l = 0.0 if failures.has(&"brake_l") else maxf(brake, clampf(c.get("brake_l", 0.0), 0.0, 1.0))
	brake_r = 0.0 if failures.has(&"brake_r") else maxf(brake, clampf(c.get("brake_r", 0.0), 0.0, 1.0))
	assisted = c.get("assisted", true)
	var e := _neutral + pitch
	var a := roll
	var r := yaw
	if (assisted or c.get("auto_rudder",false)) and not crashed:
		if assisted: e = _assisted_pitch(pitch, dt)
		var speed := maxf(8.0, -air_local.z)
		var level_bias := clampf(-_aero.force.x / (mass * Aero.G), -0.02, 0.02)
		var bank_error := deg_to_rad(38.0 * roll - bank_deg) + level_bias
		var trim_gain := 1.0
		if assisted and (perforation.w > 0.0 or hail_asymmetry > 0.0) and not detached[&"wing_l"]:
			# Conservar a resposta ao manche e o amortecimento da rolagem.
			# A correção de nível e a compensação automática são parciais.
			var opening := clampf(perforation.w * perforation.w / (METEOR_RADIUS * METEOR_RADIUS), 0.0, 1.0)
			var severity := maxf(opening, smoothstep(0.004, 0.023, hail_asymmetry))
			var near_level := 1.0 - smoothstep(10.0, 26.0, absf(bank_deg))
			bank_error = deg_to_rad(38.0 * roll - bank_deg * (1.0 - 0.78 * severity * near_level)) + level_bias
			trim_gain = 1.0 - 0.98 * severity
		var desired_rate := clampf(bank_error * 1.53, -0.70, 0.70)
		a = (1.35 * desired_rate + 0.35 * omega.z) / maxf(0.29, speed * 0.015)
		var slipstream := maxf(0.0, _aero.thrust) * (1.0 - 0.91 * smoothstep(25.0, 62.0, speed))
		var qs := 0.5 * rho * Aero.S * speed * speed
		var prop_roll := _aero.roll_torque if dynamic_propulsion else slipstream * 0.059
		a += prop_roll / (Aero.SEMI_ARM * qs * Aero.LIFT_SLOPE * Aero.AILERON_ALPHA)
		if absf(roll) < 0.01 and not on_ground and absf(bank_deg) < 3.0 and absf(yaw) < 0.05:
			_lateral_trim = clampf(_lateral_trim + bank_error * dt * 0.88 * trim_gain, -0.09 * trim_gain, 0.09 * trim_gain)
		else:
			_lateral_trim = move_toward(_lateral_trim, 0.0, dt * 0.06)
		a += _lateral_trim
		if not assisted:
			a = roll
			_lateral_trim = 0.
		var target_yaw := Aero.G * sin(deg_to_rad(bank_deg)) / speed
		r += clampf(1.4 * _aero.beta + 1.5 * (target_yaw + omega.y), -0.65, 0.65)
		r += slipstream * (0.044 + 0.46 * clampf(_aero.alpha, 0.0, 0.24)) / (Aero.TAIL_ARM * 0.063 * (qs + maxf(0.0, _aero.thrust) * 2.45))
		r += 0.11 * (a - _lateral_trim)
		if on_ground:
			if absf(yaw) < 0.05 and absf(roll) < 0.1:
				_nose_trim = clampf(_nose_trim + omega.y * dt * 0.86, -0.28, 0.28)
			else:
				_nose_trim = 0.0
			r = yaw + clampf(1.35 * omega.y + power * 0.022 + _nose_trim, -0.35, 0.35)
		else:
			_nose_trim = 0.0
		if _true_ias < 26.0:
			a = roll
	if failures.has(&"aileron"):
		a *= 0.16
	if failures.has(&"elevator"):
		e = _stuck_elevator
	e += 0.26 * trim
	elevator = move_toward(elevator, clampf(e, -1.0, 1.0), dt * 2.7)
	aileron = move_toward(aileron, clampf(a, -1.0, 1.0), dt * 3.0)
	rudder = move_toward(rudder, clampf(r, -1.0, 1.0), dt * 3.0)


func _overspeed_loads(dt: float) -> void:
	var excessive := maxf(0.0, _true_ias / 163.0 - 1.0)
	if excessive > 0.0:
		for wing in [_structure.left, _structure.right]:
			var joint := position + basis * Vector3(wing.side * 1.16, 0.86, 0.1)
			strike(wing.id, joint, dt * 1.9 * excessive * excessive, &"overload")
	if flaps > 0.1:
		var limit := 85.0 if flaps > 10.0 else 110.0
		if _true_ias > 1.16 * limit:
			fail(&"flaps")


func step(dt: float, controls: Dictionary) -> void:
	events.clear()
	if dt <= 0.0:
		return
	events.append_array(_pending)
	_pending.clear()
	time_s += dt
	impact *= exp(-dt * 5.5)
	_integrating = true
	if perforation.w > 0.0:
		_contacts._hydro.exchange(self, dt)
	_systems(dt, controls)
	if not detached.prop:
		prop_angle = fposmod(prop_angle - dt*TAU*rpm/60.,TAU)
	_controls(dt, controls)
	_aero.evaluate(self)
	_overspeed_loads(dt)
	var old_basis := basis
	var old_position := position
	var weight := mass * Aero.G
	var local_force := _aero.force
	var local_moment := _aero.moment
	_contacts.support(self, dt)
	local_force += _contacts.force
	local_moment += _contacts.moment
	load_g = local_force.y / weight
	var initial_spin := omega
	if offset_mass:
		_kick(local_force, local_moment, dt)
	else:
		velocity += (basis * local_force / mass + Vector3.DOWN * Aero.G) * dt
		var accel := (local_moment - omega.cross(omega * inertia)) / inertia
		omega += accel * dt
	_contacts.collide(self, old_position, old_basis, dt)
	_structure.advance(self, dt)
	_frame.advance(self, dt)
	_integrating = false
	# Wait until the structural impulse has propagated. The visual frame can
	# be several ticks later, or skipped entirely when seeking a recording.
	if not events.is_empty():
		for event in events:
			if event.type==&"detach" and not fragments.has(event.part):
				# A primeira ruptura troca o integrador neste mesmo passo.
				# Retirar a precessão livre explícita já incluída na previsão
				# de contato. O passo de Cayley a resolverá em cada novo corpo.
				if not offset_mass:
					omega += initial_spin.cross(initial_spin * inertia) / inertia * dt
				Balance.separate(self, event.part, Fragment.release(self,event.part,dt))
	for part in fragments:
		Fragment.advance(fragments[part],dt,env,soil,part)
	if offset_mass:
		_drift(dt)
	else:
		position += velocity * dt
		var rate := omega.length()
		if rate > 0.000001:
			var dq := Quaternion(omega / rate, rate * dt)
			basis = Basis((basis.get_rotation_quaternion() * dq).normalized())
	_read_state()
	var aerodynamic := not on_ground and cas_kt > 18.0
	stall_warning = aerodynamic and _aero.peak_alpha >= deg_to_rad(-4.1)
	stalled = aerodynamic and _aero.peak_alpha >= deg_to_rad(-0.9 if stalled else 0.0)
