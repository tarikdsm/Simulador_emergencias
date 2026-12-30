extends RefCounted
## Local preferences, also used by the game's settings and calibration screens.

const PATH := "user://settings.cfg"
const Pilot = preload("res://play/pilot.gd")
var quality := 1
var audio := 72
var fullscreen := false
var hud := true
var trajectory := false
var start_cockpit := false
var vsync := true
var best: Dictionary = {}
var write_enabled := true


func hud_mode() -> int:
	return 0 if not hud else (2 if trajectory else 1)


func set_hud_mode(mode: int) -> void:
	hud = mode != 0
	# H e L3 alteram só a visibilidade e recuperam o último modo usado.
	if hud: trajectory = mode == 2


func load_from_disk(p: Pilot) -> void:
	if not write_enabled: return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK: return
	quality = clampi(cfg.get_value("display","quality",quality),0,2)
	fullscreen = cfg.get_value("display","fullscreen",fullscreen)
	vsync = cfg.get_value("display","vsync",vsync)
	hud = cfg.get_value("display","hud",hud)
	trajectory = cfg.get_value("display","trajectory",false)
	start_cockpit = cfg.get_value("display","cockpit",start_cockpit)
	audio = clampi(cfg.get_value("sound","volume",audio),0,100)
	p.assisted = cfg.get_value("pilot","assisted",true)
	p.auto_rudder = not p.assisted and cfg.get_value("pilot","auto_rudder",false)
	p.sensitivity = clampf(cfg.get_value("pilot","sensitivity",p.sensitivity),.5,1.3)
	p.deadzone = clampf(cfg.get_value("pilot","deadzone",p.deadzone),.02,.35)
	p.camera_sensitivity = clampf(cfg.get_value("pilot","camera",1.),.4,2.)
	p.vibration = cfg.get_value("pilot","vibration",true)
	p.invert_camera = cfg.get_value("pilot","invert_camera",false)
	best = cfg.get_value("log","best",{})


func save(p: Pilot) -> void:
	if not write_enabled: return
	var cfg := ConfigFile.new()
	for k in ["quality","fullscreen","vsync","hud","trajectory"]:
		cfg.set_value("display",k,get(k))
	cfg.set_value("display","cockpit",start_cockpit)
	cfg.set_value("sound","volume",audio)
	cfg.set_value("pilot","assisted",p.assisted)
	cfg.set_value("pilot","auto_rudder",p.auto_rudder)
	cfg.set_value("pilot","sensitivity",p.sensitivity)
	cfg.set_value("pilot","deadzone",p.deadzone)
	cfg.set_value("pilot","camera",p.camera_sensitivity)
	cfg.set_value("pilot","vibration",p.vibration)
	cfg.set_value("pilot","invert_camera",p.invert_camera)
	cfg.set_value("log","best",best)
	var err := cfg.save(PATH)
	if err != OK: push_warning("Falha ao salvar ajustes: " + error_string(err))
