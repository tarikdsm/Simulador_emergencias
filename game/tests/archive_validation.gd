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
	_round_trip(Sortie.CASE,2334)
	_round_trip(8,1875)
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
	if mission==0: s.origin=6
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
		if r._crash>=0 and r.end-r._crash>8*r.HZ:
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
	var info := files.describe(slot)
	check(info.get("title")==s.title(),"visible label")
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
