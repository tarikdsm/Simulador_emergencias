extends RefCounted
## Single source of terrain heights and weather for dynamics, rendering and replays.

const SIDE := 2049
const STEP := 16.0
const HALF := 16384.0
const WATER := -18.0
const AIRFIELD := Vector2.ZERO
const AUX_WEST := Vector2(-3650, 1570)
const AUX_EAST := Vector2(2120, -260)
const Obstacles = preload("res://world/obstacles.gd")
const Hazards := preload("res://sim/hazards.gd")

var heights: PackedFloat32Array
var obstacles := Obstacles.new(12.0)
var hazards := Hazards.new()
var weather := 0
var daylight := 0
var clock := 0.0
var wind_offset := Vector3.ZERO
var seed_phase := 0.0


func _init(shared := PackedFloat32Array()) -> void:
	# A what-if scenario may read the same terrain, keeping its own weather.
	heights = FileAccess.get_file_as_bytes("res://art/terrain/height.bin").to_float32_array() if shared.is_empty() else shared
	assert(heights.size() == SIDE * SIDE)


func select_sky(preset: int) -> void:
	weather = preset if preset<=2 else 0
	daylight = maxi(0,preset-2)


## Same diagonal as the visual terrain grid. Distinguish the bed from the water surface.
func bed(x: float, z: float) -> float:
	var gx := (x + HALF) / STEP
	var gz := (z + HALF) / STEP
	if gx<0. or gx>=SIDE-1: gx = fposmod(gx,SIDE-1)
	if gz<0. or gz>=SIDE-1: gz = fposmod(gz,SIDE-1)
	var idx := int(gz) * SIDE + int(gx)
	var u := gx - int(gx)
	var v := gz - int(gz)
	if u + v <= 1.0:
		return heights[idx] * (1.0 - u - v) + heights[idx + 1] * u + heights[idx + SIDE] * v
	return heights[idx + SIDE + 1] * (u + v - 1.0) + heights[idx + 1] * (1.0 - v) + heights[idx + SIDE] * (1.0 - u)


func ground(x: float, z: float) -> float:
	return maxf(WATER, bed(x, z))


func surface(x: float, z: float) -> StringName:
	if (absf(x) <= 15.0 and absf(z) <= 600.0) \
			or (absf(x - 57.0) <= 6.0 and absf(z) <= 509.0) \
			or (x > 0.0 and x < 57.0 and absf(absf(z) - 503.0) < 6.0) \
			or (absf(x-191.) < 12. and absf(z-336.) < 34.) \
			or (x > 51.0 and x < 151.0 and z > 52.0 and z < 406.0):
		return &"paved"
	if absf(x - AUX_WEST.x) <= 13.0 and absf(z - AUX_WEST.y) <= 440.0:
		return &"dirt"
	if bed(x, z) <= WATER:
		return &"water"
	return &"grass"


func sweep(a: Vector3, b: Vector3, radius: float) -> Dictionary:
	return obstacles.sweep(a, b, radius)


func may_hit(a: Vector3, b: Vector3, radius: float) -> bool:
	return obstacles.may_hit(a, b, radius)


func wind(p: Vector3) -> Vector3:
	if hazards.microburst_strength > 0.0:
		return ambient_wind(p) + hazards.wind_at(p, ground(p.x, p.z))
	return ambient_wind(p)


func ambient_wind(p: Vector3) -> Vector3:
	if weather == 0:
		return wind_offset
	# Spatially coherent gusts. Fields move with the prevailing wind.
	var t := clock + seed_phase
	var x := (p.x - 5.3 * t) * 0.019
	var z := (p.z + 2.0 * t) * 0.023
	var shear := smoothstep(0.0, 150.0, p.y + 8.0)
	var gust := sin(x + z * 0.4) * cos(t * 0.57) + 0.4 * cos(1.35 * t + z)
	if weather == 1:
		return wind_offset + Vector3(4.7 + 1.3 * gust + shear, sin(t + x) * 0.47, 1.5 + 0.46 * cos(z))
	var downburst := smoothstep(420.0, 40.0, absf(p.z - 1820.0)) * smoothstep(0.0, 85.0, p.y)
	var vertical := 1.6 * sin(0.91 * t + x) + 0.65 * cos(3.47 * t + z * 3.0) - 3.1 * downburst
	return wind_offset + Vector3(5.1 + 2.15 * gust + 1.3 * shear, vertical, 2.6 + 1.75 * sin(z + 0.43 * t))
