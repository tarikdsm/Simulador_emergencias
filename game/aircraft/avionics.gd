# SPDX-License-Identifier: GPL-3.0-only
extends Node2D
## Um atlas dinâmico de 640 x 800 alimenta três visores na pilha central.
## A carta mantém o norte para cima. Posições e direções usam os eixos do jogo.

const Flight := preload("res://sim/flight.gd")
const FONT := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const Region := preload("res://world/region.gd")
const LAND := preload("res://art/terrain/albedo.png")
const WHITE := Color("f3fcff")
const CYAN := Color("61e3fa")
const GREEN := Color("76f2ba")
const AMBER := Color("ffc052")
const RED := Color("ff6240")
const DARK := Color("0a141b")
const CENTRE := Vector2(320, 271)
const SIZE := Vector2i(640, 800)
const STRIPS := [[Region.AIRFIELD, 600.], [Region.AUX_WEST, 440.], [Region.AUX_EAST, 385.]]

var _flight: Flight
var _cooldown := 0.0
var _in_cabin := false


func sync(f: Flight, dt: float, cockpit: bool) -> void:
	_cooldown -= dt
	var changed: bool = _in_cabin != cockpit or _flight != f
	_in_cabin = cockpit
	if _cooldown > 0.0 and not changed:
		return
	_flight = f
	_cooldown = .1 if cockpit else .5
	queue_redraw()
	get_viewport().render_target_update_mode = SubViewport.UPDATE_ONCE


func reset() -> void:
	_cooldown = 0.0


func _label(x: float, y: float, text: String, height: int, tint: Color) -> void:
	var w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	draw_string(FONT, Vector2(x - w * .5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)


func _chart() -> void:
	var here := Vector2(_flight.position.x, _flight.position.z)
	var nearest := INF
	for strip in STRIPS:
		nearest = minf(nearest, here.distance_to(strip[0]))
	# Keep the closest landing area on-screen, including at the 4.4 km spawn.
	var scale_factor := clampf(162.0 / (nearest + 470.), .006, .185)
	var size := LAND.get_size()
	var scale_to_texel := size / (2.0 * Region.HALF)
	var src := Rect2((here + Vector2.ONE * Region.HALF - CENTRE / scale_factor) * scale_to_texel,
			Vector2(640, 480) / scale_factor * scale_to_texel)
	draw_texture_rect_region(LAND, Rect2(0, 0, 640, 480), src, Color("80a3ad"))
	for r in [1000., 2000., 3000.]:
		draw_arc(CENTRE, r * scale_factor, 0., TAU, 80, Color(0.61, 0.86, 0.89, 0.5), 3.0, true)
	for strip in STRIPS:
		var offset: Vector2 = strip[0] - here
		var p := CENTRE + offset * scale_factor
		var length: float = strip[1] * scale_factor
		var color := CYAN if strip[0] == Region.AIRFIELD else AMBER
		draw_dashed_line(p - Vector2(0, 440), p + Vector2(0, 440), color, 3., 15.)
		draw_line(p - Vector2(0, length), p + Vector2(0, length), DARK, 25.)
		draw_line(p - Vector2(0, length), p + Vector2(0, length), color, 14.)
		if offset.length() * scale_factor > 61.0:
			var tag := "36" if strip[0] == Region.AIRFIELD else ("T" if strip[0] == Region.AUX_WEST else "G")
			_label(p.x+45, p.y+14, tag, 42, color)
	var heading := deg_to_rad(_flight.heading_deg)
	var track := Vector2(_flight.velocity.x, _flight.velocity.z)
	draw_line(CENTRE, CENTRE + track.limit_length(90.) * 1.9, Color("ff7ce7"), 6., true)
	draw_set_transform(CENTRE, heading)
	draw_line(Vector2(0, -33), Vector2(0, 27), WHITE, 10., true)
	draw_line(Vector2(-36, 0), Vector2(36, 0), WHITE, 9., true)
	draw_line(Vector2(-16, 22), Vector2(16, 22), WHITE, 8., true)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(0, 0, 640, 88), DARK)
	_label(65, 58, "HDG", 40, CYAN)
	_label(190, 65, "%03d°" % (roundi(_flight.heading_deg) % 360), 69, WHITE)
	_label(384, 58, "GS", 40, CYAN)
	_label(511, 65, "%d KT" % roundi(_flight.gs_kt), 63, WHITE)
	draw_rect(Rect2(0, 416, 640, 64), DARK)
	_label(64, 463, "N ↑", 42, CYAN)
	_label(218, 463, "AGL", 41, CYAN)
	_label(419, 466, "%d FT" % maxi(0, roundi(_flight.agl_m / .3048)), 54, WHITE)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 800), DARK)
	if not _flight or _flight.volts < 1.0:
		return
	_chart()
	draw_rect(Rect2(0, 480, 640, 320), DARK)
	draw_line(Vector2(320, 496), Vector2(320, 658), Color("577b7c"), 3.)
	_label(158, 542, "ALT  FT", 44, CYAN)
	_label(486, 542, "VS  FPM", 44, CYAN)
	_label(158, 641, "%d" % roundi(_flight.alt_ft), 98, WHITE)
	_label(486, 641, "%+d" % (roundi(_flight.vsi_fpm / 10.0)*10), 95,
		AMBER if _flight.vsi_fpm < -900. else GREEN)
	var line := "%d RPM     %d L" % [roundi(_flight.rpm), roundi(_flight.fuel_l)]
	var tint := GREEN
	if _flight.EngineBay.active_fraction(_flight) > 0.:
		line = "FOGO   MOTOR"
		tint = RED
	elif _flight.fire > 0.:
		line = "FUMAÇA"
		tint = AMBER
	elif not _flight.engine_running:
		line = "MOTOR   INOP."
		tint = RED
	elif _flight.stall_warning:
		line = "ESTOL"
		tint = AMBER
	elif _flight.volts < 25.0:
		line = "BATERIA   %.1f V" % _flight.volts
		tint = AMBER
	elif _flight.fuel_l < 20.0:
		line = "COMB.    %.1f L" % _flight.fuel_l
		tint = AMBER
	_label(320, 766, line, 74, tint)
