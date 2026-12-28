# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Two blade passages and two exhaust pulses per revolution on the PT-SDV.
## The isolated loops are referenced to 60 Hz at 1,800 rpm.

const Flight := preload("res://sim/flight.gd")
const SAMPLE_RPM := 1800.
const IDLE_RPM := 730.
var exhaust: AudioStreamPlayer
var prop: AudioStreamPlayer
var idle: AudioStreamPlayer
var pan := AudioEffectPanner.new()
var lowpass := AudioEffectLowPassFilter.new()
var _bus: StringName
var _mix
var _gain := 1.
var _inside := false
var _cut := true
var _direction := 1.


func bind(mix) -> void:
	_mix = mix
	var index := AudioServer.bus_count
	_bus = StringName("Motor_"+str(mix.get_instance_id()))
	AudioServer.add_bus()
	AudioServer.set_bus_name(index,_bus)
	lowpass.cutoff_hz = 16200.
	lowpass.resonance = .24
	AudioServer.add_bus_effect(index,lowpass)
	AudioServer.add_bus_effect(index,pan)
	exhaust = mix._loop(preload("res://audio/exhaust.wav"))
	prop = mix._loop(preload("res://audio/air_screw.wav"))
	idle = mix._loop(preload("res://audio/idle.wav"))
	for channel in [exhaust, prop, idle]: channel.bus = _bus


func release() -> void:
	if _bus.is_empty(): return
	var index := AudioServer.get_bus_index(_bus)
	if index>0: AudioServer.remove_bus(index)
	_bus = &""


func reset() -> void:
	for channel: AudioStreamPlayer in [exhaust, prop, idle]:
		if channel and channel.playing: channel.stop()
	_cut = true
	_gain = 1.
	_direction = 1.
	pan.pan = 0.


func locate(body: Transform3D,camera: Camera3D,dt: float) -> void:
	var ray := (body*Vector3(0.,.02,-1.94))-camera.global_position
	var r := maxf(ray.length(),.05)
	var dir := ray/r
	var blend := 1. if _cut else 1.-exp(-25.*dt)
	_cut = false
	pan.pan = lerpf(pan.pan,clampf(dir.dot(camera.global_basis.x),-.66,.66),blend)
	_gain = lerpf(_gain,clampf(17./r,.07,1.),blend)
	# Propeller noise has a stronger lateral component around the disc.
	var axis := dir.dot(body.basis.z)
	_direction = lerpf(_direction,1.-.24*axis*axis,blend)


func sync(f: Flight,dt: float,inside: bool,cranking: bool,level: float,tempo: float) -> void:
	if inside!=_inside:
		_inside = inside
		lowpass.cutoff_hz = 1680. if inside else 16200.
	var shaft := f.rpm if not (f.detached.engine or f.detached.prop or f.in_water) else 0.
	var drive := f.engine_running and shaft>0.
	var cruise := smoothstep(770.,1480.,shaft)
	var base := _gain*level
	var speed := clampf(shaft/SAMPLE_RPM,.29,1.84)*tempo
	prop.pitch_scale = speed
	exhaust.pitch_scale = speed
	idle.pitch_scale = clampf(shaft/IDLE_RPM,.62,1.84)*tempo
	var rumble := (.15+.33*f.power)*(.64+.36*cruise) if drive else (.073 if cranking else 0.)
	var blades := smoothstep(250.,2550.,shaft)*(.23+.49*f.power if drive else .105)
	var clatter := (1.-cruise)*(.39 if drive else (.18 if cranking else 0.))
	_mix._fade(exhaust,rumble*(.69 if inside else 1.)*base,dt)
	_mix._fade(prop,blades*(.57 if inside else _direction)*base,dt)
	_mix._fade(idle,clatter*(.69 if inside else 1.)*base,dt)
