# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Estado determinístico e separação entre o clima visível e o vento do voo.
const Region = preload("res://world/region.gd")
const Weather = preload("res://world/weather.gd")
const Landscape = preload("res://world/landscape.gd")
const Sortie = preload("res://play/sortie.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 10: printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var region := Region.new()
	var world := Landscape.new()
	root.add_child(world)
	world.build(region)
	var env := world.environment
	var sun := world.sun
	var climate := world.climate
	var probe := Vector3(0., 118., 2420.)
	check(climate.profile == Weather.SkyMode.DAY, "céu padrão")
	check(is_equal_approx(sun.light_energy, 1.5) and is_equal_approx(env.fog_density, .000074), "dia")
	check(is_equal_approx(env.background_energy_multiplier, 1.42), "exposição do dia")
	for weather in [0, 1, 2]:
		region.weather = weather
		region.clock = 6.
		var wind := region.wind(probe)
		for daylight in [0, 1, 2, 3]:
			world.set_weather(weather, daylight)
			var profile: int = Weather.SkyMode.STORM if weather == 2 else daylight
			if daylight == 3:
				profile = Weather.SkyMode.MOON_STORM if weather == 2 else Weather.SkyMode.MOON
			check(climate.profile == profile, "prioridade da tempestade")
			check(climate._air.visible == (weather == 2 or profile == Weather.SkyMode.MIST), "ativação do volume")
			check(region.wind(probe) == wind and region.weather == weather, "vento e rajada")
			check(region.clock == 6., "relógio do voo")
			var sky := world.sky_material
			check(sky.get_shader_parameter(&"moonlit") == (daylight == 3), "céu noturno")
			check(sky.get_shader_parameter(&"overcast") == (daylight == 3 and weather == 2), "lua encoberta")
			if daylight == 3:
				check(sky.get_shader_parameter(&"panorama") == null, "céu procedural")
				check(sky.get_shader_parameter(&"moon_direction") == sun.basis.z, "lua e luz alinhadas")
				check(sun.light_energy > 0. and sun.light_energy < .5, "luz natural da noite")
				check((env.fog_density > .00025) == (weather == 2), "alcance na chuva noturna")
			else:
				check(sky.get_shader_parameter(&"panorama") == Weather.PANORAMAS[profile], "HDRI")
			var expected := 1. if weather == 2 else 0.
			check(world.terrain_material.get_shader_parameter(&"wet") == expected, "água no asfalto")
			check(world.lake_material.get_shader_parameter(&"storm") == expected, "água do lago")
			if profile in [Weather.SkyMode.SUNSET, Weather.SkyMode.MIST] or daylight == 3:
				var azimuth := 331. if profile == Weather.SkyMode.SUNSET else 35.
				var elevation := 10. if profile == Weather.SkyMode.SUNSET else 12.
				if daylight == 3:
					azimuth = Weather.MOON_AZIMUTH
					elevation = Weather.MOON_ELEVATION
				var direction := sun.basis.z
				var bearing := fposmod(rad_to_deg(atan2(direction.x, -direction.z)), 360.)
				check(absf(bearing - azimuth) < .01, "azimute do astro")
				check(absf(rad_to_deg(asin(direction.y)) - elevation) < .01, "elevação do astro")
	for daylight in [1, 3]:
		world.set_weather(2, daylight)
		region.clock = 8.1
		world.update_view(probe, 1)
		var energy := sun.light_energy
		var base := Weather.MOON_STORM_ENERGY if daylight == 3 else .37
		var ceiling := .22 if daylight == 3 else .59
		check(energy > base and energy <= ceiling, "clarão suave")
		for t in [8.1, 9., 8.1, 55.1, 0.]:
			region.clock = t
			world.set_weather(2, 3 if daylight == 3 else 2)
			world.update_view(probe, 1)
			var expected := energy if t == 8.1 or t == 55.1 else base
			check(is_equal_approx(sun.light_energy, expected), "pausa e retorno no replay")
	for i in 1200:
		var t := float(i) / 120.
		var pulse := Weather.pulse(t)
		check(pulse >= 0. and pulse <= 1., "intensidade do clarão")
		check(absf(pulse - Weather.pulse(t + 47.)) < .00001, "repetição")
	world.set_weather(0)
	check(is_equal_approx(sun.light_energy, 1.5), "restaurar luz")
	check(is_equal_approx(env.fog_density, .000074), "restaurar névoa")
	check(is_equal_approx(env.fog_height, 50.) and is_equal_approx(env.fog_height_density, .00049), "altura da névoa")
	check(is_equal_approx(env.ambient_light_energy, .31) and is_equal_approx(env.adjustment_contrast, 1.085), "contraste diurno")
	check(not world.sky_material.get_shader_parameter(&"moonlit"), "encerrar a noite")
	check(not climate._air.visible, "sem camada volumétrica ao sol")
	_compare_flights(region, world)
	print("WEATHER checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _compare_flights(region: Region, world: Landscape) -> void:
	# O horário não muda a trajetória. A metade final de cada ensaio
	# inclui uma tempestade com rajadas idênticas nas duas aeronaves.
	var reference := Sortie.new(Region.new())
	var rendered := Sortie.new(region)
	for preset in [3, 4, 5]:
		for flight in [reference, rendered]:
			flight.origin = 2
			flight.wind_offset = 2.5
		reference.sky = 0
		rendered.sky = preset
		reference.begin(0)
		rendered.begin(0)
		check(region.daylight == preset - 2 and region.weather == 0, "seleção do horário")
		for tick in 1200:
			if tick == 600:
				reference.trigger(&"storm")
				rendered.trigger(&"storm")
				check(region.daylight == preset - 2 and region.weather == 2, "horário em tempestade manual")
			reference.step(1. / 120., {})
			rendered.step(1. / 120., {})
			if tick % 2 == 0:
				world.set_weather(region.weather, region.daylight)
				world.update_view(rendered.f.position, 1)
			check(rendered.f.position == reference.f.position and rendered.f.velocity == reference.f.velocity
					and rendered.f.basis == reference.f.basis, "trajetória a 120 Hz")
