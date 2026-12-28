# SPDX-License-Identifier: GPL-3.0-only
extends Control
## Carta com norte fixo. Usa os mesmos vértices e a mesma cota de água do terreno.

const Region = preload("res://world/region.gd")
const Flight = preload("res://sim/flight.gd")
const FONT := preload("res://art/fonts/Barlow-SemiBold.ttf")
const PAPER := Color("f5f3eb")
const DARK := Color("0a1a21")
const GOLD := Color("ffb656")
const NM := 1852.0
const CENTERS := [Region.AIRFIELD, Region.AUX_WEST, Region.AUX_EAST]
const LENGTHS := [1200, 880, 770]
const WIDTHS := [30, 26, 28]
const NAMES := ["Asfalto", "Terra", "Grama"]
const EXTENT := Vector2(600, 456)
const BASE := Vector2(-700, 0)

var _terrain := ShaderMaterial.new()
var _elevation: Texture2D
var _plane: Vector2
var _heading: float
var _bounds := Rect2()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = EXTENT
	clip_contents = true
	var relief := ColorRect.new()
	relief.size = EXTENT
	relief.mouse_filter = MOUSE_FILTER_IGNORE
	relief.show_behind_parent = true
	_terrain.shader = preload("res://ui/hud_relief.gdshader")
	_terrain.set_shader_parameter("half_width", Region.HALF)
	_terrain.set_shader_parameter("water", Region.WATER)
	_terrain.set_shader_parameter("elevation", _elevation)
	relief.material = _terrain
	add_child(relief)


func set_elevation(texture: Texture2D) -> void:
	_elevation = texture
	_terrain.set_shader_parameter("elevation", texture)


static func course(v: Vector2) -> int:
	return wrapi(roundi(rad_to_deg(atan2(v.x, -v.y))), 0, 360)


static func on_strip(here: Vector2, index: int) -> bool:
	var c: Vector2 = CENTERS[index]
	var offset := (here - c).abs()
	return offset.x <= WIDTHS[index] * .5 and offset.y <= LENGTHS[index] * .5


static func threshold(here: Vector2, index: int) -> Vector2:
	var c: Vector2 = CENTERS[index]
	var half_length: float = .5 * LENGTHS[index]
	return c + Vector2(0., half_length if here.y >= c.y else -half_length)


static func bounds_for(here: Vector2) -> Rect2:
	# Conserva a escala no circuito. Ao sair do vale, mantém pistas e avião no recorte.
	var coverage := Rect2(BASE - Vector2(5350, 4270), Vector2(10700, 8540)).expand(here)
	var m_per_pixel := maxf(coverage.size.x / (EXTENT.x - 108.), coverage.size.y / (EXTENT.y - 88.))
	var span := EXTENT * m_per_pixel
	return Rect2(coverage.get_center() - .5 * span, span)


func sync(f: Flight) -> void:
	var here := Vector2(f.position.x, f.position.z)
	_bounds = bounds_for(here)
	_plane = _local(here)
	_heading = deg_to_rad(f.heading_deg)
	if not _elevation:
		var image := Image.create_from_data(Region.SIDE, Region.SIDE, false, Image.FORMAT_RF,
				f.env.heights.to_byte_array())
		set_elevation(ImageTexture.create_from_image(image))
	_terrain.set_shader_parameter("origin", _bounds.position)
	_terrain.set_shader_parameter("extent", _bounds.size)
	queue_redraw()


func _local(world: Vector2) -> Vector2:
	return (world - _bounds.position) * (EXTENT / _bounds.size)


func _label(pos: Vector2, value: String, color := PAPER, height := 19) -> void:
	draw_string_outline(FONT, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 5, Color(DARK, .78))
	draw_string(FONT, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)


func _strip(i: int) -> void:
	var center := _local(CENTERS[i])
	var half: Vector2 = Vector2.DOWN * .5 * LENGTHS[i] * (EXTENT.y / _bounds.size.y)
	var tint := PAPER if i == 0 else Color("efdbab")
	var top := center - half
	var bottom := center + half
	for d in [Vector2.UP, Vector2.DOWN]:
		var end := top if d.y < 0. else bottom
		draw_dashed_line(end, end + d * (NM * EXTENT.y / _bounds.size.y), Color(tint, .55), 1.4, 6.)
	draw_line(top, bottom, DARK, 12.)
	draw_line(top, bottom, tint, 7.)
	draw_dashed_line(top, bottom, DARK, 1.5, 4.)
	var label: String = "36 / 18" if i == 0 else NAMES[i]
	var offset := Vector2(12, 6) if i != 1 else Vector2(-58, 6)
	if i == 0 and center.distance_to(_local(Region.AUX_EAST)) < 82.:
		offset = Vector2(-66, -13)
	if (_plane - (center + offset + Vector2(24, -6))).length() < 48.:
		offset.y += 42. if _plane.y < center.y else -42.
	_label((center + offset).round(), label, tint)


func _aircraft() -> void:
	# O nariz indica a proa, mesmo com deriva lateral.
	draw_set_transform(_plane, _heading)
	var shape := PackedVector2Array([Vector2(0,-20), Vector2(2.4,-16), Vector2(3,-6),
			Vector2(19,-2), Vector2(19,2), Vector2(3,1), Vector2(2,13), Vector2(8,15),
			Vector2(8,18), Vector2(0,17), Vector2(-8,18), Vector2(-8,15),
			Vector2(-2,13), Vector2(-3,1), Vector2(-19,2), Vector2(-19,-2),
			Vector2(-3,-6), Vector2(-2.4,-16), Vector2(0,-20)])
	draw_polyline(shape, DARK, 5., true)
	draw_colored_polygon(shape, GOLD)
	draw_polyline(shape, GOLD, 1., true)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if _bounds.size.x == 0.:
		return
	var lake := _local(Vector2(-1510, -3360))
	if _plane.distance_to(lake) > 105.:
		_label((lake + Vector2(-54, 5)).round(), "Lago da Pedra", Color("c2f1fa"), 17)
	for i in CENTERS.size():
		_strip(i)
	_aircraft()
	# Norte e escala mudam de lado se o avião se aproximar deles.
	var north := Vector2(EXTENT.x - 30., 35.)
	if (north - _plane).length() < 64.:
		north.x = 30.
	_label(north + Vector2(-6, -5), "N", PAPER, 18)
	draw_colored_polygon(PackedVector2Array([north, north + Vector2(-8, 21),
			north + Vector2(0, 16), north + Vector2(8, 21)]), PAPER)
	var a := Vector2(21, EXTENT.y - 19)
	if _plane.x < 175. and _plane.y > EXTENT.y - 82.:
		a.x = EXTENT.x - 167.
	var b := a + Vector2.RIGHT * (NM * EXTENT.x / _bounds.size.x)
	draw_polyline(PackedVector2Array([a + Vector2.UP * 7., a, b, b + Vector2.UP * 7.]), PAPER, 2.)
	_label(b + Vector2(10, 1), "1 NM", PAPER, 17)
	draw_rect(Rect2(Vector2.ZERO, EXTENT), Color(PAPER, .23), false, 2.)
