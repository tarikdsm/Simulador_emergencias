extends RefCounted
## Two minutes of exact 120 Hz commands and four full states per second.
## Playback steps the same model. Seeking costs at most 29 physics ticks.
const Sortie = preload("res://play/sortie.gd")
const Checkpoint = preload("res://play/checkpoint.gd")
const HZ := 120
const SNAPSHOT_STRIDE := HZ >> 2
const DT := 1./HZ
const CAPACITY := HZ*120
const CHANNELS := 9
const RATES := [.25,.5,1.,2.]
var start := 0
var end := 0
var tick := 0
var rate := 2
var playing := false
var practice := false
var marks: Array[Dictionary] = []
var current := {}
# Preserves brief contacts when a drawn frame spans several simulation steps.
# Do not emit these while rebuilding an arbitrary point on the timeline.
var advanced_events: Array[Dictionary] = []
var _samples := PackedFloat64Array()
var _checkpoints := {}
var _events := {}
var _frame := Checkpoint.new()
var _s: Sortie
var _live: Array = []
var _advance := 0.
var _crash := -1
var _initial := {}


func begin(session: Sortie,command: Dictionary) -> void:
	advanced_events.clear()
	_s = session
	start = 0
	end = 0
	_crash = -1
	practice = false
	playing = false
	_live.clear()
	_checkpoints.clear()
	_events.clear()
	marks.clear()
	_initial = command.duplicate()
	_samples.resize((CAPACITY+HZ)*CHANNELS)
	_frame.attach(session)
	_save_frame()


func _save_frame() -> void:
	_checkpoints[end] = _frame.capture()
	# Keep graph sampling and eviction aligned to whole seconds.
	if end % HZ != 0: return
	marks.append({"tick":end,"height":_s.f.agl_m,"ias":_s.f.ias_kt})
	if end-start > CAPACITY:
		for at in range(start, start + HZ, SNAPSHOT_STRIDE):
			_checkpoints.erase(at)
		marks.pop_front()
		start += HZ
		for when in _events.keys():
			if when < start: _events.erase(when)


func manual(fault: StringName) -> void:
	if not _events.has(end): _events[end] = []
	_events[end].append(fault)


func record(c: Dictionary) -> void:
	if _crash >= 0 and end-_crash > 8*HZ: return
	var index := (end % (CAPACITY+HZ))*CHANNELS
	_samples[index] = c.pitch
	_samples[index+1] = c.roll
	_samples[index+2] = c.yaw
	_samples[index+3] = c.throttle
	_samples[index+4] = c.brake
	_samples[index+5] = c.flaps
	_samples[index+6] = c.trim
	_samples[index+7] = c.mixture
	_samples[index+8] = int(c.assisted) + 2*int(c.fuel) + 4*int(c.ignition) + 8*int(c.pump) \
			+ 16*int(c.pitot_heat) + 32*int(c.starter) + 64*int(c.auto_rudder)
	end += 1
	if _s.f.crashed and _crash < 0: _crash = end
	if end % SNAPSHOT_STRIDE == 0: _save_frame()


func _read(at: int) -> Dictionary:
	if at < 0: return _initial.duplicate()
	var i := (at % (CAPACITY+HZ))*CHANNELS
	var bits := int(_samples[i+8])
	return {"pitch":_samples[i],"roll":_samples[i+1],"yaw":_samples[i+2],
		"throttle":_samples[i+3],"brake":_samples[i+4],"flaps":_samples[i+5],
		"trim":_samples[i+6],"mixture":_samples[i+7],"assisted":bool(bits&1),
		"fuel":bool(bits&2),"ignition":bool(bits&4),"pump":bool(bits&8),
		"pitot_heat":bool(bits&16),"starter":bool(bits&32),"auto_rudder":bool(bits&64)}


func open() -> void:
	_live = _frame.capture()
	playing = false
	rate = 2
	seek(maxi(start,(_crash if _crash>=0 else end)-10*HZ))


func seek(target: int) -> void:
	advanced_events.clear()
	_advance = 0.
	var wanted := clampi(target,start,end)
	tick = wanted - wanted%SNAPSHOT_STRIDE
	_frame.restore(_checkpoints[tick])
	current = _read(tick-1)
	while tick < wanted: _step()


func _step() -> void:
	if _events.has(tick):
		for fault in _events[tick]: _s.trigger(fault)
	current = _read(tick)
	_s.step(DT,current)
	tick += 1


func advance(dt: float) -> void:
	advanced_events.clear()
	if not playing: return
	_advance += dt*HZ*RATES[rate]
	var count := mini(floori(_advance),end-tick)
	_advance -= count
	for _i in count:
		_step()
		if not _s.f.events.is_empty(): advanced_events.append_array(_s.f.events)
	if tick >= end: playing = false


func exit() -> void:
	advanced_events.clear()
	playing = false
	_frame.restore(_live)
	_live.clear()


func take_over() -> Dictionary:
	advanced_events.clear()
	playing = false
	practice = true
	_live.clear()
	end = tick
	_crash = -1
	for at in _checkpoints.keys():
		if at > end: _checkpoints.erase(at)
	for at in _events.keys():
		if at >= end: _events.erase(at)
	while marks.size() and marks[-1].tick > end: marks.pop_back()
	return current.duplicate()
