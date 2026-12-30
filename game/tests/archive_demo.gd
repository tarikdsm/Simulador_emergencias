# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Build the optional flight in Voos salvos using the same gamepad inputs as
## the piloting regression. The release contains recorder data only.

const Files := preload("res://play/archive.gd")
const Recorder := preload("res://play/recorder.gd")
const Sortie := preload("res://play/sortie.gd")
const Route := preload("res://tests/meteor_route.gd")
const Pad := preload("res://tests/gameplay_routes.gd").Pad
var failures := 0


func check(ok: bool,label: String) -> void:
	if ok: return
	printerr("FAIL ",label)
	failures += 1


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--test" in args:
		quit(2)
		return
	var env := Sortie.Region.new()
	var trees := preload("res://world/forest.gd").new()
	var scenery := preload("res://world/scenery.gd").new()
	scenery.build(env,null,trees)
	trees.build(env)
	var files := Files.new()
	if "--generate" in args: _generate(env,files)
	if failures==0: _verify(env,files)
	trees.free()
	scenery.free()
	print("EXAMPLE failures=%d" % failures)
	quit(int(failures>0))


func _generate(env,files: Files) -> void:
	var s := Sortie.new(env)
	var rec := Recorder.new()
	var pad := Pad.new()
	s.begin(s.METEOR)
	pad.reset(s.f)
	rec.begin(s,pad.command)
	var hit := -1
	for i in 120*120:
		if i%12==0 and hit>=0 and i>=hit+90: Route.correct(pad,s.f)
		s.step(rec.DT,pad.sample(rec.DT))
		rec.record(pad.command)
		if hit<0 and s.meteor.collision_s>=0.: hit = i+1
		if not s.final_state.is_empty(): break
	check(s.final_state=="Missão cumprida" and rec.start==0 and hit>=0,"flight must include impact and landing")
	if failures: return
	files.directory = ProjectSettings.globalize_path("res://../.cache/recordings")
	check(files.save(0,rec,true,"Voo de referência"),files.error)
	if failures: return
	var dest := ProjectSettings.globalize_path(files.DEMO)
	check(DirAccess.make_dir_recursive_absolute(dest.get_base_dir())==OK,"directory")
	check(DirAccess.copy_absolute(files.path_for(0),dest)==OK,"demo data")


func _verify(env,files: Files) -> void:
	var s := Sortie.new(env)
	var rec := Recorder.new()
	check(files.restore(files.EXAMPLE,rec,s),files.error)
	if failures: return
	check(rec.practice and not s.f.crashed and s.mission==Sortie.METEOR and rec.start==0,"example")
	var hit := roundi(s.meteor.collision_s*rec.HZ)+1
	var end := var_to_bytes(rec._frame.capture())
	rec.open()
	rec.seek(hit-1)
	check(s.f.perforation.w==0.,"before impact")
	rec.seek(hit)
	check(s.f.perforation.w>.249,"at impact")
	check(rec.context_at(643)=="Asa esquerda  ·  meteorito" and rec.context_at(11994)=="Trem direito  ·  pavimento",
		"contato na asa e toque do trem direito")
	rec.seek(0)
	for i in rec.end:
		rec._step()
		if rec.tick%rec.SNAPSHOT_STRIDE==0:
			if var_to_bytes(rec._frame.capture())!=var_to_bytes(rec._checkpoints[rec.tick]):
				check(false,"stale frame %d" % rec.tick)
				return
	check(end==var_to_bytes(rec._frame.capture()),"example end")
	check(s.final_state=="Missão cumprida" and s.at_runway(),"replayed landing")
	print("DEMO tick=%d time=%.2f sink=%.1f position=%s" % [hit,s.f.time_s,s.f.worst_fpm,s.f.position])
