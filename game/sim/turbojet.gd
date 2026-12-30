# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Turbojato didático de eixo simples. Cada instância guarda sua própria
## rotação, instalação, vazão e estado térmico. Bocal convergente fixo.
const Air := preload("res://sim/atmosphere.gd")
const GAMMA := 1.4
const EXPONENT := (GAMMA - 1.0) / GAMMA
const CP := Air.R / EXPONENT
const LHV := 43.e6
const CHOKE := 1.0 / pow(1.2, 1.0 / EXPONENT)
const VALVE_TRAVEL_S := 0.18
# Uma só seção de saída para a geometria da bancada e para o fluxo.
const LIP_Z := .762
const LIP_LENGTH := .035
const EXIT_Z := LIP_Z+.5*LIP_LENGTH
const INTAKE_Z := -.51
const INTAKE_LENGTH := .075
const INLET_RADIUS := .21
const INLET_Z := INTAKE_Z-.5*INTAKE_LENGTH
const BASE_AREA := .008
const BASE_RADIUS := sqrt(BASE_AREA/PI)
var arm := Vector3.ZERO
var offset := Vector3.ZERO
var axis := Vector3.FORWARD
var area_m2 := BASE_AREA
var pressure_ratio := 4.6
var turbine_limit_k := 1190.0
var response_s := 1.3
var target := 0.0
var running := true
var spool := 0.0
var fuel_valve := 1.0
var air_kg_s := 0.0
var fuel_kg_s := 0.0
var exhaust_k := 0.0
var exit_ms := 0.0
var exit_pa := 0.0
var gross_n := 0.0
var ram_n := 0.0
var pressure_n := 0.0
var thrust_n := 0.0
var reaction := Vector3.ZERO
var choked := false


func _init(position := Vector3.ZERO, direction := Vector3.FORWARD, area := BASE_AREA) -> void:
	arm = position
	axis = direction.normalized() if direction.length_squared() > 1.e-6 else Vector3.FORWARD
	area_m2 = maxf(1.e-5,area)


func outlet() -> Vector3:
	return arm-axis*EXIT_Z


func inlet() -> Vector3:
	return arm-axis*INLET_Z


func nozzle_radius() -> float:
	return sqrt(area_m2/PI)


func copy_specs(other: RefCounted) -> void:
	area_m2 = other.area_m2
	axis = other.axis
	offset = other.offset
	pressure_ratio = other.pressure_ratio
	turbine_limit_k = other.turbine_limit_k
	response_s = other.response_s


func heading() -> float:
	return atan2(axis.x,-axis.z)


func aim(elevation: float,azimuth: float) -> void:
	axis = Vector3.FORWARD.rotated(Vector3.RIGHT,elevation).rotated(Vector3.UP,-azimuth)


func demand() -> float:
	return lerpf(0.39,1.0,sqrt(clampf(target,0.,1.))) if running else 0.0


func equilibrate() -> void:
	spool = demand()
	fuel_valve = 1. if running else 0.


func advance(dt: float) -> void:
	# Comando de corte e fechamento físico não são simultâneos.
	fuel_valve = move_toward(fuel_valve,1. if running else 0.,dt/VALVE_TRAVEL_S)
	var rate := response_s if demand()>spool else 0.68*response_s
	spool = lerpf(spool,demand(),1.-exp(-dt / maxf(rate,.01)))


func evaluate(air_velocity: Vector3, p: float, t: float) -> Vector3:
	# A admissão conserva a entalpia total do ar captado. Só o avanço
	# recupera pressão dinâmica. Incidência lateral ou reversa gera perda.
	var axial := air_velocity.dot(axis)
	var forward := maxf(0.0,axial)
	var incidence_ms := (air_velocity-axis*forward).length()
	var recovery := 1.0 - 0.15 * smoothstep(5.,65.,incidence_ms)
	var inlet_t := t + air_velocity.length_squared() / (2.0*CP)
	var ram_t := t + forward*forward / (2.0*CP)
	var inlet_p := p * pow(ram_t/t,1./EXPONENT) * recovery
	var ratio := 1.0 + (pressure_ratio - 1.0) * spool * spool
	var compressor_t := inlet_t * (1.0 + (pow(ratio,EXPONENT)-1.0) / 0.78)
	var heat := clampf(spool,0.,1.) * smoothstep(0.,1.,fuel_valve)
	var burner_t := lerpf(compressor_t,turbine_limit_k,heat)
	var fuel_ratio := maxf(0., CP*(burner_t-compressor_t) / (0.97*LHV-CP*burner_t))
	# A turbina paga o trabalho do compressor. Queda de pressão da câmara
	# cresce com a vazão e a potência entregue ao eixo tem perdas mecânicas.
	var turbine_t := burner_t - (compressor_t-inlet_t) / (0.98*(1.+fuel_ratio))
	var turbine_ratio := pow(maxf(0.01,1.0-(1.-turbine_t/burner_t)/0.82),1./EXPONENT)
	var turbine_p := inlet_p * ratio * (1.-0.045*spool) * turbine_ratio
	choked = CHOKE*turbine_p>=p
	exit_pa = maxf(p,CHOKE*turbine_p)
	exhaust_k = turbine_t * pow(minf(1.,exit_pa / turbine_p),EXPONENT)
	exit_ms = sqrt(maxf(0.0,2.*CP*(turbine_t-exhaust_k)))
	var efflux := area_m2 * exit_ms * exit_pa / (Air.R*exhaust_k)
	air_kg_s = efflux / (1.0+fuel_ratio)
	fuel_kg_s = air_kg_s*fuel_ratio
	gross_n = efflux*exit_ms
	ram_n = air_kg_s*axial
	pressure_n = area_m2*(exit_pa-p)
	thrust_n = gross_n - ram_n + pressure_n
	# O escape é axial. A parcela de admissão acompanha o vento no corpo,
	# inclusive quando a tomada precisa desviar ou inverter o fluxo.
	reaction = axis*(gross_n+pressure_n) - air_velocity*air_kg_s
	return reaction
