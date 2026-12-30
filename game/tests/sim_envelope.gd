# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
const Flight := preload("res://sim/flight.gd")
const Air := preload("res://sim/atmosphere.gd")
const Env := preload("res://tests/sim_env.gd")
const Sortie := preload("res://play/sortie.gd")
const Checkpoint := preload("res://play/checkpoint.gd")
const DT := 1.0 / 120.0
var checks := 0
var errors := 0


func _init() -> void:
	_maneuvers()
	_loading()
	_atmosphere()
	_launch()
	_fire()
	print("ENVELOPE checks=%d failures=%d" % [checks,errors])
	quit(int(errors > 0))


func _check(ok: bool, name_: String) -> void:
	checks += 1
	if ok: return
	errors += 1
	if errors <= 10: printerr("FAIL ",name_)


func _maneuvers() -> void:
	var f := Flight.new(Env.new())
	for assist in [false,true]:
		for controls in [Vector3(1,0,0),Vector3(.83,.5,0),Vector3(.6,.67,1)]:
			f.reset(Vector3(0,1400,0),64.0 if assist else 85.0)
			var cmd := {"pitch":controls.x,"roll":controls.y,"yaw":controls.z,"throttle":1.0,"assisted":assist}
			var duration := 20 if assist else 10
			var min_gs := INF
			var peak := 0.0
			var residual := 0.0
			var stall := false
			for tick in (duration+8)*120:
				if tick == duration*120:
					cmd = {"assisted":assist,"throttle":1.0}
				var v := f.velocity
				var pose := f.basis
				f.step(DT,cmd)
				var delta := (pose * f._aero.force / f.mass + Vector3.DOWN*f.gravity)*DT
				residual = maxf(residual, (f.velocity-v-delta).length())
				min_gs = minf(f.gs_kt,min_gs)
				peak = maxf(peak,absf(f.aoa_deg))
				stall = stall or f.stalled
			print("PULL assisted=",assist," cmd=",controls," GS_min=%.3f alpha_max=%.2f residual=%.8f" % [min_gs,peak,residual])
			_check(residual < 1.e-5 and not f.crashed, "impulso em voo sem contato")
			if assist:
				_check(min_gs>48. and peak<18. and absf(f.bank_deg)<6., "recuperação assistida")
			elif controls == Vector3.RIGHT:
				_check(stall and peak<40. and min_gs>15. and not f.stalled,"estol manual sem cambalhota")
	# A direção do nariz não fixa a direção do impulso linear.
	f.reset(Vector3.UP * 1000.,80.)
	f.velocity = Vector3.DOWN * 10.
	f._read_state()
	f.step(DT,{"assisted":false})
	_check(f.gs_kt<.1, "sem piso para velocidade de solo")
	for sign_ in [-1.,1.]:
		f.reset(Vector3.UP*800.,80.)
		f.velocity = Vector3.UP * sign_ * 35.
		f.elevator = -sign_
		f._read_state()
		f._aero.evaluate(f)
		_check(f._aero.moment.x*sign_ > 0. and f._aero.force.dot(f.air_local)<0.,"pressão na cauda")


func _loading() -> void:
	var f := Flight.new(Env.new())
	var max_error := 0.
	for fuel in [0.,50.,120.,200.6]:
		for arm in [Vector3.ZERO, Vector3(.45,.2,-.7),Vector3(-.4,.1,1.35)]:
			_check(f.set_payload(85.,arm),"admissão da carga")
			f.reset(Vector3.UP * 500.,82.,0.,0.,0,fuel)
			var expected: float = Flight.FIXED_MASS + .72*fuel + 85.
			var error: float = (f.cg_local*expected-arm*85.).length()
			max_error = maxf(max_error,error)
			_check(absf(f.mass-expected)<1.e-5 and error<2.e-5, "primeiro momento")
			var force := Vector3.UP * (expected*f.gravity)
			var old := f.cg_velocity()
			f._kick(force,f.cg_local.cross(force),DT)
			_check(f.omega.is_zero_approx() and f.cg_velocity().distance_to(old + (f.basis*force/expected+Vector3.DOWN*f.gravity)*DT)<1.e-5,"momento em C")
			var critical := sqrt(2.*expected*f.gravity/(Air.RHO0*Flight.Aero.S*Flight.Aero.max_cl(0.)))
			_check(critical>25. and critical<29., "estol por peso")
	_check(not f.set_payload(-1.,Vector3.ZERO) and not f.set_payload(80.,Vector3.INF),"carga inválida")
	print("LOAD first_moment_max=%.8f" % max_error)


func _atmosphere() -> void:
	var f := Flight.new(Env.new())
	for h in [-500.,0.,750.,6000.,11000.]:
		var p := Air.standard_pressure(h)
		var t := Air.standard_temperature(h)
		_check(absf(p - Air.standard_density(h)*Air.R*t) < 1.e-6,"equação de estado ISA")
		for gravity in [1.62,Air.G,19.6]:
			var profile := {"p":p,"t":t,"h":h,"g":gravity}
			_check(f.configure_air(profile),"perfil")
			_check(absf(f.density_at(h)*Air.R*t-p)<.0001 and f.density_at(h+5.)<=f.density_at(h),"perfil hidrostático")
			f.reset(Vector3.UP*125.,76.)
			_check(absf(f.ias_kt-76.)<.01,"CAS inicial")
			var v := f.velocity
			f._kick(Vector3.ZERO,Vector3.ZERO,DT)
			_check(absf(f.velocity.y-v.y+gravity*DT)<1.e-6, "aceleração de queda livre")
	_check(not f.configure_air({"g":0.0}) and f.configure_air({}) and f.gravity==Air.G, "rejeita e restaura perfil")


func _launch() -> void:
	var s := Sortie.new(Sortie.Region.new())
	var highest := 0.
	for profile in [{},{"h":850.,"g":5.,"p":82000.,"t":287.15},
			{"h":-500.,"g":25.,"p":12000.,"t":180.},{"h":11000.,"g":25.,"p":180000.,"t":180.}]:
		s.free_air = profile
		for i in s.LOCATIONS.size():
			s.origin = i
			var here := s.free_position()
			var preview := s.free_preview()
			s.begin(0)
			_check(here==s.f.position and absf(preview.h-s.f.alt_ft*Flight.Aero.FT)<.0001,"ponto de partida")
			_check(preview.p==s.f._pressure() and preview.rho==s.f.rho and preview.t==s.f.air_temperature(),"referência local")
			if i in [1,2,3]:
				_check(absf(preview.tas-s.f.air_local.length())<.0001 and absf(s.f.ias_kt-s.custom_speed)<.001,"velocidade real no início")
				if profile.get("g")==25.: _check(preview.outside,"aviso de extrapolação")
				highest = maxf(highest,preview.mach)
			else: _check(preview.tas==0. and s.f.velocity==Vector3.ZERO,"parado no solo")
	print("PREVIEW 28 partidas, Mach inicial máximo %.5f" % highest)
	if "completo" not in OS.get_cmdline_user_args(): return
	var peak := 0.
	var peak_g := 0.
	for g in [.5,Air.G,25.]:
		for p in [12000.,180000.]:
			for temp in [180.,370.]:
				for h in [-500.,11000.]:
					for kt in [0.,85.]:
						var f := Flight.new(Env.new())
						_check(f.configure_air({"p":p,"t":temp,"h":h,"g":g}),"atmosfera limite")
						f.reset(Vector3.UP*1400.,kt)
						for tick in 1440:
							f.step(DT,{"assisted":true,"throttle":1.})
							peak = maxf(peak,f.velocity.length())
							peak_g = maxf(peak_g,absf(f.load_g))
						_check(f.velocity.is_finite() and f.position.is_finite() and f.basis.is_finite()
							and f.omega.is_finite() and is_finite(f.rpm) and is_finite(f.exhaust_k)
							and f.fire==0. and not f.crashed,"12 segundos de ensaio fora do envelope")
	print("EXTREMES 48 testes, maior velocidade %.4f m/s, maior carga %.4f g" % [peak,peak_g])


func _fire() -> void:
	var f := Flight.new(Env.new())
	for case_ in ["sem combustível","válvula","mistura","bomba","frio","íntegro","tanque"]:
		f.reset(Vector3.UP*1000.,0. if case_=="frio" else 88.)
		var cmd := {"fuel":case_!="válvula","mixture":0. if case_=="mistura" else 1.}
		if case_=="sem combustível": f.fuel_l = 0.
		if case_=="bomba": f.fail(&"pump")
		if case_=="tanque": f.fail(&"fuel_leak")
		if case_ not in ["íntegro","tanque"]: f.fail(&"fire")
		_check(f.fire==0. and not f.failures.has(&"fire"), "sem atalho de ignição")
		var peak := 0.0
		for tick in (60 if case_=="íntegro" else 4)*120:
			f.step(DT,cmd)
			peak = maxf(peak,f.fire)
		_check(peak==0.,"sem fogo no caso "+case_)
		if case_=="frio": _check(f.line_flow_lps>0. and f.exhaust_k<f.EngineBay.HOT_K, "escape frio")
	var s := Sortie.new(Sortie.Region.new())
	s.begin(6)
	var frame := Checkpoint.new()
	frame.attach(s)
	for tick in 619: s.step(DT,{})
	_check(s.f.line_flow_lps>0. and s.f.film_kg>0. and s.f.fire==0., "película antes das chamas")
	var saved := frame.capture()
	var result: PackedByteArray
	for i in 2:
		frame.restore(saved)
		var start := s.f.fuel_l
		var spent := 0.
		for tick in 900:
			s.step(DT,{"fuel":tick<420})
			spent += (s.f.line_flow_lps + s.f.fuel_flow_lph/3600.) * DT
		_check(absf(start-s.f.fuel_l-spent)<1.e-8,"balanço da linha")
		_check(s.f.fire==0. and s.f.damage.engine>0. and s.events.size()==3,"ignição e extinção")
		if i: _check(result==var_to_bytes(frame.capture()),"retomada térmica")
		result = var_to_bytes(frame.capture())
	print("BAY ",s.events)
	f.reset(Vector3.UP*500.,80.)
	f.impact_external(&"engine",f.position,.5,&"tree")
	for tick in 120: f.step(DT,{})
	_check(f.fire>0. and f.line_source==&"impact","cofre rompido por impacto")
	f.in_water = true
	f._systems(DT,{})
	_check(f.fire==0. and f.line_flow_lps==0., "imersão")
