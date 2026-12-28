extends Node
## Wind and piston tones track airspeed and engine rpm independently.

const Flight = preload("res://sim/flight.gd")
var engine: AudioStreamPlayer
var wind: AudioStreamPlayer
var rain: AudioStreamPlayer
var horn: AudioStreamPlayer
var impact: AudioStreamPlayer
var roll: AudioStreamPlayer
var rough: AudioStreamPlayer
var fire: AudioStreamPlayer
var starter: AudioStreamPlayer
var tire: AudioStreamPlayer
var splash: AudioStreamPlayer
var flaps: AudioStreamPlayer
var volume := .72
var impact_lock := 0.0
var _starting := false
var _oneshots: Array[AudioStreamPlayer] = []
var wing := preload("res://audio/wing_sound.gd").new()


func _ready() -> void:
	engine = _loop(preload("res://audio/engine.ogg"))
	wind = _loop(preload("res://audio/wind.ogg"))
	rain = _loop(preload("res://audio/rain.ogg"))
	roll = _loop(preload("res://audio/roll.ogg"))
	rough = _loop(preload("res://audio/grass.ogg"))
	fire = _loop(preload("res://audio/fire.ogg"))
	horn = _loop(_signal(812.0, 0.51))
	flaps = _loop(_signal(166.0, .31))
	impact = _oneshot(preload("res://audio/impact.ogg"))
	starter = _oneshot(preload("res://audio/starter.ogg"))
	tire = _oneshot(preload("res://audio/tire.ogg"))
	splash = _oneshot(preload("res://audio/splash.ogg"))
	wing.bind(self)


func _exit_tree() -> void:
	wing.release()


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


func reset() -> void:
	for player in _oneshots: player.stop()
	wing.reset()
	_starting = false
	impact_lock = 0.


func _cue(player: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if volume<=0.: return
	player.pitch_scale = pitch
	player.volume_db = linear_to_db(volume*clampf(gain,.01,1.))
	player.play()


func hit(severity: float, soft: bool, kind: StringName) -> void:
	if kind == &"water":
		if soft: _cue(splash,.53+severity,.95)
		return
	if soft:
		_cue(tire,.24+severity*1.7,1.11 if kind==&"paved" else .82)
		if severity<.52: return
	if impact_lock>0. or severity<.048: return
	_cue(impact,severity*1.08,.93 if severity>.7 else 1.08)
	impact_lock = .48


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
	impact_lock = maxf(0.,impact_lock-dt)
	for player in _oneshots:
		if player.playing or player.stream_paused:
			if volume<=.0001: player.stop()
			elif player.stream_paused==flying: player.stream_paused = not flying
	var level := 1. if flying else (.15 if menu else 0.)
	var cranking: bool = f._starter_s>0. and not f.engine_running and not (f.in_water or f.detached.engine)
	if cranking and not _starting and flying: _cue(starter,.83,1.1)
	_starting = cranking
	var motor := (.33+.56*f.power) if f.engine_running else .05 * minf(f.rpm/1300.,1.)
	if cranking: motor = .27
	var hiss := clampf(f.tas_kt/120.,0.,1.4)
	engine.pitch_scale = clampf(f.rpm/2250.,.35,1.44)
	wind.pitch_scale = .68+.49*hiss+.065*gust
	_fade(engine, motor*(.54 if cockpit else .85)*level,dt)
	_fade(wind,(hiss*hiss+.58*gust)*(.48 if cockpit else .87)*level,dt)
	_fade(rain,(.79 if cockpit else .57)*level*(1. if storm else wet),dt)
	_fade(horn, .34*level if f.stall_warning and not f.crashed and not f.on_ground else 0.,dt)
	var travelling := smoothstep(.2,23.,f.gs_kt) if f.on_ground and not f.in_water else 0.
	var paved := f.surface == &"paved"
	var speed := minf(f.gs_kt/60.,1.4)
	if travelling>0.:
		roll.pitch_scale = .6+.79*speed
		rough.pitch_scale = .97+.71*speed
	_fade(roll, travelling*(.49 if paved else .71)*level,dt)
	_fade(rough, travelling*.73*level if not paved else 0.,dt)
	_fade(fire, (.34+.46*f.fire)*level if f.fire>.01 and not f.detached.engine and not f.in_water else 0.,dt)
	var moving := not is_equal_approx(f.flaps, f.flap_target) and not f.failures.has(&"flaps") and f.volts>0
	_fade(flaps, level*.062 if moving else 0.,dt)
