# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Speeds, heights and input timings below apply only to this game.
const Sortie = preload("res://play/sortie.gd")
const Region = preload("res://world/region.gd")
const Recorder = preload("res://play/recorder.gd")
const Pad = preload("res://tests/gameplay_routes.gd").Pad
const DT := 1./120.
var env := Region.new()
var s := Sortie.new(env)
var f := s.f
var r := Recorder.new()
var failures := 0
var checks := 0


func _init() -> void:
	if "populated" in OS.get_cmdline_user_args():
		var forest = load("res://world/forest.gd").new()
		var scenery = load("res://world/scenery.gd").new()
		scenery.build(env,null,forest)
		forest.build(env)
		check(forest.tree_count > 100000,"populate")
		forest.free()
		scenery.free()
	for mission in [Sortie.LAKE, Sortie.DIRT, Sortie.ABORT]:
		fly(mission,true)
		fly(mission,false)
	print("DIVERSIONS checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",s.mission," ",message)


func fly(id: int, correct: bool) -> void:
	s.begin(id)
	var p := Pad.new()
	p.reset(f)
	check(not f.in_water and f.ditch_time<0. and f.ditch_entry==Vector3.ZERO,"reset")
	r.begin(s,p.command)
	var first := -1
	var at_touch := -1
	var hit := Vector3.ZERO
	var clearance := 10000.
	var peak := 0.
	var air := false
	var kinematics := PackedVector3Array()
	for i in 120*100:
		if i%12 == 0:
			decide(p,s,correct,first)
		s.step(DT,p.sample(DT))
		if first<0 and s.first_event: first=i
		if at_touch<0 and f.touchdowns>0:
			at_touch=i
			hit=f.position
		if not f.on_ground: air=true
		peak=maxf(peak,f.gs_kt)
		if f.position.z>2140.: clearance=minf(clearance,f.agl_m)
		if correct:
			r.record(p.command)
			kinematics.append(f.position)
			kinematics.append(f.velocity)
		if not s.final_state.is_empty(): break
	print("DIV %d %s  %s  event=%.2f step=%d  time=%.3f  contact=%s  fpm=%.2f  end=%s  dist=%.2f  gs=%.2f  clear=%.1f" %
		[id,"ok" if correct else "alt",s.final_state,(first+1)*DT,roundi(s.elapsed*120),s.elapsed,hit,
		f.worst_fpm,f.position,s.distance_m,peak,clearance])
	if id==Sortie.DIRT and not correct:
		# O pouso curto quebra o trem dianteiro e raspa o motor na grama.
		# Só a pane de flaps é programada. A segunda ocorrência precisa
		# decorrer do choque após o toque, com escape já frio.
		check(first>=0 and s.events.size()==2 and s.events[0].what==Sortie.NAMES[&"flaps"],"flap jam then impact")
		check(at_touch>=0 and s.events.size()==2 and s.events[1].t>at_touch*DT and f.line_source==&"impact","rupture after touchdown")
		check(f.detached.gear_n and f.damage.engine>=.48 and f.exhaust_k<f.EngineBay.HOT_K and not f.failures.has(&"fire"),"cold damaged engine")
	else:
		check(first>=0 and s.events.size()==1,"single failure")
	check(not s.final_state.is_empty(),"complete flight")
	check((s.final_state=="Missão cumprida")==correct,"outcome")
	if id==Sortie.ABORT:
		check(first>120*10 and peak>=Sortie.ABORT_SPEED,"speed trigger")
		check(s.score()==s.distance_m and f.touchdowns==0 and not air,"reject takeoff")
		if correct:
			check(s.distance_m<410. and f.throttle<=.05,"stop on turf")
	else:
		check(absi(first-600)<=1,"timed failure")
		if id==Sortie.DIRT:
			check(f.failures.has(&"flaps") and f.flaps==20. and s.env.daylight==2,"flap jam in mist")
			if correct: check(clearance>12. and f.surface==&"dirt","clear hill and reach dirt")
		else:
			check(f.in_water and not f.engine_running and f.ditch_time>5.,"water contact")
			check((f.worst_fpm<=Sortie.LAKE_FPM)==correct,"flare matters")
	if not correct: return
	check(not f.crashed and not f.detached.values().has(true),"no lost parts")
	check(f.gs_kt<=1.6 and f.worst_fpm<500.,"stopped")
	var position := f.position
	var event := f.ditch_time
	var contact := f.ditch_entry
	var velocity := f.ditch_speed
	r.open()
	r.seek(0)
	for i in r.end:
		r._step()
		if f.position!=kinematics[2*i] or f.velocity!=kinematics[2*i+1]:
			check(false,"replay divergence at step %d"%i)
			break
	check(s.final_state=="Missão cumprida","recorded outcome")
	if id==Sortie.LAKE:
		r.seek(at_touch)
		check(not f.in_water and f.ditch_time<0.,"water cleared before impact")
		r.seek(at_touch+59)
		check(f.in_water and f.ditch_time==event and f.ditch_entry==contact and f.ditch_speed==velocity,"wake after seek")
	r.exit()
	check(f.position==position and f.ditch_time==event,"restored state")


static func decide(p: Pad, session: Sortie, correct: bool, first: int) -> void:
	var plane := session.f
	var id := session.mission
	var elapsed := session.elapsed
	p.analog=Vector2.ZERO
	if id==Sortie.ABORT:
		var abort := first>=0 and elapsed-first*DT>=1.
		p.trigger=-1 if abort and correct else 1
		p.braking=abort
		return
	var power: float = p.command.throttle
	if id==Sortie.DIRT and elapsed>=5.:
		power=.33 if plane.position.z>2550. and correct else 0.
		if elapsed>=8. and p.command.flaps<30.: p.flaps(1)
	var lake := id==Sortie.LAKE
	if plane.agl_m<(7. if lake else 9.) and (lake or plane.position.z<2210.):
		power=0.
		if correct: p.analog.y=roundf((.58 if lake else .80)*127.)/127.
	if plane.touchdowns:
		p.analog.y=0.
		p.braking=true
	p.trigger=0 if absf(power-p.command.throttle)<.021 else int(signf(power-p.command.throttle))
