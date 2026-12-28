# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Two independent weather routes driven by a virtual controller.
const Sortie := preload("res://play/sortie.gd")
const Flight := preload("res://sim/flight.gd")
const Recorder := preload("res://play/recorder.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
const DT := 1./120.
const HAIL := Sortie.HAIL
const MICROBURST := Sortie.MICROBURST
var region := Sortie.Region.new()
var opts := OS.get_cmdline_user_args()
var checks := 0
var failures := 0


func check(ok: bool,where: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",where)


func _init() -> void:
	if "populated" in opts:
		var trees := preload("res://world/forest.gd").new()
		var scenery := preload("res://world/scenery.gd").new()
		scenery.build(region,null,trees)
		trees.build(region)
		check(trees.tree_count>110000,"obstacles")
		scenery.free()
		trees.free()
	for id in [HAIL,MICROBURST]:
		if "hail" in opts and id!=HAIL: continue
		if "burst" in opts and id!=MICROBURST: continue
		var start := 12. if id==HAIL else 25.
		var end := 39.
		for arg in opts:
			if arg.begins_with("start="): start=arg.trim_prefix("start=").to_float()
			if arg.begins_with("end="): end=arg.trim_prefix("end=").to_float()
		if "sweep" in opts:
			for reaction in ([7.,10.,12.,14.,16.,18.,21.,24.] if id==HAIL else [12.,16.,20.,24.,26.,28.,30.,32.,35.]): _fly(id,reaction,end,false)
		else:
			_fly(id,start,end,not "trace" in opts)
			if not "trace" in opts: _fly(id,-1.,end,false)
	print("HAZARD_ROUTES checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))


static func correct(p: Pad,s: Sortie,start: float,finish: float) -> void:
	var f := s.f
	if f.time_s<start-.0001: return
	var error := -atan2(f.position.x,maxf(140.,f.position.z-60.))-atan2(f.velocity.x,-f.velocity.z)
	var roll := 0.
	if s.mission==HAIL:
		var target := .146 + clampf(84.-f.ias_kt,0.,17.)*.00155
		roll = target+1.32*error-.006*f.bank_deg
		p.trigger = -1
	else:
		p.trigger = 1 if f.time_s<finish-.0001 else -1
	var stick := Vector2(clampf(roll,-.64,.64),0.)
	if f.agl_m<8. and f.position.z<1400.:
		stick = Vector2(.066+.56*error-.006*f.bank_deg if s.mission==HAIL else 0.,.81)
	if f.touchdowns>0:
		stick = Vector2.ZERO
		p.braking = true
		var heading := wrapf(f.heading_deg,-180.,180.)
		var demand := heading+f.position.x*.24
		p.shoulder = -int(signf(demand)) if absf(demand)>1.6 and f.gs_kt>18. else 0
	p.analog = (stick.limit_length()*127.).round()/127.


func _fly(id: int,start: float,finish: float,replay: bool) -> bool:
	var s := Sortie.new(region)
	s.begin(id)
	var f := s.f
	var h := region.hazards
	var p := Pad.new()
	var r := Recorder.new()
	p.reset(f)
	if replay: r.begin(s,p.command)
	var path := PackedVector3Array()
	var touch := Vector3.ZERO
	var peak := 0.
	var worst := 0.
	var first := true
	for i in 120*143:
		if i%12==0 and start>=0.: correct(p,s,start,finish)
		s.step(DT,p.sample(DT))
		if replay:
			r.record(p.command)
			path.append(f.position)
			path.append(Vector3(h.hail,h.hail_hits,h.microburst))
		if not f.touchdowns:
			peak=maxf(peak,absf(f.bank_deg))
			worst=minf(worst,f.vsi_fpm)
		elif first:
			touch = f.position
			first = false
		if "trace" in opts and i%600==0:
			print("%3ds H=%.2f M=%.2f x=%+.1f y=%.1f z=%d IAS=%.2f fpm=%d bank=%+.2f head=%+.2f power=%.2f stick=%.3f" % [
				f.time_s,h.hail,h.microburst,f.position.x,f.agl_m,f.position.z,f.ias_kt,f.vsi_fpm,f.bank_deg,
				wrapf(f.heading_deg,-180.,180.),f.throttle,p.analog.x])
		if not s.final_state.is_empty(): break
	var success := s.final_state=="Missão cumprida"
	print("ROUTE %d %.2f..%.2f %s bank=%.2f hits=%d fpm=%.1f touch=(%.2f,%.2f) sink=%.1f end=(%.2f,%.2f) t=%.2f" % [
		id,start,finish,s.final_state,peak,h.hail_hits,worst,touch.x,touch.z,f.worst_fpm,f.position.x,f.position.z,f.time_s])
	check(s.first_event and s.events.size()==1,"one weather event")
	if start<0.: check(not success,"no assistance to destination")
	if not replay: return success
	check(success and f.touchdowns>0 and s.at_runway() and not f.crashed,"stop at field")
	if id==HAIL:
		check(h.hail_hits>=40 and h.hail_panel>0. and h.hail_left>h.hail_right,"asymmetric hail")
	else: check(worst< -750.,"vertical shear")
	var result := var_to_bytes([f.position,f.basis,f.damage,f.flex,h.hail_dents_l,h.hail_recent,h.hail_glass,h.microburst_wind])
	r.open()
	for tick in [592,601,900,1109,834,1538,2319,3672,3410,3819,1781]:
		r.seek(tick)
		check(f.position==path[2*tick-2],"seek into cell")
		check(Vector3(h.hail,h.hail_hits,h.microburst)==path[2*tick-1],"cell state")
	r.seek(0)
	for i in r.end:
		r._step()
		if f.position!=path[i*2] or Vector3(h.hail,h.hail_hits,h.microburst)!=path[i*2+1]:
			check(false,"trajectory at step %d"%i)
			break
	check(result==var_to_bytes([f.position,f.basis,f.damage,f.flex,h.hail_dents_l,h.hail_recent,h.hail_glass,h.microburst_wind]),"replayed touchdown")
	r.exit()
	s.begin(0)
	check(h.hail_hits==0 and h.hail_dents_l.is_empty() and h.microburst==0.,"reset")
	return success
