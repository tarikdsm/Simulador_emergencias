# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Instrumentação passiva do ocupante. Medições em seis posições do
## assento do PT-SDV. Os desfechos são regras de jogo, não diagnósticos.
## Ver hipóteses, referências e ensaios em docs/piloto.md.
const Air := preload("res://sim/atmosphere.gd")
const Bay := preload("res://sim/engine_bay.gd")
const HEAD := 0
const NECK := 1
const CHEST := 2
const HIP := 3
const LEFT := 4
const RIGHT := 5
const COUNT := 6
const NAMES := ["Cabeça","Pescoço","Tórax","Pelve","Pé esquerdo","Pé direito"]
const AT := [Vector3(-.242,.545,-.064),Vector3(-.242,.421,-.036),Vector3(-.235,.220,-.056),
	Vector3(-.235,-.056,-.041),Vector3(-.328,-.358,-.734),Vector3(-.142,-.358,-.734)]
# Tempo de resposta do conjunto assento, cintos e parte do corpo em s.
const TAU_S := [.019,.016,.014,.010,.009,.009]
const RESPONSE := [1.-exp(-1./(120.*TAU_S[0])),1.-exp(-1./(120.*TAU_S[1])),
	1.-exp(-1./(120.*TAU_S[2])),1.-exp(-1./(120.*TAU_S[3])),
	1.-exp(-1./(120.*TAU_S[4])),1.-exp(-1./(120.*TAU_S[5]))]
const INJURY_LEVEL := .18
const HEAD_SCALE := 1000.0
const NECK_G := 85.0
const CHEST_G := 60.0
const HIP_G := 120.0
const SHIELD := [.83,.66,.53,.38,1.,1.]
const AIR_O2 := .20946
const MAX_EVENTS := 24
const PRESSURES := [16000.,18750.,23840.,30090.,32900.,37600.,42700.,50500.,60000.]
const OXY_RATE := [1./10.5,1./17.5,1./45.,1./90.,1./165.,1./240.,1./600.,1./1500.,0.]
const STANDARD_K := 305.15
enum State { WELL, STRESSED, INJURED, UNCONSCIOUS, DEAD }
enum Cause { NONE, LOAD, IMPACT, OXYGEN, SMOKE, HEAT, SUBMERGED, COLD }
enum Event { OVERLOAD, INJURY, BURN, LOW_O2, FUMES, UNDERWATER, LOST, AWAKE, DEATH, COLD }
const STATUS := ["Normal","Sob estresse","Ferido","Inconsciente","Morto"]
const CAUSES := ["","Carga sustentada","Impacto","Falta de O₂","Fumaça","Calor","Submersão","Frio"]
const EVENTS := ["Carga sustentada","Trauma por impacto","Queimadura","O₂ reduzido","Exposição à fumaça",
	"Rosto submerso","Desmaio","Recobrou a consciência","Morte","Exposição ao frio"]
# g em X, Y, Z no corpo e temperatura superficial em K.
var sensors := PackedVector4Array()
# g máximo, tempo do máximo, temperatura máxima em K e dose térmica.
var peaks := PackedVector4Array()
var history := PackedVector4Array() # segundo, evento, causa e região (-1 para o conjunto)
var state := State.WELL
var cause := Cause.NONE
var trauma := 0.
var head_index := 0.
var chest_25 := 0.
var neck_force_n := Vector3.ZERO
var neck_peak_n := 0.
var neck_moment_nm := 0.
var neck_peak_nm := 0.
var cabin_pa := Air.P0
var cabin_k := Air.T0
var oxygen_pa := Air.P0*AIR_O2
var smoke_mg_m3 := 0.
var heat_w_m2 := 0.
var peak_k := Air.T0
var peak_smoke := 0.
var min_pa := Air.P0
var min_oxygen_pa := Air.P0*AIR_O2
var min_axial := 1.
var max_axial := 1.
var overload := 0.
var deprivation := 0.
var fumes := 0.
var immersion := 0.
var cold := 0.
var burn_mask := 0
var blackout_count := 0
var blackout_s := 0.
var last_loss_s := -1.
var first_loss_s := -1.
var death_s := -1.
var exposure_s := 0.
var _previous_v := Vector3.ZERO
var _previous_w := Vector3.ZERO
var _previous_R := Basis.IDENTITY
var _head := Vector4.ZERO
var _chest := Vector3.ZERO
var _recovery_s := 0.
var _depleted := 0.
var _recorded := 0


## Leitura sob demanda. O pulso atual pode ser menor que o máximo
## histórico. Não há estado adicional no avião ou na gravação.
class Pulse:
	var score := 0.0
	var region := -1
	var samples := 0

	static func head_value(window: Vector4, dt: float, detail: Pulse = null) -> float:
		# Até quatro amostras, 33,33 ms a 120 Hz. Indicador de jogo
		# inspirado no HIC. Não equivale ao ensaio de homologação.
		var sum_ := 0.0
		var peak := 0.0
		for j in 4:
			sum_ += window[j]
			var duration := dt * (j + 1)
			if duration > .036001: break
			var value := duration * pow(sum_ / (j + 1.0), 2.5)
			if value > peak:
				peak = value
				if detail: detail.samples = j + 1
		return peak

	func _consider(i: int, value: float, count: int) -> void:
		if value <= score: return
		score = value
		region = i
		samples = count

	func measure(head: Vector4, neck_g: float, chest: Vector3, hip_g: float, dt: float) -> void:
		samples = 0
		score = head_value(head, dt, self) / HEAD_SCALE
		region = HEAD if score > 0.0 else -1
		_consider(NECK, pow(neck_g / NECK_G, 2.0), 1)
		var mean := (chest.x + chest.y + chest.z) / 3.0
		_consider(CHEST, pow(mean / CHEST_G, 2.0), 3)
		_consider(HIP, pow(hip_g / HIP_G, 2.0), 1)


func inspect_pulse(result: Pulse, dt: float) -> void:
	if head_index == 0.0 and chest_25 == 0.0 and trauma == 0.0:
		result.score = 0.0
		result.region = -1
		result.samples = 0
		return
	result.measure(_head, acceleration(NECK).length(), _chest, acceleration(HIP).length(), dt)


func reset(f) -> void:
	sensors.resize(COUNT)
	peaks.resize(COUNT)
	history.clear()
	_previous_v = f.velocity
	_previous_w = f.omega
	_previous_R = f.basis
	state = State.WELL
	cause = Cause.NONE
	trauma = 0.
	head_index = 0.
	chest_25 = 0.
	neck_force_n = Vector3.ZERO
	neck_peak_n = 0.
	neck_moment_nm = 0.
	neck_peak_nm = 0.
	cabin_pa = f._pressure()
	cabin_k = f.air_temperature()
	oxygen_pa = AIR_O2*cabin_pa
	smoke_mg_m3 = 0.
	heat_w_m2 = 0.
	peak_k = cabin_k
	min_pa = cabin_pa
	min_oxygen_pa = oxygen_pa
	peak_smoke = 0.
	overload = 0.
	deprivation = 0.
	fumes = 0.
	immersion = 0.
	cold = 0.
	burn_mask = 0
	blackout_count = 0
	blackout_s = 0.
	last_loss_s = -1.
	first_loss_s = -1.
	death_s = -1.
	exposure_s = 0.
	_recovery_s = 0.
	_depleted = 0.
	_recorded = 0
	var load_: Vector3 = f.basis.transposed()*Vector3.UP*(f.gravity/Air.G)
	_head = Vector4.ONE*load_.length()
	_chest = Vector3.ONE*load_.length()
	min_axial = load_.y
	max_axial = load_.y
	for i in COUNT:
		sensors[i] = Vector4(load_.x,load_.y,load_.z,STANDARD_K)
		peaks[i] = Vector4(load_.length(),0.,STANDARD_K,0.)


func acceleration(i: int) -> Vector3:
	var a := sensors[i]
	return Vector3(a.x,a.y,a.z)


func _event(time: float, type: Event, why: Cause, where := -1) -> void:
	# Reservar o primeiro evento de cada exposição, sem repetir a cada
	# quadro de uma manobra. Desmaios e recuperações admitem recorrência.
	if type!=Event.LOST and type!=Event.AWAKE and type!=Event.BURN:
		if _recorded & (1<<type): return
		_recorded |= 1<<type
	if history.size()>=MAX_EVENTS: history.remove_at(1)
	history.append(Vector4(time,type,why,where))


func _cabin(f, dt: float, burned_kg: float) -> void:
	# Cabine sem pressurização. Modelo concentrado para ar e revestimento.
	cabin_pa = f._pressure()
	min_pa = minf(min_pa,cabin_pa)
	var ambient: float = f.air_temperature()
	var vent := .032+minf(120.,f.air_local.length())*.00145+.11*float(f.damage.fuselage)
	var penetration := clampf(.025+.48*f.damage.engine+.26*f.damage.fuselage,0.,.66)
	var released := burned_kg*Bay.HEAT_VALUE/dt
	var ingress := penetration*burned_kg
	var air_mass := maxf(.15,cabin_pa*3.2/(Air.R*cabin_k))
	var purge := exp(-vent*dt)
	# A fuligem é um marcador de fumaça. Déficit de oxigênio em fração
	# molar aproximada, com 3,45 kg de O₂ consumidos por kg de combustível.
	smoke_mg_m3 = smoke_mg_m3*purge+ingress*(.032*1.e6/3.2)
	_depleted = minf(AIR_O2,_depleted*purge+3.45*ingress*.905/air_mass)
	oxygen_pa = cabin_pa*(AIR_O2-_depleted)
	peak_smoke = maxf(smoke_mg_m3,peak_smoke)
	var transfer := 65.+vent*1005.*air_mass
	var heat := released*(.012+.21*penetration)
	cabin_k += (ambient+heat/transfer-cabin_k)*(1.-exp(-dt*transfer/(4700.+1005.*air_mass)))
	peak_k = maxf(peak_k,cabin_k)
	heat_w_m2 = released*(.006+.093*penetration)
	if f.in_water:
		var face: Vector3 = f.position+f.basis*AT[HEAD]
		if f.env.surface(face.x,face.z)==&"water" and face.y<f.env.ground(face.x,face.z):
			oxygen_pa = 0.
			immersion += dt
			if immersion>.5 and state!=State.DEAD: _event(f.time_s,Event.UNDERWATER,Cause.SUBMERGED)
		else: immersion = 0.
	else: immersion = 0.
	min_oxygen_pa = minf(min_oxygen_pa,oxygen_pa)


func _measure(f,dt: float) -> void:
	# v(r) = v(O) + R(ω×r). Medir no referencial atual a variação da
	# velocidade do ponto no mundo, descontada a gravidade local.
	var inv: Basis = f.basis.transposed()
	var rotate := inv*_previous_R
	var base: Vector3 = inv*(f.velocity-_previous_v+Vector3.UP*f.gravity*dt)
	var rate := 1./(dt*Air.G)
	var contact := 0.
	var where := -1
	var hot := 0.
	var omega: Vector3 = f.omega
	var at: float = f.time_s
	var fixed := absf(dt-1./120.)<1.e-10
	var target := STANDARD_K+.31*(cabin_k-293.15)
	for i in COUNT:
		var r: Vector3 = AT[i]
		var g: Vector3 = (base+omega.cross(r)-rotate*_previous_w.cross(r))*rate
		var k: float = RESPONSE[i] if fixed else 1.-exp(-dt/TAU_S[i])
		var prev := sensors[i]
		var value := Vector3(prev.x,prev.y,prev.z).lerp(g,k)
		var peak := peaks[i]
		var magnitude := value.length()
		if magnitude>peak.x:
			peak.x = magnitude
			peak.y = at
		var temp := prev.w
		var flux: float = SHIELD[i]*heat_w_m2
		temp += dt*((target-temp)/57.+flux/3350.)
		peak.z = maxf(peak.z,temp)
		if temp>317.15 and state!=State.DEAD:
			peak.w += dt*minf(4.,.032*pow(2.,(temp-317.15)*.20))
			if peak.w>=1. and not (burn_mask & (1<<i)):
				burn_mask |= 1<<i
				_event(at,Event.BURN,Cause.HEAT,i)
		if i<=CHEST: hot = maxf(hot,peak.w)
		sensors[i] = Vector4(value.x,value.y,value.z,temp)
		peaks[i] = peak
		# Cada janela termina neste passo. Os picos históricos ficam no
		# registro, sem mascarar um segundo choque depois da recuperação.
		var index := 0.
		if i==HEAD:
			_head = Vector4(magnitude,_head.x,_head.y,_head.z)
			neck_force_n = value*(4.5*Air.G)
			var offset: Vector3 = AT[HEAD]-AT[NECK]
			neck_moment_nm = offset.cross(neck_force_n).length()
			neck_peak_n = maxf(neck_peak_n,neck_force_n.length())
			neck_peak_nm = maxf(neck_peak_nm,neck_moment_nm)
			var pulse := Pulse.head_value(_head,dt)
			head_index = maxf(head_index,pulse)
			index = pulse/HEAD_SCALE
		elif i==NECK:
			index = pow(magnitude/NECK_G,2.)
		elif i==CHEST:
			_chest = Vector3(magnitude,_chest.x,_chest.y)
			var mean := (_chest.x+_chest.y+_chest.z)/3.
			chest_25 = maxf(chest_25,mean)
			index = pow(mean/CHEST_G,2.)
			min_axial = minf(min_axial,value.y)
			max_axial = maxf(max_axial,value.y)
		elif i==HIP:
			index = pow(magnitude/HIP_G,2.)
		if index>contact:
			contact = index
			where = i
	_previous_v = f.velocity
	_previous_w = omega
	_previous_R = f.basis
	if state==State.DEAD: return
	trauma = maxf(trauma,contact)
	if contact>=INJURY_LEVEL: _event(f.time_s,Event.INJURY,Cause.IMPACT,where)
	if contact>=3.4: _die(f.time_s,Cause.IMPACT,where)
	elif contact>=1.: _pass_out(f.time_s,Cause.IMPACT,where)
	if state!=State.DEAD and hot>=18.: _die(f.time_s,Cause.HEAT)


static func oxygen_rate(partial_pa: float) -> float:
	var p := partial_pa/AIR_O2
	if p>=PRESSURES[-1]: return 0.
	if p<=PRESSURES[0]: return OXY_RATE[0]
	var i := PRESSURES.bsearch(p)
	return lerpf(OXY_RATE[i-1],OXY_RATE[i],inverse_lerp(PRESSURES[i-1],PRESSURES[i],p))


func _die(time: float, why: Cause, where := -1) -> void:
	state = State.DEAD
	cause = why
	death_s = time
	_event(time,Event.DEATH,why,where)


func _pass_out(time: float, why: Cause, where := -1) -> void:
	_recovery_s = maxf(_recovery_s,15. if why==Cause.IMPACT else 7.)
	if state==State.UNCONSCIOUS: return
	state = State.UNCONSCIOUS
	cause = why
	last_loss_s = time
	if first_loss_s<0.: first_loss_s = time
	blackout_count += 1
	_event(time,Event.LOST,why,where)


func _response(time: float, dt: float) -> void:
	var axial := sensors[CHEST].y
	var excess := maxf(axial-3.5,-axial-2.25)
	var hypoxia := oxygen_rate(oxygen_pa)
	var inhale := maxf(0.,smoke_mg_m3-4.)/1800.
	var chilling := maxf(0.,278.15-sensors[HEAD].w)/400.
	overload = minf(1.2,overload+dt*minf(.21,.067*excess)) if excess>0. else maxf(0.,overload-.14*dt)
	deprivation = minf(1.2,deprivation+dt*hypoxia) if hypoxia>0. else maxf(0.,deprivation-.064*dt)
	fumes = minf(1.2,fumes+dt*inhale) if inhale>0. else maxf(0.,fumes-.026*dt)
	cold = minf(1.2,cold+dt*chilling) if chilling>0. else maxf(0.,cold-.015*dt)
	if overload>=.25: _event(time,Event.OVERLOAD,Cause.LOAD)
	if deprivation>=.10 and immersion==0.: _event(time,Event.LOW_O2,Cause.OXYGEN)
	if fumes>=.10: _event(time,Event.FUMES,Cause.SMOKE)
	if cold>=.10: _event(time,Event.COLD,Cause.COLD)
	var stress := maxf(maxf(overload,deprivation),maxf(fumes,cold))
	var reason := Cause.LOAD if stress==overload else (Cause.SMOKE if stress==fumes else Cause.COLD)
	if stress==deprivation: reason = Cause.SUBMERGED if immersion>0. else Cause.OXYGEN
	if stress>=1.:
		_pass_out(time,reason)
		exposure_s += dt
		if exposure_s>=145.: _die(time,reason)
	else:
		exposure_s = maxf(0.,exposure_s-dt*.35)
		_recovery_s = maxf(0.,_recovery_s-dt)
	if state==State.DEAD: return
	if state==State.UNCONSCIOUS:
		if _recovery_s>0. or stress>=.4: return
		_event(time,Event.AWAKE,cause)
	if burn_mask or trauma>=INJURY_LEVEL:
		state = State.INJURED
		cause = Cause.HEAT if burn_mask else Cause.IMPACT
	elif stress>=.10:
		state = State.STRESSED
		cause = reason
	else:
		state = State.WELL
		cause = Cause.NONE


func advance(f,dt: float,burned_kg: float) -> void:
	# O evento detectado neste passo tem a hora do fim do intervalo.
	# Contar de um instante de perda de consciência ao de retorno ou morte.
	if state==State.UNCONSCIOUS: blackout_s += dt
	_cabin(f,dt,burned_kg)
	_measure(f,dt)
	if state!=State.DEAD: _response(f.time_s,dt)




## O arquivo local só pode restaurar séries finitas, regiões e estados
## conhecidos. A verificação de tipo é feita antes em Archive._valid.
static func valid_field(key: StringName,value: Variant) -> bool:
	if key==&"state": return value>=0 and value<STATUS.size()
	if key==&"cause": return value>=0 and value<CAUSES.size()
	if key==&"burn_mask": return value>=0 and value<(1<<COUNT)
	if value is float: return is_finite(value)
	if value is Vector3 or value is Vector4 or value is Basis: return value.is_finite()
	match key:
		&"history":
			if value.size()>MAX_EVENTS: return false
			var prev := 0.
			for e in value:
				if not e.is_finite() or e.x<prev: return false
				if e.y<0 or e.y>=EVENTS.size() or e.y!=floorf(e.y): return false
				if e.z<0 or e.z>=CAUSES.size() or e.z!=floorf(e.z): return false
				if e.w< -1 or e.w>=COUNT or e.w!=floorf(e.w): return false
				prev = e.x
		&"sensors",&"peaks":
			if value.size()!=COUNT: return false
			for v in value:
				if not v.is_finite(): return false
	return true
