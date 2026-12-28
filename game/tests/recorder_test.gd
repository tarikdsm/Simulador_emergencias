extends SceneTree
## Byte-for-byte comparison across mechanical failures, emergency actions,
## structural flex and ground contact. Also exercise the cyclic buffer and a fork.

const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Recorder = preload("res://play/recorder.gd")
var fail := 0
var checks := 0
var region := Sortie.Region.new()
var s := Sortie.new(region)
var pilot := Pilot.new()
var box := Recorder.new()
var worst := 0


func _init() -> void:
	run.call_deferred()


func check(value: bool,label: String) -> void:
	if not value:
		fail += 1
		if fail<10: printerr("FAIL ", label)
	checks += 1


func sample() -> PackedByteArray:
	var f := s.f
	return var_to_bytes([s.elapsed,s.maximum_agl,s.distance_m,s.final_state,s.events,s.first_event,
		s.env.weather,s.rng.state,s.scheduled,s.cases.next_event,f.position,f.velocity,f.basis,f.omega,
		f.fuel_l,f.rpm,f.ias_kt,f.battery,f.volts,f.power,f.pump,f.ignition,f.pitot_heat,
		f.flex,f._structure.previous,f.damage,f.detached,f.fire,f.compression,
		f.aileron,f.elevator,f.flap_target,f.failures,f.crashed,f.touchdown_fpm,
		f._structure.left.wear,f._contacts._wheel_loaded])


func run() -> void:
	for id in [5,8,-1,0,9]:
		s.origin = 1
		s.custom_height = 2100.
		s.custom_failure = 6
		s.custom_delay = 7.
		s.random_failures = true
		if id == -1: s.cases.select(1)
		s.begin(id)
		if id == 9:
			s.f.reset(Vector3(28.,9.,384.),112.,0.,2480.,0)
		pilot.reset(s.f)
		box.begin(s,pilot.command)
		check(box._frame._fields[4].size()>56,"model fields")
		var refs := {}
		var ticks := 15892 if id==0 else (7716 if id==-1 else 2751)
		for k in ticks:
			if id==0 and k in [2580,5050,6502]:
				var name: StringName = {2580:&"pitot",5050:&"flaps",6502:&"storm"}[k]
				box.manual(name)
				s.trigger(name)
			if id==8 and k==630: pilot.command.roll = .92
			pilot.command.pitch = .0521*sin(float(k)*.01064)
			pilot.command.pitot_heat = k>2983
			s.step(Recorder.DT,pilot.command)
			var before := Time.get_ticks_usec()
			box.record(pilot.command)
			worst = maxi(worst, Time.get_ticks_usec()-before)
			if k%137==11 or k%120==119 or k+1==ticks or k in [599,600,601]:
				refs[k+1] = sample()
			if box.end < k+1: break
		var live := sample()
		if id==0: check(box.start > 0,"rotating buffer")
		box.open()
		var times := refs.keys()
		times.reverse()
		for t in times:
			if t<box.start or t>box.end: continue
			box.seek(t)
			check(sample()==refs[t],"seek %d tick %d" % [id,t])
		box.seek(box.start)
		box.playing = true
		box.rate = 1
		box.advance(1.)
		check(box.tick==box.start+60,"half speed")
		box.rate = 3
		box.advance(130.)
		check(not box.playing and box.tick==box.end,"stop")
		if refs.has(box.end): check(sample()==refs[box.end],"end %d" % id)
		box.exit()
		check(sample()==live,"exit restores flight")
		if id==8:
			box.open()
			box.seek(521)
			var cmd := box.take_over()
			check(box.practice and box.end==521 and s.events.is_empty(),"branch")
			for k in 130:
				s.step(Recorder.DT,cmd)
				box.record(cmd)
			check(s.f.damage.wing_l>=.31 and s.events.size()==1,"repeat strike")
			var fork := sample()
			box.open()
			box.seek(651)
			check(sample()==fork,"replay new branch")
			box.exit()
	print("RECORDER checks=",checks," failures=",fail," worst_us=",worst)
	quit(1 if fail else 0)
