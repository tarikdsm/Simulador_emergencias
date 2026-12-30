# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Real files in a fresh isolated directory, never in a player slot.
const Files := preload("res://play/archive.gd")
const Recorder := preload("res://play/recorder.gd")
const Sortie := preload("res://play/sortie.gd")
const Pilot := preload("res://play/pilot.gd")
var env := Sortie.Region.new()
var files := Files.new()
var checks := 0
var failures := 0


func check(ok: bool,label: String) -> void:
	checks += 1
	if ok: return
	if failures<12: printerr("FAIL ",label," ",files.error)
	failures += 1


func _init() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		quit(2)
		return
	files.directory = "user://ensaios/voos-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var root_path := ProjectSettings.globalize_path(files.directory)
	check(not DirAccess.dir_exists_absolute(root_path),"fresh folder")
	_round_trip(13,1229)
	_round_trip(Sortie.HAIL,2407)
	_round_trip(Sortie.CASE,2334)
	_round_trip(8,1875)
	_round_trip(6,1584)
	if not "--quick" in OS.get_cmdline_user_args():
		_round_trip(0,Recorder.CAPACITY+671)
		_round_trip(9,1147)
	for i in files.SLOTS:
		var path := files.path_for(i)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if DirAccess.dir_exists_absolute(root_path): check(DirAccess.remove_absolute(root_path)==OK,"folder cleaned")
	print("ARCHIVE checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))


func _round_trip(mission: int,ticks: int) -> void:
	var s := Sortie.new(env)
	var p := Pilot.new()
	var r := Recorder.new()
	s.cases.write_enabled = false
	if mission==Sortie.CASE: s.cases.select(1)
	if mission==0:
		s.origin = 6
		s.free_air = {"p":95431.,"t":289.12,"g":9.35,"h":750.}
	s.random_seed = 114500492
	s.begin(mission)
	if mission==9:
		s.f.reset(Vector3(0.,4.1,412.),91.,0.,57.,0)
		s.f.basis *= Basis(Vector3.BACK,deg_to_rad(109.))
		s.f.velocity.y = -18.
		s.f._read_state()
	p.reset(s.f)
	r.begin(s,p.command)
	var trace := {}
	var sample := PackedByteArray()
	for i in ticks:
		if mission==0 and i in [150,1278,5984,12113]:
			var fault: StringName = {150:&"partial",1278:&"storm",5984:&"pump",12113:&"flaps"}[i]
			r.manual(fault)
			s.trigger(fault)
		if mission==13 and i>710: p.command.roll = .14
		if mission==0: p.command.brake = 1.
		s.step(r.DT,p.command)
		r.record(p.command)
		if r.end<i+1: break
		if r._crash>=0 and r.end-r._crash>=r.AFTER_CRASH:
			# The live aircraft keeps moving after the recorder stops.
			sample = var_to_bytes(r._frame.capture())
		if i%177==8 or i%1200==0 or i in [636,643,644,657]:
			trace[i+1] = var_to_bytes(r._frame.capture())
	if sample.is_empty(): sample = var_to_bytes(r._frame.capture())
	var settings := Files.settings(s)
	if mission==0: check(r.start>0 and r.start<1200 and not r._events.has(150),"rolled over")
	var slot := 0
	var a := Time.get_ticks_usec()
	check(files.save(slot,r,true),"write")
	var b := Time.get_ticks_usec()
	if mission==Sortie.HAIL: _hail_shapes(r,s)
	var info := files.describe(slot)
	check(info.get("title")==s.title(),"visible label")
	check(str(info.get("pilot","")).begins_with(s.f.occupant.STATUS[int(r.trace.values(r.end)[r.trace.STATE])]),"último estado do piloto na prévia")
	check(not files.save(slot,r),"no implicit replace")
	var copy := Recorder.new()
	var target := Sortie.new(Sortie.Region.new(env.heights))
	target.cases.write_enabled = false
	var c := Time.get_ticks_usec()
	var ok := files.restore(slot,copy,target)
	var d := Time.get_ticks_usec()
	check(ok,"restore")
	if not ok: return
	var path := files.path_for(slot)
	var encoded := FileAccess.get_file_as_bytes(path)
	print("FILE mission=%s ticks=%d size=%d save_ms=%.1f open_ms=%.1f" % [mission,r.end-r.start,encoded.size(),(b-a)/1000.,(d-c)/1000.])
	check(copy.practice and copy.end==r.end and copy._crash==r._crash,"practice")
	check(copy.marks==r.marks and copy._events==r._events,"timeline")
	check(Files.settings(target)==settings,"session")
	if mission==0: check(target.f.gravity==9.35 and target.f.air_profile==s.free_air,"perfil atmosférico da gravação")
	check(sample==var_to_bytes(copy._frame.capture()),"final state")
	copy.open()
	copy.seek(copy.start)
	check(copy.current==r._read(r.start-1),"initial command")
	check(copy.advanced_events.is_empty(),"silent opening")
	for i in range(copy.start,copy.end):
		copy._step()
		if trace.has(i+1): check(trace[i+1]==var_to_bytes(copy._frame.capture()),"event sequence %d" % (i+1))
	check(sample==var_to_bytes(copy._frame.capture()),"end after playback")
	for key in trace:
		if key<r.start: continue
		copy.seek(key)
		check(trace[key]==var_to_bytes(copy._frame.capture()),"seek to %d" % key)
	copy.exit()
	check(sample==var_to_bytes(copy._frame.capture()),"restored stored end")
	if mission==13:
		check(s.f.perforation.w>.249 and info.get("meteor",false),"hole")
		copy.open()
		copy.seek(603)
		var controls := copy.take_over()
		check(target.f.perforation.w==0. and controls==r._read(602),"before impact")
		for i in 60: target.step(copy.DT,controls)
		check(target.f.perforation.w>.249,"fork across impact")
	if mission==9: check(not target.f.fragments.is_empty(),"debris")
	if mission==Sortie.HAIL:
		var h := target.env.hazards
		check(not h.hail_dents_l.is_empty() and not h.hail_dents_r.is_empty(),"both wings marked")
		check(h.hail_glass.size()==5 and h.hail_recent.size()==6,"glass and recent pellets")
		copy.open()
		copy.seek(590)
		check(h.hail_glass.is_empty() and h.hail_recent.is_empty(),"before hail")
		copy.exit()
		check(sample==var_to_bytes(copy._frame.capture()),"hail after seeking")
	var safe := var_to_bytes(copy._frame.capture())
	for cut in [0,17,36,encoded.size()-33,-1]:
		var broken := FileAccess.open(path,FileAccess.WRITE)
		if cut<0:
			encoded[-1] ^= 1
			broken.store_buffer(encoded)
		else: broken.store_buffer(encoded.slice(0,cut))
		broken.close()
		check(not files.restore(slot,copy,target),"reject truncated or damaged flight")
		check(safe==var_to_bytes(copy._frame.capture()),"keep current session")


# A flight crosses different mark counts. All structural rows keep fixed lengths.
func _hail_shapes(r: Recorder,s: Sortie) -> void:
	var data: Dictionary = bytes_to_var(Files._pack(r))
	var initial: Array = data.frames[r.start]
	var i := r._frame._objects.find(s.env.hazards)
	var limits := {&"hail_dents_l":14,&"hail_dents_r":14,&"hail_glass":5,&"hail_recent":6}
	check(Files._valid(data,s),"mixed hail counts")
	for key in limits:
		var j: int = data.layout[i].find(key)
		var marks: PackedVector4Array = initial[i][j]
		check(marks.is_empty(),"starts without hail " + str(key))
		for n in range(limits[key]+2):
			marks.resize(n)
			check(Files._valid(data,s)==(n<=limits[key]),"limit %s %d" % [key,n])
		marks.clear()
		marks.append(Vector4(NAN,0.,0.,0.))
		check(not Files._valid(data,s),"non-finite mark " + str(key))
		marks.clear()
		initial[i][j] = PackedVector3Array()
		check(not Files._valid(data,s),"wrong mark type " + str(key))
		initial[i][j] = marks
	var tested := 0
	var occupant := r._frame._objects.find(s.f.occupant)
	for row in initial.size():
		if row==i: continue
		for value in initial[row]:
			if not value is PackedVector4Array: continue
			if row==occupant and value.is_empty(): continue
			var n: int = value.size()
			var tail: Vector4 = value[n-1]
			for size in [n-1,n+1]:
				value.resize(size)
				check(not Files._valid(data,s),"bad station count in row %d" % row)
			value.resize(n)
			value[n-1] = tail
			tested += 1
	check(tested>0 and Files._valid(data,s),"structural sizes restored")
	var history: int = data.layout[occupant].find(&"history")
	var events: PackedVector4Array = initial[occupant][history]
	events.append(Vector4(.3,0.,1.,0.))
	check(Files._valid(data,s),"occupant history")
	for invalid in [Vector4(.2,0.,1.,0.),Vector4(.5,999.,1.,0.),Vector4(.5,0.,-1.,0.),Vector4(.5,0.,1.,9.),Vector4(.5,0.,1.,NAN)]:
		events.append(invalid)
		check(not Files._valid(data,s),"reject malformed occupant event")
		events.resize(1)
	events.clear()
