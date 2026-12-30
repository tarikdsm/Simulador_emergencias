# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Ensaios do sistema completo (avião, rotor, líquidos e fragmentos).
## Não se aplica aceleração externa no instante da transferência.
const Flight := preload("res://sim/flight.gd")
const Piece := preload("res://sim/fragment.gd")
const Contacts := preload("res://sim/contact.gd")
const Balance := preload("res://sim/mass_balance.gd")
const Audit := preload("res://tests/sim_balance_audit.gd")
const Env := preload("res://tests/sim_env.gd")
const DT := 1./120.
const G := 9.80665
const HOLE := Vector3(-4.12,.89,.11)
var rng := RandomNumberGenerator.new()
var checks := 0
var failures := 0
var max_s := 0.
var max_p := 0.
var max_h := 0.
var max_e := 0.


func _initialize() -> void:
	rng.seed = 219331
	_masks()
	_orders()
	_tanks()
	_modes()
	_water()
	_impulses()
	_free_body()
	_wing()
	_rotor()
	print("INERTIA checks=%d failures=%d" % [checks,failures])
	quit(mini(1,failures))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures <= 12: printerr("FAIL ", label)


func _vector(limit: float) -> Vector3:
	return Vector3(rng.randf_range(-limit,limit), rng.randf_range(-limit,limit),
			rng.randf_range(-limit,limit))


func _physical(i: Basis) -> bool:
	# K é o segundo momento da distribuição de massa. A positividade de K
	# também testa as desigualdades triangulares dos momentos principais.
	var half := .5 * (i.x.x+i.y.y+i.z.z)
	var k := Basis(Vector3.RIGHT*half - i.x, Vector3.UP*half - i.y, Vector3.BACK*half - i.z)
	return i.is_finite() and i.is_equal_approx(i.transposed()) and k.x.x>0. and \
			k.x.x*k.y.y-k.y.x*k.x.y>0. and k.determinant()>0.


func _masks() -> void:
	var f := Flight.new(Env.new())
	var ids := Piece.PIVOTS.keys()
	var count := 0
	for mask in 256:
		# Se o motor saiu, a hélice também saiu.
		if mask & (1<<ids.find(&"engine")) and not mask & (1<<ids.find(&"prop")): continue
		f.reset(Vector3.UP*2., 76., 0., 0., 0, 0.)
		for j in ids.size():
			if mask & (1<<j): f.strike(ids[j], f.position, 1., &"bench")
		_check(_physical(f.tensor), "dry core %d"%mask)
		var identity := f.tensor * f.inv_tensor
		_check(identity.x.distance_to(Vector3.RIGHT)<1.e-5 and identity.y.distance_to(Vector3.UP)<1.e-5 \
				and identity.z.distance_to(Vector3.BACK)<1.e-5,"inverse %d"%mask)
		_check(absf(Audit.ledger(f).mass-1012.23)<1.e-8,"dry mask mass")
		count += 1
	_check(count == 192,"all viable masks")
	print("MASKS valid=%d core_kg=%.3f core_cg=%s" % [count,f.mass,f.cg_local])


func _conservation(f: Flight, before: Dictionary, extra := 0.) -> void:
	var after := Audit.ledger(f)
	var ds: float = before.first.distance_to(after.first)
	var dp: float = before.p.distance_to(after.p)
	var dh: float = before.h.distance_to(after.h)
	var de: float = absf(after.energy-before.energy-extra)
	max_s = maxf(ds,max_s)
	max_p = maxf(dp,max_p)
	max_h = maxf(dh,max_h)
	max_e = maxf(de,max_e)
	_check(absf(before.mass-after.mass)<1.e-8 and ds<.0005, "mass or first moment %.6f"%ds)
	_check(dp<.025,"P residual %.6f"%dp)
	_check(dh<.06,"H residual %.6f"%dh)
	_check(de<1.5,"energy residual %.6f"%de)


func _orders() -> void:
	var f := Flight.new(Env.new())
	var n := 0
	for trial in 96:
		var fuel := rng.randf_range(0.,Flight.TANK_L)
		f.reset(Vector3.UP*2.,80.,0.,0.,0,fuel)
		f.basis = Basis.from_euler(_vector(PI))
		f.rpm = rng.randf_range(0.,3900.)
		f.prop_angle = rng.randf_range(-PI,PI)
		var water := 48. if trial%3==0 else 0.
		f.exchange_water(water, HOLE)
		f.velocity = _vector(47.)
		f.omega = _vector(9.)
		# Perturbar inclusive os limites de deformação do modelo reduzido.
		for shapes: Dictionary in [f.flex,f.frame_flex]:
			for part in shapes:
				for j in shapes[part].size():
					var s := _vector(.36)
					shapes[part][j] = Vector4(s.x,s.y,s.z,0.)
		var ids := Piece.PIVOTS.keys()
		while not ids.is_empty():
			var id: StringName = ids.pop_at(rng.randi_range(0,ids.size()-1))
			if f.detached[id]: continue
			var before := Audit.ledger(f)
			var origin := f.position
			var frame := f.basis
			var v := f.velocity
			var w := f.omega
			f.impact_external(id,f.position,1.,&"bench")
			_check(f.position==origin and f.basis==frame and f.velocity==v and f.omega==w,"rigid field continuity")
			_conservation(f,before)
			var p: Dictionary = f.fragments[id]
			var pivot: Vector3 = Piece.PIVOTS[id]
			if id==&"prop": pivot += f.frame_offset(&"engine",pivot)
			_check(Piece.pose(p).origin.distance_to(origin+frame*pivot)<.00001,"pivot continuity "+id)
			_check(_physical(p.tensor) and _physical(f.tensor),"physical tensors "+id)
			n += 1
		_check(f.fuel_l==0. and f.hole_water_l==0. and f.rpm==0. and not f.engine_running,"dry core")
		_check(absf(f.fragments.wing_l.fuel_l + f.fragments.wing_r.fuel_l - fuel)<1.e-8,"fuel transfer")
		_check(f.fragments.wing_l.water_l==water and f.fragments.wing_r.water_l==0.,"water transfer")
		_check(absf(f.mass-705.23)<1.e-8,"residual core")
	f.reset(Vector3.UP*2.,80.)
	_check(not f.offset_mass and f.cg_local==Vector3.ZERO and f.fragments.is_empty(),"reset CG")
	print("SPLITS count=%d max_dS=%.7f max_dP=%.6f max_dH=%.6f max_dK=%.6f" % [n,max_s,max_p,max_h,max_e])


func _modes() -> void:
	var f := Flight.new(Env.new())
	for id in [&"wing_l",&"gear_r",&"tail",&"engine"]:
		f.reset(Vector3.UP*2.,80.)
		f.basis = Basis.from_euler(Vector3(.1,-.25,.36))
		f.velocity = Vector3(-4.,2.,-30.)
		f.omega = Vector3(.8,-1.6,.23)
		f.rpm = 2110.
		if id == &"wing_l":
			f.flex[id][1] = Vector4(0.,.06,0.,0.)
			f._structure.left.vertical.v.x = 2.5
		elif id == &"gear_r":
			f.flex[id][0] = Vector4(.1,0.,0.,0.)
			f._structure.legs[1].v.x = 1.9
		else:
			f.frame_flex[id].fill(Vector4(.05,.02,0.,0.))
			f._frame.velocity[0 if id == &"engine" else 11] = Vector4(1.8,0.,0.,0.)
		var p := Piece.release(f,id,DT)
		var before := Audit.ledger(f)
		f.detached[id] = true
		Balance.separate(f,id,p)
		_conservation(f,before,p.release_work_j)
		_check(p.release_budget_j>0. and p.release_work_j>0. and p.release_work_j<=p.release_budget_j+.0001,
				"mode work limit "+id)
		_check(p.velocity.distance_to(Vector3(-4.,2.,-30.))>0.,"mode impulse")
		print("MODAL %-7s budget_J=%.4f transferred_J=%.4f" % [id,p.release_budget_j,p.release_work_j])


func _tanks() -> void:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP*100.,80.)
	f.strike(&"wing_l", f.position, 1., &"bench")
	var shifted := f.cg_local
	_check(absf(shifted.x-.2313)<.0001 and f.fragments.wing_l.fuel_l==.5*Flight.TANK_L,"full left")
	f.fail(&"fuel_leak")
	for i in 120: f._systems(DT,{"throttle":.8})
	var remaining := f.fuel_l
	_check(remaining<.5*Flight.TANK_L-1.24 and f.cg_local.x<shifted.x,"right tank burn and leak")
	var previous := Audit.ledger(f)
	f.strike(&"wing_r",f.position,1.,&"bench")
	_check(f.fragments.wing_r.fuel_l==remaining and f.fuel_l==0. and not f.engine_running,"empty aircraft")
	_conservation(f,previous)
	f.reset(Vector3.UP*100.,80.)
	f.strike(&"wing_r",f.position,1.,&"bench")
	_check(f.cg_local==Vector3(-shifted.x,shifted.y,shifted.z),"mirrored mass properties")


func _water() -> void:
	var env := Env.new()
	env.kind = &"water"
	var f := Flight.new(env)
	f.reset(Vector3.UP*.4,56.)
	f.rpm = 0.
	f.basis = Basis(Vector3.BACK,deg_to_rad(26.))
	f.velocity = Vector3(1.,-.8,-24.)
	f.omega = Vector3(.57,-.22,.48)
	f.perforation = Vector4(HOLE.x,HOLE.y,HOLE.z,.25)
	f._read_state()
	var initial := Audit.ledger(f)
	var hydro := f._contacts._hydro
	var loss := 0.
	var steps := 0
	while f.hole_water_l<48. and steps<120:
		var before := Audit.ledger(f)
		var v := f.velocity + f.basis*f.omega.cross(HOLE)
		var old := f.hole_water_l
		hydro.exchange(f,DT)
		var dm := f.hole_water_l-old
		var after := Audit.ledger(f)
		var dissipated := .5*dm*v.dot(f.velocity+f.basis*f.omega.cross(HOLE))
		_check(dm>0. and dissipated>0. and absf(before.energy-after.energy-dissipated)<.20,"inelastic water")
		_check(after.p.distance_to(before.p)<.01 and after.h.distance_to(before.h)<.006,"intake P,H")
		loss += dissipated
		steps += 1
	var wet := Audit.ledger(f)
	_check(f.hole_water_l==48. and steps<120 and absf(f.mass-initial.mass-48.)<1.e-8,"water volume")
	_check(wet.p.distance_to(initial.p)<.025 and wet.h.distance_to(initial.h)<.015,"full intake P,H")
	_check(absf(initial.energy-wet.energy-loss)<.5,"full intake K")
	_check(f.cg_local.distance_to(HOLE*48./f.mass)<.00001 and f.tensor.x.y>150.,"left load")
	var v := f.velocity + f.basis*f.omega.cross(HOLE)
	var body_v := f.velocity
	var body_w := f.omega
	f.exchange_water(0.,HOLE)
	var dry := Audit.ledger(f)
	_check(f.velocity==body_v and f.omega==body_w and not f.offset_mass,"drain with no reaction")
	_check((dry.p+48.*v).distance_to(wet.p)<.005,"outflow P")
	_check((dry.h+(f.basis*HOLE).cross(48.*v)).distance_to(wet.h)<.005,"outflow H")
	_check(absf(wet.energy-dry.energy-24.*v.length_squared())<.10,"outflow K")
	print("INTAKE ticks=%d shift_m=%.6f dP=%.5f dH=%.5f loss_J=%.3f" % [steps,
			wet.cg.length(),wet.p.distance_to(initial.p),wet.h.distance_to(initial.h),loss])


func _impulses() -> void:
	var f := Flight.new(Env.new())
	for i in 128:
		f.reset(Vector3.UP*2.,75.)
		f.rpm = 0.
		f.basis = Basis.from_euler(_vector(PI))
		f.velocity = _vector(9.)
		f.omega = _vector(3.)
		f.strike(&"wing_r", f.position, 1., &"bench")
		if i%2==0: f.exchange_water(35.,HOLE)
		var r := _vector(3.)
		var n := _vector(1.).normalized()
		var me := Contacts._effective_mass(f,r,n)
		var v := f.velocity + f.basis * f.omega.cross(r)
		var j := n * rng.randf_range(10.,700.)
		var before := Audit.ledger(f)
		Contacts._apply(f,r,j)
		var after := Audit.ledger(f)
		var dv := f.velocity + f.basis*f.omega.cross(r)-v
		_check((after.p-before.p).distance_to(j)<.006,"contact P")
		_check((after.h-before.h).distance_to((f.basis*r).cross(j))<.012,"contact H")
		_check(absf(after.energy-before.energy-j.dot(v)-.5*j.length_squared()/me)<.10,"contact K")
		_check(absf(dv.dot(n)-j.length()/me)<.00005,"effective mass")
		var w := f.omega
		var vc := f.cg_velocity()
		var force := _vector(1200.)
		f._kick(force,f.cg_local.cross(force),DT)
		_check(w==f.omega,"force at CG has no torque")
		_check(f.cg_velocity().distance_to(vc+(f.basis*force/f.mass+Vector3.DOWN*G)*DT)<.00001,"CG response")


func _free_body() -> void:
	var f := Flight.new(Env.new())
	for rate in [4.,24.,68.]:
		f.reset(Vector3.UP*2.,76.)
		f.rpm = 0.
		f.basis = Basis.from_euler(Vector3(.24,-1.1,.45))
		f.exchange_water(48.,HOLE)
		f.strike(&"wing_r", f.position, 1., &"bench")
		f.strike(&"engine", f.position, 1., &"bench")
		f.omega = Vector3(.6,-.2,.73).normalized()*rate
		f.velocity = -(f.basis*f.omega.cross(f.cg_local))
		var p := f.cg_position()
		var h := f.basis*(f.tensor*f.omega)
		var e := .5*f.omega.dot(f.tensor*f.omega)
		var dh := 0.
		var de := 0.
		var drift := 0.
		for i in 3600:
			f._drift(DT)
			dh = maxf(dh,h.distance_to(f.basis*(f.tensor*f.omega))/h.length())
			de = maxf(de,absf(.5*f.omega.dot(f.tensor*f.omega)/e-1.))
			drift = maxf(drift,p.distance_to(f.cg_position()))
		_check(dh<.0003 and de<.0001,"free top H,K")
		_check(drift<.0004 and f.cg_velocity().length()<.00012,"free centre drift")
		print("FREE rad_s=%.1f dt_s=30 drift_m=%.8f rel_H=%.9f rel_K=%.9f" % [rate,drift,dh,de])


func _wing() -> void:
	var env := Env.new()
	var f := Flight.new(env)
	f.reset(Vector3.UP*1000.,80.)
	f.exchange_water(48.,HOLE)
	f.omega = Vector3(5.,-3.,8.)
	f.strike(&"wing_l",f.position,1.,&"bench")
	var p: Dictionary = f.fragments.wing_l
	var h: Vector3 = p.basis*(p.tensor*(p.basis.transposed()*p.spin))
	for i in 600: Piece.advance(p,DT,env)
	var end: Vector3 = p.basis*(p.tensor*(p.basis.transposed()*p.spin))
	var dh := end.distance_to(h*exp(-.265*5.))/h.length()
	_check(dh<.0003,"wing angular damping")
	for i in 256:
		p.velocity = _vector(30.)
		p.spin = _vector(22.)
		p.basis = Basis.from_euler(_vector(PI))
		var arm := _vector(2.)
		var v: Vector3 = p.velocity+p.spin.cross(arm)
		var normal := (-v.normalized()+_vector(.7)).normalized()
		var before := Audit.ledger(f)
		Piece._impulse(p,arm,normal,.14,.53)
		var after := Audit.ledger(f)
		_check(after.energy<=before.energy+.05,"anisotropic dissipative contact")
	print("WING wet_mass_kg=%.3f rel_H=%.8f" % [p.mass,dh])


func _rotor() -> void:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP*8.,72.)
	f.rpm = 2700.
	f.fail(&"fire")
	f.film_kg = Flight.EngineBay.MIN_FILM_KG
	f.ignition_s = Flight.EngineBay.IGNITION_S
	f.fire = .99
	f.damage.engine = .99999
	f.step(DT,{})
	_check(f.detached.engine and f.detached.prop and f.rpm==0.,"fire separation")
	var p: Dictionary = f.fragments.prop
	var spin: float = (p.spin-f.basis*f.omega).length()
	_check(absf(spin-2700.*TAU/60.)<2.,"shaft transferred on fire")
	for i in 2400:
		Piece.advance(p,DT,f.env)
		if p.sleeping: break
	_check(p.sleeping and p.spin==Vector3.ZERO,"rotor rests")
