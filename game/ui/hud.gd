# SPDX-License-Identifier: GPL-3.0-only
extends Control
## Camada de leitura. Nunca consome um comando, interrompe o relógio ou altera o voo.

const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Settings = preload("res://play/settings.gd")
const Aero = preload("res://sim/aero.gd")
const Chart = preload("res://ui/hud_chart.gd")
const REGULAR := preload("res://art/fonts/Barlow-Regular.ttf")
const MEDIUM := preload("res://art/fonts/Barlow-SemiBold.ttf")
const NUM := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const IVORY := Color("f5f3eb")
const ACCENT := Color("ffb656")
const MINT := Color("8bd8c4")
const INK := Color("0a1a21")
const PALE := Color("c1d3d3")
const LINE := Color(IVORY, .2)
const MARGIN := Vector2(48, 44)
const MAP_SIZE := Vector2(648, 960)
const HELP_SIZE := Vector2(552, 976)
const STRIP_SIZE := Vector2(464, 92)
const MOTION_HEIGHT := 36.
const MIN_MOTION_MS := 5.

var _chart := Chart.new()
var _sortie: Sortie
var _pilot: Pilot
var _overlay: StringName
var _fault_index := 0
var _toast := ""
var _crash_tip_end := -1.
var _outside := false
var _cockpit := false
var _readings := Vector4i.ZERO
var _lever := 0
var _flaps := 0
var _trajectory := false
var _motion := Vector2i.ZERO
var _path_mark := Vector2.INF
var _nose_mark := Vector2.INF


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_chart.visible = false
	add_child(_chart)
	resized.connect(_resize)


func _resize() -> void:
	_chart.position = _panel_position(MAP_SIZE) + Vector2(24, 84)
	queue_redraw()


func _panel_position(dimensions: Vector2) -> Vector2:
	return Vector2(size.x - dimensions.x - MARGIN.x, .5 * (size.y - dimensions.y)).round()


func set_elevation(texture: Texture2D) -> void:
	_chart.set_elevation(texture)


func refresh(sortie: Sortie, pilot: Pilot, settings: Settings, cockpit: bool,
		overlay: StringName, fault_index: int, toast: String, camera: Camera3D = null) -> void:
	var outside := settings.hud and not cockpit
	if not sortie.f.crashed:
		_crash_tip_end = -1.
	elif not settings.hud:
		_crash_tip_end = 0.
	else:
		if _crash_tip_end<0.: _crash_tip_end = sortie.elapsed+5.
		if sortie.elapsed<_crash_tip_end and toast.is_empty() and overlay.is_empty():
			toast = _crash_hint(pilot.prefer_pad)
	var dirty := outside != _outside or _toast != toast or _overlay != overlay
	_sortie = sortie
	_pilot = pilot
	_outside = outside
	_cockpit = cockpit
	_overlay = overlay
	_fault_index = wrapi(fault_index, 0, Sortie.FAULTS.size())
	_toast = toast
	if outside:
		var f := sortie.f
		var values := Vector4i(roundi(f.ias_kt), maxi(0, roundi(f.agl_m / Aero.FT)),
				roundi(f.power * 100.), wrapi(roundi(f.heading_deg), 0, 360))
		var lever := roundi(f.throttle * 100.)
		var flaps := roundi(f.flaps)
		dirty = dirty or _readings != values or _flaps != flaps or _lever != lever
		_readings = values
		_lever = lever
		_flaps = flaps
	if _trajectory or (outside and settings.trajectory):
		dirty = _update_motion(camera if outside and settings.trajectory and overlay.is_empty() else null) or dirty
	_chart.visible = overlay == &"map"
	if _chart.visible:
		_chart.sync(sortie.f)
	if dirty or not overlay.is_empty():
		queue_redraw()


func _project(camera: Camera3D, direction: Vector3) -> Vector2:
	# Um raio a partir do olho evita paralaxe e não prevê ponto de impacto.
	var point := camera.global_position + direction * 1024.
	if camera.is_position_behind(point): return Vector2.INF
	var at := camera.unproject_position(point)
	if not Rect2(Vector2.ZERO,size).grow(-28.).has_point(at): return Vector2.INF
	if at.x < MARGIN.x+STRIP_SIZE.x+28. and at.y > size.y-MARGIN.y-STRIP_SIZE.y-MOTION_HEIGHT-28.:
		return Vector2.INF
	if not _toast.is_empty() and at.y < MARGIN.y+81.: return Vector2.INF
	return at


func _update_motion(camera: Camera3D) -> bool:
	var f := _sortie.f
	var velocity := f.cg_velocity()
	var active := camera != null and not f.on_ground and not f.in_water and not f.crashed and f.impact < .02 \
			and velocity.length_squared() >= MIN_MOTION_MS*MIN_MOTION_MS
	var changed := active != _trajectory
	_trajectory = active
	if not active:
		_path_mark = Vector2.INF
		_nose_mark = Vector2.INF
		return changed
	var path := _project(camera,velocity.normalized())
	var nose := _project(camera,-f.basis.z)
	var motion := Vector2i(roundi(Vector2(velocity.x,velocity.z).length()*10.),roundi(velocity.y*10.))
	changed = changed or path != _path_mark or nose != _nose_mark or motion != _motion
	_path_mark = path
	_nose_mark = nose
	_motion = motion
	return changed


static func draw_marker(canvas: CanvasItem, at: Vector2, path: bool) -> void:
	for outline in [true,false]:
		var width := 5.5 if outline else 2.5
		var color := Color(INK,.85) if outline else (MINT if path else ACCENT)
		if path:
			canvas.draw_circle(at,10.,color,false,width,true)
			canvas.draw_line(at+Vector2(-23,0),at+Vector2(-10,0),color,width,true)
			canvas.draw_line(at+Vector2(10,0),at+Vector2(23,0),color,width,true)
			canvas.draw_line(at+Vector2(0,-17),at+Vector2(0,-10),color,width,true)
		else:
			canvas.draw_polyline(PackedVector2Array([at+Vector2(-6,2.5),at+Vector2(0,-2.5),at+Vector2(6,2.5)]),color,width,true)


func _draw() -> void:
	if not _sortie:
		return
	if _outside:
		if _path_mark.is_finite(): draw_marker(self,_path_mark,true)
		if _nose_mark.is_finite(): draw_marker(self,_nose_mark,false)
		draw_set_transform(Vector2(MARGIN.x, size.y - MARGIN.y - STRIP_SIZE.y - (MOTION_HEIGHT if _trajectory else 0.)))
		_instruments()
	match _overlay:
		&"map":
			draw_set_transform(_panel_position(MAP_SIZE))
			_map()
		&"help":
			draw_set_transform(_panel_position(HELP_SIZE))
			_help()
		&"systems", &"faults":
			var dims := Vector2(478, 124)
			var corner := size - MARGIN - dims
			if _cockpit:
				corner.x = MARGIN.x
			draw_set_transform(corner)
			_selector(dims)
	if not _toast.is_empty():
		var w := minf(_text_width(_toast, 22) + 48., 980.)
		var x := (size.x - w) * .5
		if _overlay in [&"map", &"help"]:
			x = (size.x - MAP_SIZE.x - w - MARGIN.x) * .5
		draw_set_transform(Vector2(x, MARGIN.y).round())
		_plate(Vector2(w, 53), .88)
		_text(24, 34, _toast, 22)
	draw_set_transform(Vector2.ZERO)


func _text_width(value: String, height: int, font: Font = MEDIUM) -> float:
	return font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x


func _text(x: float, y: float, value: String, height: int,
		tint := IVORY, font: Font = MEDIUM) -> void:
	draw_string(font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)


func _right(x: float, y: float, value: String, height: int,
		tint := IVORY, font: Font = MEDIUM) -> void:
	_text(x - _text_width(value, height, font), y, value, height, tint, font)


func _plate(dims: Vector2, opacity := .95) -> void:
	var w := dims.x
	var h := dims.y
	var outline := PackedVector2Array([Vector2.ZERO, Vector2(w - 14., 0.), Vector2(w, 14.),
			dims, Vector2(0., h)])
	var shade := Color(INK, opacity)
	var light := Color(.083, .168, .192, opacity)
	draw_polygon(outline, PackedColorArray([light, shade, shade, shade, shade]))
	outline.append(Vector2.ZERO)
	draw_polyline(outline, Color(IVORY, .18), 1.4, true)
	draw_rect(Rect2(0, 0, 46, 3), ACCENT)


func _value(x: float, width: float, value: int, unit: String) -> void:
	var digits := str(value)
	var height := 46
	var room := width - _text_width(unit, 20) - 6.
	var span := _text_width(digits, height, NUM)
	if span > room:
		height = floori(height * room / span)
		span = _text_width(digits, height, NUM)
	_text(x, 74, digits, height, IVORY, NUM)
	_text(x + span + 5., 73, unit, 20, PALE)


func _instruments() -> void:
	_plate(STRIP_SIZE + Vector2(0,MOTION_HEIGHT) if _trajectory else STRIP_SIZE, .81)
	_text(18, 30, "IAS", 18, PALE)
	_text(123, 30, "AGL", 18, PALE)
	_text(253, 30, "POTÊNCIA", 18, PALE)
	_value(17, 81, _readings.x, "kt")
	_value(122, 105, _readings.y, "ft")
	_value(252, 86, _readings.z, "%")
	draw_rect(Rect2(346, 21, 4, 53), Color(IVORY, .24))
	# A manete pode estar avançada mesmo com o motor parado.
	var travel := float(_lever) * .53
	draw_rect(Rect2(346, 74 - travel, 4, travel), ACCENT)
	for x in [106, 236, 365]:
		draw_line(Vector2(x, 20), Vector2(x, 74), LINE)
	var at := Vector2(393, 32)
	var needle := Vector2.UP.rotated(deg_to_rad(_readings.w))
	draw_circle(at, 10., Color(PALE, .75), false, 1.5, true)
	draw_colored_polygon(PackedVector2Array([at + needle * 9., at - needle * 4. + needle.orthogonal() * 4.,
			at - needle * 1.5, at - needle * 4. - needle.orthogonal() * 4.]), ACCENT)
	_right(446, 39, "%03d°" % _readings.w, 23, IVORY, NUM)
	var pivot := Vector2(394, 62)
	draw_polyline(PackedVector2Array([pivot, pivot + Vector2(-8, -3),
			pivot + Vector2(-13, -1), pivot + Vector2(-12, 1), pivot]), PALE, 1.6, true)
	draw_line(pivot, pivot + Vector2.RIGHT.rotated(deg_to_rad(_flaps)) * 11., ACCENT, 2.5, true)
	_right(446, 70, "%d°" % _flaps, 23, IVORY, NUM)
	if _trajectory:
		draw_line(Vector2(18,92),Vector2(446,92),LINE)
		_text(18,117,"Horizontal",19,PALE)
		_right(220,117,("%.1f m/s" % (_motion.x*.1)).replace(".",","),22,MINT)
		_text(252,117,"Vertical",19,PALE)
		var vertical := ("%+.1f m/s" % (_motion.y*.1)).replace(".",",") if _motion.y else "0,0 m/s"
		_right(446,117,vertical,22,MINT)


func _selector(dims: Vector2) -> void:
	var fault := _overlay == &"faults"
	var index := _fault_index if fault else _pilot.system_index
	var count := Sortie.FAULTS.size() if fault else Pilot.SYSTEMS.size()
	var title := "PANES" if fault else "SISTEMAS"
	var label: String = Sortie.NAMES[Sortie.FAULTS[index]] if fault else Pilot.SYSTEMS[index]
	var action := "Aplicar" if fault else ("Segurar" if index == 4 else "Acionar")
	_plate(dims, .91)
	_text(21, 29, title, 18, ACCENT)
	_right(dims.x - 21, 29, "%02d  /  %02d" % [index + 1, count], 18, PALE)
	_text(20, 68, label, 30)
	if not fault:
		_right(dims.x - 21, 67, _pilot.system_state(), 21, ACCENT)
	var pad := _pilot.prefer_pad
	_key(22, 98, "left" if pad else "K")
	_key(56, 98, "right" if pad else "L")
	_text(94, 105, "Escolher", 20, PALE, REGULAR)
	_key(198, 98, "up" if pad else "I")
	_text(236, 105, action, 20, PALE, REGULAR)
	if fault:
		_key(346, 98, "down" if pad else "B")
		_text(384, 105, "Fechar", 20, PALE, REGULAR)


func _key(x: float, y: float, icon: String) -> void:
	var center := Vector2(x + 14., y)
	match icon:
		"square":
			draw_rect(Rect2(center - Vector2(9, 9), Vector2(18, 18)), IVORY, false, 2.)
		"cross":
			draw_line(center - Vector2(9, 9), center + Vector2(9, 9), IVORY, 2.5, true)
			draw_line(center - Vector2(-9, 9), center + Vector2(-9, 9), IVORY, 2.5, true)
		"circle":
			draw_circle(center, 10., IVORY, false, 2.3, true)
		"triangle":
			var p := center - Vector2(0, 11)
			draw_polyline(PackedVector2Array([p, center + Vector2(-11, 9),
					center + Vector2(11, 9), p]), IVORY, 2.3, true)
		"up", "down", "left", "right":
			var axis: Vector2 = {"up":Vector2.UP, "down":Vector2.DOWN,
					"left":Vector2.LEFT, "right":Vector2.RIGHT}[icon]
			var tip := center + 8. * axis
			draw_line(center - 8. * axis, tip, IVORY, 2.)
			draw_polyline(PackedVector2Array([center - axis.orthogonal() * 7.,
					tip, center + axis.orthogonal() * 7.]), IVORY, 2., true)
		_:
			_text(center.x - .5 * _text_width(icon, 19), y + 7., icon, 19)
	if icon not in ["triangle", "square", "cross", "circle"]:
		draw_rect(Rect2(x, y - 14., 28, 28), Color(PALE, .52), false, 1.6, true)


func _page(dims: Vector2, title: String, close_key: String) -> void:
	_plate(dims)
	_text(24, 54, title, 36)
	var key_width := _text_width(close_key, 20) + 24.
	var x := dims.x - 99. - key_width
	draw_rect(Rect2(x, 25, key_width, 34), Color(PALE, .44), false, 1.6, true)
	_text(x + 12, 49, close_key, 20)
	_right(dims.x - 24, 49, "Fechar", 20, PALE, REGULAR)


func _crash_hint(pad: bool) -> String:
	return "Acidente   ·   Pause com %s. Escolha Rever voo ou use %s para ver o piloto." % [
		"Options" if pad else "Esc","Touchpad" if pad else "P"]


func _situation(y: float, width: float) -> void:
	var title: String = _sortie.title()
	_text(24, y, title, 26, ACCENT)
	var tip := _crash_hint(_pilot.prefer_pad) if _sortie.f.crashed else _sortie.tip()
	draw_multiline_string(REGULAR, Vector2(24, y + 34.), tip,
			HORIZONTAL_ALIGNMENT_LEFT, width - 48., 23, 3, IVORY)


func _map() -> void:
	_page(MAP_SIZE, "Mapa de voo", "Create" if _pilot.prefer_pad else "Tab")
	var f := _sortie.f
	var here := Vector2(f.position.x, f.position.z)
	var wind := Vector2(f.wind.x, f.wind.z)
	var kt := roundi(wind.length() / Aero.KT)
	var weather := "Vento calmo" if kt < 1 else "Vento de %03d° a %d kt" % [Chart.course(-wind), kt]
	_text(24, 580, "Proa %03d°" % wrapi(roundi(f.heading_deg), 0, 360), 23, ACCENT)
	_text(186, 580, weather, 22)
	_right(624, 580, "Comb. %d L" % roundi(f.fuel_l), 22)
	draw_line(Vector2(24, 601), Vector2(624, 601), LINE)
	_text(24, 635, "PISTA", 17, PALE)
	_right(261, 635, "EXTENSÃO", 17, PALE)
	_right(376, 635, "CABECEIRA", 17, PALE)
	_right(472, 635, "RUMO", 17, PALE)
	_right(624, 635, "DISTÂNCIA", 17, PALE)
	for i in Chart.CENTERS.size():
		var y := 676 + i * 42
		var offset := Chart.threshold(here, i) - here
		var number := "36" if here.y >= Chart.CENTERS[i].y else "18"
		var distance := "%.1f NM" % (offset.length() / Chart.NM)
		if offset.length() < .5 * Chart.NM:
			distance = "%d m" % roundi(offset.length())
		_text(24, y, Chart.NAMES[i], 23, IVORY if i == 0 else Color("efdbab"))
		_right(261, y, "%d m" % Chart.LENGTHS[i], 23, IVORY, REGULAR)
		if Chart.on_strip(here, i):
			_right(624, y, "Na pista" if f.on_ground else "Sobre a pista", 23, ACCENT)
		else:
			_right(376, y, number, 23)
			_right(472, y, "%03d°" % Chart.course(offset), 23)
			_right(624, y, distance.replace(".", ","), 23)
	draw_line(Vector2(24, 788), Vector2(624, 788), LINE)
	_situation(832, MAP_SIZE.x)


func _section(y: int, label: String) -> void:
	_text(24, y, label, 18, PALE)
	draw_line(Vector2(38 + _text_width(label, 18), y - 5.), Vector2(528, y - 5.), LINE)


func _command(y: int, name_text: String, keyboard: String, pad: String) -> void:
	_text(24, y, name_text, 22, IVORY, REGULAR)
	var keys := pad if _pilot.prefer_pad else keyboard
	if keys.begins_with("@"):
		var symbols := keys.substr(1).split(" ")
		var x := 528 - symbols.size() * 36 + 8
		for icon in symbols:
			_key(x, y - 7, icon)
			x += 36
	else:
		_right(528, y, keys, 22)


func _help() -> void:
	_page(HELP_SIZE, "Ajuda em voo", "Touchpad" if _pilot.prefer_pad else "F1")
	_section(105, "PILOTAGEM")
	_command(146, "Baixar / erguer o nariz", "@up down", "Analógico esquerdo  ↑  ↓")
	_command(186, "Inclinar as asas", "A  /  D", "Analógico esquerdo  ←  →")
	_command(226, "Aumentar / reduzir potência", "W  /  S", "R2  /  L2")
	_command(266, "Leme", "Q  /  E", "L1  /  R1")
	_command(306, "Estender / recolher flaps", "F  /  G", "@square circle")
	_command(346, "Frear", "Espaço", "@cross")
	_section(398, "SISTEMAS E PANES   /   DIRECIONAL" if _pilot.prefer_pad else "SISTEMAS E PANES")
	_command(439, "Escolher", "K  /  L", "@left right")
	_command(479, "Acionar ou segurar a partida", "I", "@up")
	_command(519, "Painel de panes no voo livre", "B", "@down")
	_section(572, "VISTA E NAVEGAÇÃO")
	_command(612, "Olhar ao redor", "Arrastar com botão direito", "Analógico direito")
	_command(652, "Centralizar câmera", "V", "R3")
	_command(692, "Trocar de vista", "C", "@triangle")
	_command(732, "Mostrar / ocultar HUD", "H", "L3")
	_command(772, "Mapa de voo", "Tab", "Create")
	_command(812, "Pausa", "Esc", "Options")
	draw_line(Vector2(24, 837), Vector2(528, 837), LINE)
	_situation(874, HELP_SIZE.x)
