# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Ensaio com eixo de 127 posições a cada lado, decisão a 10 Hz e gatilhos
## pressionados ou soltos. A assistência de manche é a padrão do jogo.
const Sortie := preload("res://play/sortie.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const Recorder := preload("res://play/recorder.gd")
const Flight := preload("res://sim/flight.gd")
const DT := 1./120.
var region := Sortie.Region.new()
var checks := 0
var failures := 0


func check(ok: bool,what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",what)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not "bare" in args:
		var trees := preload("res://world/forest.gd").new()
		var scenery := preload("res://world/scenery.gd").new()
		scenery.build(region,null,trees)
		trees.build(region)
		check(trees.tree_count>110000,"obstacles")
		scenery.free()
		trees.free()
	_fly(.75,true)
	_fly(-1.,false)
	if "matrix" in args:
		var n := 0
		var delays := [0.,.25,.50,1.,1.5,2.,3.,4.,5.,6.,8.,10.]
		for delay in delays:
			if _fly(delay,false): n+=1
		print("RECOVERIES ",n," of ",delays.size()," fixed control law, not a probability")
	if "masses" in args:
		for kg in [.2,.5,1.,2.,3.,4.,5.,6.,8.]:
			var test := Sortie.new(region)
			test.meteor_mass = kg
			test.begin(Sortie.METEOR)
			var pad := Pad.new()
			pad.reset(test.f)
			for i in 120*8: test.step(DT,pad.sample(DT))
			var b := test.meteor
			print("MASS %.2f speed=%.2f radius=%.4f energy=%.1f spent=%.1f impulse=%.2f D=%.4f lift=%.2f drag=%.2f" %
					[kg,b.strike_velocity.length(),b.radius,b.energy_j,b.spent_j,b.impulse_ns,b.diameter,
					test.f.hole_lift_n,test.f.hole_drag_n])
			check(b.collision_s>0. and b.energy_j>=b.spent_j and b.diameter<=.50001,"bounded energy and size")
	print("METEOR_ROUTE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))


static func correct(p: Pad,f: Flight) -> void:
	var error := -atan2(f.position.x,maxf(140.,f.position.z-60.))-atan2(f.velocity.x,-f.velocity.z)
	var desired := .174 + clampf(82.-f.ias_kt,0.,17.)*.00285 + 1.25*error-.006*f.bank_deg
	var stick := Vector2(clampf(desired,-.68,.68),0.)
	p.trigger = -1
	if f.agl_m<8. and f.position.z<1400.:
		stick = Vector2(.093+.54*error-.006*f.bank_deg,.81)
	if f.touchdowns>0:
		stick = Vector2.ZERO
		p.braking = true
		var heading := wrapf(f.heading_deg,-180.,180.)
		var demand := heading+f.position.x*.24
		p.shoulder = -int(signf(demand)) if absf(demand)>1.6 and f.gs_kt>18. else 0
	p.analog = (stick.limit_length()*127.).round()/127.


func _fly(delay: float,replay: bool) -> bool:
	var s := Sortie.new(region)
	s.begin(Sortie.METEOR)
	var f := s.f
	var m := s.meteor
	var p := Pad.new()
	var r := Recorder.new()
	p.reset(f)
	if replay: r.begin(s,p.command)
	var path := PackedVector3Array()
	var touch := Vector3.ZERO
	var entry := -1
	var left := 0.
	var low := false
	var touchdown_s := -1.
	for i in 120*175:
		if i%12==0 and entry>=0 and delay>=0. and i>=entry+roundi(delay*120.):
			correct(p,f)
		s.step(DT,p.sample(DT))
		if replay:
			r.record(p.command)
			path.append(f.position)
			path.append(m.position)
		if entry<0 and m.collision_s>=0.:
			entry=i+1
			check(f.perforation.w>.249 and m.diameter==.5,"a full 50 cm hole")
			check(m.energy_j>22000. and m.energy_j>m.spent_j and m.impulse_ns>60.,"work and impulse")
			check(f.hole_flow_m3s>1. and f.hole_lift_n>100. and f.hole_drag_n>30.,"flow through wing")
			if replay:
				print("PUNCTURE t=%.3f pos=%s v=%.2f E=%.1f J=%.2f W=%.2f lift=%.1f drag=%.1f Q=%.2f" %
						[m.collision_s,m.hole_centre,m.strike_velocity.length(),m.energy_j,m.impulse_ns,
						m.spent_j,f.hole_lift_n,f.hole_drag_n,f.hole_flow_m3s])
		if i<20*120: left=minf(left,f.bank_deg)
		if f.touchdowns and not low:
			touch=f.position
			touchdown_s=f.time_s
			low=true
		if not s.final_state.is_empty(): break
	var success := s.final_state=="Missão cumprida"
	print("RESPONSE %.2f  %s  bank=%.1f t=%.2f touch=(%.2f,%.2f) sink=%.1f end=(%.2f,%.2f)" %
			[delay,s.final_state,left,f.time_s,touch.x,touch.z,f.worst_fpm,f.position.x,f.position.z])
	check(entry>=0 and not s.events.is_empty() and is_equal_approx(s.events[0].t,m.collision_s),"one initial strike")
	if delay<0. and "bare" in OS.get_cmdline_user_args():
		# Sem intervenção e sem árvores, o nariz raspa o solo após o
		# pouso fora da pista. A ruptura ocorre bem depois da perfuração.
		check(s.events.size()==2 and touchdown_s>m.collision_s and s.events[1].t>touchdown_s,"rupture after off-field landing")
		check(f.line_source==&"impact" and f.detached.gear_n and f.damage.engine>=.48 and f.fire==0.,"engine contact with no fire")
	else: check(s.events.size()==1,"no extra event")
	if delay<0.: check(not success,"no automatic rescue")
	if not replay: return success
	check(success and f.touchdowns>0 and s.at_runway() and not f.crashed,"stopped on runway")
	check(not f.detached.wing_l and f.perforation.w>=.249,"wing stays perforated")
	if entry<0: return false
	var result := var_to_bytes([f.position,f.basis,f.flex,f.perforation,m.spent_j,f.hole_flow_m3s])
	r.open()
	for tick in [entry+3,entry-60,entry-1,entry+1,entry+90,entry-13,entry,entry+1]:
		r.seek(tick)
		check(f.position==path[2*tick-2] and m.position==path[2*tick-1],"seek through impact")
		check((f.perforation.w>0.)==(tick>=entry),"skin switches at strike")
	r.seek(0)
	for i in r.end:
		r._step()
		if f.position!=path[i*2] or m.position!=path[2*i+1]:
			check(false,"trajectory at step %d"%i)
			break
	check(result==var_to_bytes([f.position,f.basis,f.flex,f.perforation,m.spent_j,f.hole_flow_m3s]),"replayed touchdown")
	r.exit()
	s.begin(0)
	check(s.meteor.phase==Sortie.Meteor.READY and f.perforation==Vector4.ZERO,"reset")
	return success
