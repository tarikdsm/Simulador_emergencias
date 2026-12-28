extends Node
## Wind and piston tones track airspeed and engine rpm independently.

const Flight = preload("res://sim/flight.gd")
var engine: AudioStreamPlayer
var wind: AudioStreamPlayer
var rain: AudioStreamPlayer
var horn: AudioStreamPlayer
var impact: AudioStreamPlayer
var roll: AudioStreamPlayer
var flaps: AudioStreamPlayer
var volume := .72
var impact_lock := 0.0


func _ready() -> void:
	engine = _loop(preload("res://audio/engine.ogg"))
	wind = _loop(preload("res://audio/wind.ogg"))
	rain = _loop(preload("res://audio/rain.ogg"))
	roll = _loop(preload("res://audio/rain.ogg"))
	roll.pitch_scale = .57
	horn = _loop(_signal(812.0, 0.51))
	flaps = _loop(_signal(166.0, .31))
	impact = AudioStreamPlayer.new()
	impact.stream = preload("res://audio/impact.ogg")
	add_child(impact)


func _loop(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	if stream is AudioStreamOggVorbis: stream.loop = true
	player.stream = stream
	player.volume_db = -70
	add_child(player)
	player.play()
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


func hit(severity: float, soft: bool) -> void:
	if impact_lock > 0. and severity < .62: return
	impact.pitch_scale = 1.13 if soft else .94
	impact.volume_db = linear_to_db(maxf(.00001,volume*clampf(severity*1.13,.10,1.)))
	impact.play()
	impact_lock = .48


func _fade(p: AudioStreamPlayer, gain: float, dt: float) -> void:
	var target := linear_to_db(maxf(.00005,gain * volume))
	p.volume_db = move_toward(p.volume_db,target,dt*146.)


func update(f: Flight, dt: float, cockpit: bool, storm: bool, flying: bool, menu: bool) -> void:
	impact_lock = maxf(0.,impact_lock-dt)
	var level := 1. if flying else (.15 if menu else 0.)
	var motor := (.33+.56*f.power) if f.engine_running else .05 * minf(f.rpm/1300.,1.)
	var hiss := clampf(f.tas_kt/120.,0.,1.4)
	engine.pitch_scale = clampf(f.rpm/2250.,.35,1.44)
	wind.pitch_scale = .68+.49*hiss
	_fade(engine, motor*(.54 if cockpit else .85)*level,dt)
	_fade(wind, hiss*hiss*(.48 if cockpit else .87)*level,dt)
	_fade(rain, (.79 if cockpit else .57)*level if storm else 0.,dt)
	_fade(horn, .34*level if f.stall_warning and not f.crashed and not f.on_ground else 0.,dt)
	var travelling := minf(f.gs_kt/35.,1.) if f.on_ground else 0.
	_fade(roll, travelling * (.2 if f.surface == &"paved" else .68)*level,dt)
	var moving := not is_equal_approx(f.flaps, f.flap_target) and not f.failures.has(&"flaps") and f.volts>0
	_fade(flaps, level*.062 if moving else 0.,dt)
