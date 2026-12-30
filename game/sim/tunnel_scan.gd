# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Ensaio quase estático. Uma cópia da bancada garante que medir uma
## polar ou procurar um equilíbrio não desloque o ponto em observação.
const Tunnel := preload("res://sim/tunnel.gd")
const FIELDS := ["diameter","ref_area","ref_length","mass","cg","fuel_l","payload_kg","payload_arm",
	"azimuth","incidence","altitude","height","gravity","gas_mode","temperature","rho","pressure",
	"elevator","aileron","rudder","flap_angle","throttle","throttle_r","ignition","ignition_r",
	"mixture","jet_span","bore_center","valve","pump"]
var probe: Tunnel
var current := {}
var samples: Array[Dictionary] = []
var angles := PackedFloat64Array()
var best := -1
var _valves := PackedFloat64Array()


func _copy(source: Tunnel) -> void:
	probe = Tunnel.new()
	if source.generic: probe.generic = source.generic.probe_copy()
	if source.lifting: probe.lifting = source.lifting.probe_copy()
	for field in FIELDS: probe.set(field,source.get(field))
	probe.f.rotor.configure(source.f.rotor.rating,source.f.rotor.diameter,source.f.rotor.inertia)
	# A varredura congela a rajada no instante escolhido.
	probe.speed = source.speed if source.gust == 0. else source.wind.length()
	probe._configure_mount()
	probe.elapsed = source.elapsed
	probe.set_hole(source.bore_diameter)
	probe.set_drive(source.drive)
	for i in source.jets.size(): probe.jets[i].copy_specs(source.jets[i])
	if source.drive==Tunnel.PISTON:
		for field in ["rupture_s","flame_s","extinguished_s","interlock","motor_origin_s","carried_line","prop_damage","motor_faults"]:
			probe.set(field,source.get(field))
		for field in ["time_s","battery","volts","fire","line_source","exhaust_k","film_kg","line_flow_lps","ignition_s"]:
			probe.f.set(field,source.f.get(field))
		probe.f.damage.engine = source.f.damage.engine


func begin(source: Tunnel) -> void:
	current = source.snapshot()
	_valves.clear()
	for jet in source.jets: _valves.append(jet.fuel_valve)
	samples.clear()
	angles.clear()
	best = -1
	_copy(source)
	if source.generic and not source.lifting:
		for i in 61: angles.append(deg_to_rad(-90.+3.*i))
	else:
		for i in 81: angles.append(deg_to_rad(-14.+.5*i))


## Repetir a condição da marcação numa segunda malha já montada. A polar
## pode ter varrido a cópia inteira. Não reutilizar sua incidência, rotação
## ou temperaturas calculadas. Massa, CG e referências são da nova geometria.
func repeat_condition(target: Tunnel) -> void:
	if not target.generic or not probe or not probe.generic: return
	target.speed = current.wind_set_ms
	target.incidence = current.elevation_rad
	target.azimuth = current.azimuth_rad
	target.altitude = current.altitude_m
	target.height = current.ground_m
	target.gas_mode = current.gas_mode
	target.gravity = current.gravity
	target.temperature = current.temperature_k
	target.pressure = current.pressure_pa
	target.rho = current.rho
	target.gust = current.gust_ms
	target.period = current.period_s
	target.elapsed = current.elapsed_s
	target.f.time_s = target.elapsed
	target.aileron = current.aileron
	target.elevator = current.elevator
	target.rudder = current.rudder
	target.flap_angle = current.flap_rad
	target.throttle = current.throttle
	target.throttle_r = current.throttle_r
	target.ignition = bool(current.ignition)
	target.ignition_r = bool(current.ignition_r)
	target.jet_span = current.jet_span_m
	target.set_drive(current.drive)
	for i in target.jets.size():
		var jet := target.jets[i]
		jet.copy_specs(probe.jets[i])
		jet.spool = current["jet%d_n1" % (i+1)]
		jet.fuel_valve = _valves[i]
	target.evaluate()


func advance(count := 1) -> bool:
	for i in count:
		if samples.size() >= angles.size(): break
		probe.incidence = angles[samples.size()]
		probe.equilibrate()
		var row := probe.snapshot()
		samples.append(row)
		if row.drag_n > .01 and row.lift_n > 0.:
			if best < 0 or row.lift_n/row.drag_n > samples[best].lift_n/samples[best].drag_n:
				best = samples.size()-1
	return samples.size() == angles.size()


func _residual(x: Vector3) -> Vector3:
	probe.incidence = x.x
	probe.elevator = x.y
	probe.throttle = x.z
	probe.equilibrate()
	return Vector3(probe.balance,probe.moment.x,probe.force.z)


func trim(source: Tunnel) -> bool:
	# Equilíbrio longitudinal sobre o suporte, sem impor rolamento ou guinada.
	# A solução só é aplicada ao se atingir a tolerância nas três equações.
	if source.generic or source.drive!=Tunnel.PISTON or not source.ignition or source.fuel_l<=0. or source.mixture<=.075:
		return false
	if source.has_motor_fault(): return false
	if source.gust>0. or absf(source.azimuth)>1.e-5 or source.speed<1. or not source.valve or source.rupture_s>=0.: return false
	_copy(source)
	var x := Vector3(.04,.05,.74)
	const EPS := .001
	for i in 10:
		var y := _residual(x)
		if y.length() < .2:
			source.incidence = x.x
			source.elevator = x.y
			source.throttle = x.z
			source.equilibrate()
			return true
		var matrix := Basis((_residual(x+Vector3.RIGHT*EPS)-y)/EPS,
			(_residual(x+Vector3.UP*EPS)-y)/EPS,(_residual(x+Vector3.BACK*EPS)-y)/EPS)
		if absf(matrix.determinant())<.01: return false
		x -= matrix.inverse()*y
		if not x.is_finite(): return false
		x = x.clamp(Vector3(-.14,-1.,0.),Vector3(.24,1.,1.))
	return false
