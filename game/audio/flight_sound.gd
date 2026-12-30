# SPDX-License-Identifier: GPL-3.0-only
extends Node
## Wind and piston tones track airspeed and engine rpm independently.

const Flight = preload("res://sim/flight.gd")
var engine: AudioStreamPlayer
var wind: AudioStreamPlayer
var rain: AudioStreamPlayer
var horn: AudioStreamPlayer
var impact: AudioStreamPlayer
var snap: AudioStreamPlayer
var crumple: AudioStreamPlayer
var skid: AudioStreamPlayer
var roll: AudioStreamPlayer
var rough: AudioStreamPlayer
var fire: AudioStreamPlayer
var starter: AudioStreamPlayer
var tire: AudioStreamPlayer
var splash: AudioStreamPlayer
var flaps: AudioStreamPlayer
var volume := .72
var _starting := false
var _oneshots: Array[AudioStreamPlayer] = []
var wing := preload("res://audio/wing_sound.gd").new()
var piston := preload("res://audio/piston_sound.gd").new()
var _last_work := 0.
var _last_time := -1.
var _grind := 0.
var _broke_at := -1.
var _dent_at := -1.
var _crashed := false
var _tempo := 1.


func _ready() -> void:
	piston.bind(self)
	engine = piston.exhaust
	wind = _loop(preload("res://audio/wind.ogg"))
	rain = _loop(preload("res://audio/rain.ogg"))
	roll = _loop(preload("res://audio/roll.ogg"))
	rough = _loop(preload("res://audio/grass.ogg"))
	fire = _loop(preload("res://audio/fire.ogg"))
	horn = _loop(_signal(812.0, 0.51))
	flaps = _loop(_signal(166.0, .31))
	impact = _oneshot(preload("res://audio/impact.ogg"))
	snap = _oneshot(preload("res://audio/snap.wav"))
	crumple = _oneshot(preload("res://audio/crumple.wav"))
	skid = _loop(preload("res://audio/skid.wav"))
	starter = _oneshot(preload("res://audio/starter.ogg"))
	tire = _oneshot(preload("res://audio/tire.ogg"))
	splash = _oneshot(preload("res://audio/splash.ogg"))
	wing.bind(self)


func _exit_tree() -> void:
	wing.release()
	piston.release()


func _oneshot(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	_oneshots.append(player)
	return player


func _loop(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	if stream is AudioStreamOggVorbis: stream.loop = true
	player.stream = stream
	player.volume_db = -70
	add_child(player)
	return player


## A periodic, non-musical warning buzzer, one second at integer frequencies.
func _signal(hz: float, harmonic: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 22050
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = wav.mix_rate
	var pcm := PackedByteArray()
	pcm.resize(wav.mix_rate*2)
	for i in wav.mix_rate:
		var time := TAU*i/wav.mix_rate
		var phase := hz*time + .21 * sin(13.*time)
		var amplitude := (sin(phase)+harmonic*sin(phase*2.)+.13*sin(phase*3.))*(.88+.11*sin(6.*time))
		pcm.encode_s16(i*2, int(9900*amplitude))
	wav.data = pcm
	return wav


func reset(restored: Flight = null) -> void:
	for player in _oneshots: player.stop()
	wing.reset()
	piston.reset()
	if skid and skid.playing: skid.stop()
	_starting = false
	_last_time = restored.time_s if restored else -1.
	_last_work = restored._contacts.scrape_j if restored else 0.
	_grind = 0.
	_broke_at = -1.
	_dent_at = -1.
	_crashed = restored.crashed if restored else false
	_tempo = 1.


func _cue(player: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if volume<=0.: return
	player.pitch_scale = pitch
	player.volume_db = linear_to_db(volume*clampf(gain,.01,1.))
	player.play()


func contact(event: Dictionary,rate := 1.) -> void:
	# The stone, high-speed ice strikes and combustion have their own cues.
	# A spar torn off by one of those loads still makes its own fracture sound.
	var kind: StringName = event.kind
	var tempo := clampf(sqrt(rate),.58,1.32)
	match event.type:
		&"detach":
			if event.at_s-_broke_at<.17: return
			_broke_at = event.at_s
			var pitch := .92
			match event.part:
				&"prop": pitch = 1.29
				&"gear_l",&"gear_r",&"gear_n": pitch = 1.12
				&"engine": pitch = .76
				&"tail": pitch = 1.02
			_cue(snap,.45 if _crashed else .59,pitch*tempo)
		&"crash":
			if _crashed: return
			_crashed = true
			if kind not in [&"water",&"fire",&"meteor",&"hail",&"overload"]:
				_cue(crumple,.88,tempo*(.92 if event.part==&"fuselage" else 1.04))
		&"touchdown",&"damage":
			if _crashed or kind in [&"fire",&"meteor",&"hail",&"overload"]: return
			var severity: float = event.severity
			if kind==&"water":
				if event.type==&"touchdown": _cue(splash,.53+severity,.95*tempo)
				return
			if event.type==&"touchdown" and String(event.part).begins_with("gear"):
				_cue(tire,.24+severity*1.7,(1.11 if kind==&"paved" else .82)*tempo)
				if severity<.52: return
			if severity<=.065 or event.at_s-_dent_at<.48: return
			_dent_at = event.at_s
			_cue(impact,minf(.46,severity*.83),(1.15-.27*severity)*tempo)


func locate(body: Transform3D,camera: Camera3D,dt: float,rate: float) -> void:
	_tempo = clampf(sqrt(rate),.62,1.3)
	piston.locate(body,camera,dt)


func _scrape(f: Flight,dt: float,cockpit: bool,live: bool) -> void:
	var delta := f.time_s-_last_time
	var current: float = f._contacts.scrape_j
	if _last_time<0. or delta<0. or delta>.28:
		_grind = 0.
	elif delta>0.:
		var watts := maxf(0.,current-_last_work)/delta
		_grind = maxf(_grind*exp(-delta*11.),sqrt(smoothstep(300.,85000.,watts)))
	_last_time = f.time_s
	_last_work = current
	if _grind<.001 and not skid.playing: return
	var gain := .84 if f.surface==&"paved" else .55
	skid.pitch_scale = (.57+.68*minf(f.gs_kt/85.,1.))*_tempo
	_fade(skid,_grind*gain*(.86 if cockpit else 1.) if live and not f.in_water else 0.,dt)


func _fade(p: AudioStreamPlayer, gain: float, dt: float) -> void:
	var target := gain*volume
	if target<.0001:
		if not p.playing: return
		p.volume_db = move_toward(p.volume_db,-75.,dt*220.)
		if p.volume_db<=-64.: p.stop()
		return
	if not p.playing:
		p.volume_db = -52.
		p.play()
	p.volume_db = move_toward(p.volume_db,linear_to_db(target),dt*188.)


func update(f: Flight, dt: float, cockpit: bool, storm: bool, flying: bool, menu: bool,
		wet := 0., gust := 0.) -> void:
	_scrape(f,dt,cockpit,flying)
	for player in _oneshots:
		if player.playing or player.stream_paused:
			if volume<=.0001: player.stop()
			elif player.stream_paused==flying: player.stream_paused = not flying
	var level := 1. if flying else (.15 if menu else 0.)
	var cranking: bool = f._starter_s>0. and not f.engine_running and not (f.in_water or f.detached.engine)
	if cranking and not _starting and flying: _cue(starter,.83,1.1)
	_starting = cranking
	piston.sync(f,dt,cockpit,cranking,level,_tempo)
	var hiss := clampf(f.tas_kt/120.,0.,1.4)
	wind.pitch_scale = (.68+.49*hiss+.065*gust)*_tempo
	_fade(wind,(hiss*hiss+.58*gust)*(.48 if cockpit else .87)*level,dt)
	_fade(rain,(.79 if cockpit else .57)*level*(1. if storm else wet),dt)
	_fade(horn, .34*level if f.stall_warning and not f.crashed and not f.on_ground else 0.,dt)
	var travelling := smoothstep(.2,23.,f.gs_kt) if f.on_ground and not f.in_water and not f.crashed else 0.
	var paved := f.surface == &"paved"
	var speed := minf(f.gs_kt/60.,1.4)
	if travelling>0.:
		roll.pitch_scale = .6+.79*speed
		rough.pitch_scale = .97+.71*speed
	_fade(roll, travelling*(.49 if paved else .71)*level,dt)
	_fade(rough, travelling*.73*level if not paved else 0.,dt)
	var flame: float = f.EngineBay.active_fraction(f)
	_fade(fire, (.34+.46*flame)*level if flame>0. else 0.,dt)
	var moving := not is_equal_approx(f.flaps, f.flap_target) and not f.failures.has(&"flaps") and f.volts>0
	_fade(flaps, level*.062 if moving else 0.,dt)
