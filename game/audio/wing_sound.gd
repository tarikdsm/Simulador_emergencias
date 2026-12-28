# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## The air pulse and the torn edge travel through the air to the observer.
## The separate low thud couples to the cockpit through the airframe.

const Meteor := preload("res://sim/meteor.gd")
const Flight := preload("res://sim/flight.gd")
const Structure := preload("res://sim/structure.gd")
const Hazards := preload("res://sim/hazards.gd")
var pan := AudioEffectPanner.new()
var filter := AudioEffectLowPassFilter.new()
var flyby: AudioStreamPlayer
var shear: AudioStreamPlayer
var jolt: AudioStreamPlayer
var buffet: AudioStreamPlayer
var edge: AudioStreamPlayer
var hail: AudioStreamPlayer
var glass: AudioStreamPlayer
var shell: AudioStreamPlayer
var _ice_contact := -1.
var _bus: StringName
var _whoosh := false
var _impact := false
var _inside := false
var _mix


func bind(mix) -> void:
	_mix = mix
	_bus = StringName("Ala_" + str(mix.get_instance_id()))
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index,_bus)
	filter.cutoff_hz = 16800.
	filter.resonance = .23
	AudioServer.add_bus_effect(index,filter)
	AudioServer.add_bus_effect(index,pan)
	# PCM avoids starting four Vorbis decoders on the impact frame.
	# The WAV importer sets forward looping for buffet, edge and hail.
	flyby = mix._oneshot(preload("res://audio/flyby.wav"))
	shear = mix._oneshot(preload("res://audio/shear.wav"))
	jolt = mix._oneshot(preload("res://audio/jolt.wav"))
	buffet = mix._loop(preload("res://audio/buffet.wav"))
	edge = mix._loop(preload("res://audio/edge.wav"))
	hail = mix._loop(preload("res://audio/hail.wav"))
	glass = mix._oneshot(preload("res://audio/ice_glass.wav"))
	shell = mix._oneshot(preload("res://audio/ice_shell.wav"))
	glass.max_polyphony = 3
	shell.max_polyphony = 4
	for channel in [flyby,shear,buffet,edge]: channel.bus = _bus


func release() -> void:
	if _bus.is_empty(): return
	var i := AudioServer.get_bus_index(_bus)
	if i>0: AudioServer.remove_bus(i)
	_bus = &""


func reset() -> void:
	_ice_contact = -1.
	_whoosh = false
	_impact = false
	for loop in [buffet,edge,hail]:
		if loop and loop.playing: loop.stop()


func weather(f: Flight,h: Hazards,inside: bool,dt: float,live: bool,rate: float) -> void:
	if h.hail>0. or hail.playing:
		hail.pitch_scale = clampf((.77+f.tas_kt*.0037)*sqrt(rate),.55,1.42)
		_mix._fade(hail,h.hail*(.56 if inside else .4) if live else 0.,dt)
	if not live or h.hail_last_s<0. or h.hail_last_s==_ice_contact: return
	_ice_contact = h.hail_last_s
	if f.time_s-h.hail_last_s>maxf(.033,dt*rate+.01): return
	var pitch := clampf((.97+.115*sin(h.hail_hits*1.76))*sqrt(rate),.52,1.4)
	var strength := clampf(.25+.75*h.hail_hit,0.,1.)
	if h.hail_part==&"fuselage":
		_mix._cue(glass,strength*(.85 if inside else .35),pitch)
	else:
		_mix._cue(shell,strength*(.57 if inside else .51),pitch)


func sync(f: Flight,stone: Meteor,camera: Camera3D,inside: bool,dt: float,live: bool,rate: float,lag := 0.) -> void:
	if stone.phase==Meteor.READY and f.perforation.w<=0. and not buffet.playing: return
	if _inside!=inside:
		_inside = inside
		filter.cutoff_hz = 2900. if inside else 16800.
	var p := Flight.METEOR_CENTER if f.perforation.w<=0. else Vector3(f.perforation.x,f.perforation.y,f.perforation.z)
	var source := f.position+f.basis*(p+Structure.offset(f.flex.wing_l,p))
	var to := source-camera.global_position
	var side := clampf(to.normalized().dot(camera.global_basis.x),-.8,.8)
	pan.pan = lerpf(pan.pan,side,1.-exp(-dt*22.))
	var distance_gain := clampf(17./maxf(to.length(),1.),.08,1.)
	var pitch := clampf(sqrt(rate),.62,1.28)
	# Include fractional motion when the inspection slows to 1/40 speed.
	# The peak of the pressure pulse is 133 ms into its source recording.
	var until := stone.started_s+Meteor.LEAD-f.time_s+lag
	if live and not _whoosh and stone.phase==Meteor.FALLING and until<=.158*rate/pitch:
		_whoosh = true
		_mix._cue(flyby,(.33 if inside else .61)*distance_gain,pitch)
	var since := f.time_s-stone.collision_s
	if live and stone.collision_s>=0. and not _impact and since>=0.:
		_impact = true
		# A seek into the aftermath must not retrigger a historical impact.
		if since<=maxf(.04,dt*rate+.009):
			var strength := smoothstep(0.,7400.,stone.spent_j)
			_mix._cue(shear,(.24+.57*strength)*(.59 if inside else 1.)*distance_gain,pitch)
			_mix._cue(jolt,(.37+.59*strength)*(1. if inside else .39)*distance_gain,pitch*.96)
	var active: bool = live and f.perforation.w>0. and not f.detached.wing_l and not f.in_water
	var airflow := sqrt(clampf(f.hole_flow_m3s/3.8,0.,1.42)) if active else 0.
	if airflow>0.:
		# Two overlapping spectra. Pressure flow sets the lower flutter.
		# The sharp edge tracks local flow speed per square metre of opening.
		var jet := f.hole_flow_m3s/(PI*f.perforation.w*f.perforation.w)
		buffet.pitch_scale = clampf((.52+.0056*f.tas_kt)*pitch,.45,1.57)
		edge.pitch_scale = clampf((.58+.022*jet)*pitch,.50,1.86)
	_mix._fade(buffet,airflow*distance_gain*(.32 if inside else .47),dt)
	_mix._fade(edge,airflow*distance_gain*(.14 if inside else .30),dt)
