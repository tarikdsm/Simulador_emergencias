extends Control
## Keep a light first frame while Godot imports the packed world into memory.

const WORLD := "res://main.tscn"
const BOLD = preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const LABEL = preload("res://art/fonts/Barlow-SemiBold.ttf")
const INK := Color("0e242b")
const GOLD := Color("ffb656")
const PAPER := Color("f7f4ea")
var _bar := 0.
var _label := "Carregando a aeronave"
var _queued := false
var _failed := false
var _old_fps := 0
var _start := 0


func _ready() -> void:
	_start = Time.get_ticks_msec()
	_old_fps = Engine.max_fps
	Engine.max_fps = 60
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 12
	stage(.03,_label)


func stage(distance: float, phase: String) -> void:
	_bar = maxf(distance,_bar)
	_label = phase
	queue_redraw()


func finish(world: Node) -> void:
	var tree := get_tree()
	tree.current_scene = world
	Engine.max_fps = _old_fps
	print("Inicialização em ",Time.get_ticks_msec()-_start," ms")
	queue_free()


func _error() -> void:
	stage(.0,"Falha ao abrir o jogo. Confira os arquivos e reinicie.")
	push_error("Scene could not be loaded")
	_failed = true
	Engine.max_fps = _old_fps
	set_process(false)
	if "--test" in OS.get_cmdline_user_args() or "--benchmark" in OS.get_cmdline_user_args():
		get_tree().quit(1)


func _process(_dt: float) -> void:
	if not _queued:
		_queued = true
		stage(.12,"Carregando instrumentos e paisagem")
		return
	set_process(false)
	# Keep nested GDScript dependencies on the main thread. In 4.8 the
	# threaded scene load left orphaned references during shutdown.
	var scene := ResourceLoader.load(WORLD,"PackedScene") as PackedScene
	if scene==null:
		_error()
		return
	var game = scene.instantiate()
	game.launcher = self
	get_tree().root.add_child(game)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	var center := size*.5
	for j in 4:
		var points := PackedVector2Array()
		var height := .58 + .094*j
		for k in 241:
			var t := k/240.
			var h := height + .068*sin(7.*t+2.*j)+.04*cos(12.4*t+.61*j)
			h += .027*sin(16.2*t+j)*cos(27.*t+3.1*j)+.008*sin(49.*t)*sin(73.*t+j)
			points.append(Vector2(t*size.x,h*size.y))
		points.append(Vector2(size.x,size.y))
		points.append(Vector2(0,size.y))
		draw_colored_polygon(points,[Color("17333a"),Color("132d34"),Color("10282f"),Color("0a2027")][j])
	var mark := center - Vector2(0,216)
	draw_arc(mark,53.,.74,TAU-.74,86,PAPER,3.,true)
	draw_colored_polygon(PackedVector2Array([mark+Vector2(-26,29),mark+Vector2(0,-36),
			mark+Vector2(26,29),mark+Vector2(0,15)]),GOLD)
	draw_line(mark,mark+Vector2(65,0),GOLD,4.,true)
	draw_string(BOLD,Vector2(0,center.y-33.),"SERRA DO VENTO",HORIZONTAL_ALIGNMENT_CENTER,size.x,97,PAPER)
	draw_string(LABEL,Vector2(0,center.y+27.),"SIMULADOR DE EMERGÊNCIAS AÉREAS",
			HORIZONTAL_ALIGNMENT_CENTER,size.x,21,Color("b3cccd"))
	var footer := Vector2(center.x-358.,size.y-165.)
	draw_string(LABEL,footer,_label,HORIZONTAL_ALIGNMENT_LEFT,630.,21,PAPER)
	if not _failed:
		draw_string(LABEL,footer,"%d%%" % roundi(_bar*100.),HORIZONTAL_ALIGNMENT_RIGHT,716.,21,GOLD)
		var origin := footer+Vector2.DOWN*28.
		draw_line(origin,origin+Vector2.RIGHT*716.,Color(PAPER,.17),4.)
		draw_line(origin,origin+Vector2.RIGHT*716.*_bar,GOLD,4.)
