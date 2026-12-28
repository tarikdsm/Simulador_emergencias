# SPDX-License-Identifier: GPL-3.0-only
extends Node
## Medição no modelo de exportação Windows, sem renderização nem FPS variável.
## Executar por sim_benchmark.ps1. O gerador usa esta mesma cena nas duas versões.

const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const Grid := preload("res://world/obstacles.gd")
const STEP := 1.0 / 120.0
const SAMPLES := 7200


func _ready() -> void:
	var data := {}
	for scenario in ["cruise", "runway", "rollover", "wing", "impact", "nose", "nose_after"]:
		data[scenario] = _measure(scenario)
	print("SIM_BENCH ", JSON.stringify(data))
	get_tree().quit()


func _measure(mode: String) -> Dictionary:
	var env := Env.new()
	var f := Flight.new(env)
	var controls := {}
	var steps := 720
	var valid := true
	var has_flex: bool = f.get("flex") != null
	var has_frame: bool = f.get("frame_flex") != null
	var trace := 0
	match mode:
		"cruise":
			controls = {"roll": 0.55}
		"runway":
			controls = {"throttle": 1.0}
		"rollover":
			steps = 240
			env.kind = &"dirt"
			controls = {"assisted": false}
		"wing", "impact":
			# Impacto isolado no primeiro passo também inclui o cálculo das
			# matrizes pelo integrador. O reset propriamente dito fica fora.
			steps = 1 if mode == "impact" else 48
			env.obstacles = Grid.new()
			env.obstacles.add_tree(Vector3(-5.0, 0.0, -0.67 if mode == "impact" else -6.0), 16.0, 0.14)
		"nose", "nose_after":
			steps = 1 if mode == "nose" else 48
			env.obstacles = Grid.new()
			env.obstacles.add_tree(Vector3(0.33, 0.0, -2.45), 16.0, 0.14)
	var times := PackedFloat64Array()
	times.resize(SAMPLES)
	for trial in range(-1, SAMPLES / steps):
		match mode:
			"cruise":
				f.reset(Vector3.UP * 450.0, 85.0)
			"runway":
				f.reset(Vector3.ZERO)
			"rollover":
				f.reset(Vector3.UP * 1.4, 35.0)
				f.fail(&"engine")
				f.basis = Basis(Vector3.RIGHT, deg_to_rad(-12.2))
				f.velocity = Vector3(0.0, -8.75, -20.91)
				f.omega.x = deg_to_rad(16.1)
				f._read_state()
			"wing", "impact", "nose", "nose_after":
				f.reset(Vector3.UP * 7.0, 80.0)
		for i in steps:
			var t := Time.get_ticks_usec()
			f.step(STEP, controls)
			var elapsed := Time.get_ticks_usec() - t
			if trial >= 0:
				times[steps * trial + i] = elapsed
			if trial == 0:
				# Registro diagnóstico da trajetória, fora da janela de medição.
				trace = hash([trace, f.position, f.basis, f.velocity, f.omega, f.ias_kt,
						f.elevator, f.rudder, f.aileron, f.power, f.fuel_l])
		valid = valid and is_equal_approx(f.time_s, STEP * steps) and f.velocity.is_finite()
		match mode:
			"cruise":
				valid = valid and f.bank_deg > 10.0
			"runway":
				valid = valid and f.on_ground and f.gs_kt > 10.0
			"rollover":
				valid = valid and f.crashed and f.basis.y.y < 0.0
			"wing", "impact":
				valid = valid and f.detached.wing_l and not f.detached.wing_r
				if has_flex:
					valid = valid and f.get("flex").wing_l[4].z > 0.10
			"nose", "nose_after":
				valid = valid and f.detached.engine and f.detached.prop
				if has_frame:
					valid = valid and f.get("frame_flex").engine[1].z > 0.02
	times.sort()
	return {
		"p50_us": times[int(SAMPLES * 0.50)],
		"p95_us": times[int(SAMPLES * 0.95)],
		"p99_us": times[int(SAMPLES * 0.99)],
		"max_us": times[-1],
		"samples": SAMPLES,
		"valid": valid,
		"structure": has_flex,
		"frame": has_frame,
		"trace": trace,
		"release": OS.has_feature("release"),
	}
