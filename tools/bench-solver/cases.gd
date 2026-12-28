# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Condições iguais para os dois modelos, independentes de cena e controles físicos.

const Grid := preload("res://world/obstacles.gd")
const Env := preload("res://tests/sim_env.gd")
const DT := 1.0 / 120.0
const STEPS := {
	"cruise": 720, "meteor": 720, "approach": 720, "rollover": 240,
	"runway": 720, "nose": 240, "tree": 240,
}


static func prepare(f, route: String) -> Dictionary:
	var env: Env = f.env
	env.obstacles = null
	env.kind = &"paved"
	match route:
		"cruise":
			f.reset(Vector3.UP * 450.0, 85.0)
			return {"roll": 0.55}
		"approach":
			f.reset(Vector3.UP * 460.0, 68.0, 0.0, 480.0, 20)
			return {"roll": 0.12, "flaps": 20}
		"meteor":
			# O ensaio mede o voo após a perfuração. A entrada do meteorito
			# fica fora do cronômetro e segue o balanço de sim_meteor.gd.
			f.reset(Vector3.UP * 390.0, 82.0, 0.0, 400.0)
			for i in 240: f.step(DT, {})
			var mass := 5.0
			var radius := pow(3.0 * mass / (4.0 * PI * 3450.0), 1.0 / 3.0)
			var speed := sqrt(2.0 * mass * 9.80665 / (0.68 * f.rho * PI * radius * radius))
			var center: Vector3 = f.METEOR_CENTER
			var arm: Vector3 = center + f.Structure.offset(f.flex.wing_l, center)
			var local: Vector3 = f.basis.transposed() * f.velocity + f.omega.cross(arm)
			f.meteor_hit(center, f.basis.transposed() * Vector3.DOWN * speed - local, mass, radius)
		"rollover":
			env.kind = &"dirt"
			f.reset(Vector3.UP * 1.4, 35.0)
			f.fail(&"engine")
			f.basis = Basis(Vector3.RIGHT, deg_to_rad(-12.2))
			f.velocity = Vector3(0.0, -8.75, -20.91)
			f.omega.x = deg_to_rad(16.1)
			f._read_state()
			return {"assisted": false}
		"runway":
			f.reset(Vector3.ZERO)
			return {"throttle": 1.0}
		"nose", "tree":
			env.obstacles = Grid.new()
			var trunk := Vector3(-5.0, 0.0, -6.0) if route == "tree" else Vector3(0.33, 0.0, -2.45)
			env.obstacles.add_tree(trunk, 16.0, 0.14)
			f.reset(Vector3.UP * 7.0, 80.0)
	return {}


static func valid(f, route: String) -> bool:
	if not f.velocity.is_finite() or not f.position.is_finite(): return false
	match route:
		"cruise": return not f.crashed and f.bank_deg > 10.0
		"approach": return not f.crashed and f.flaps > 19.0
		"meteor": return not f.crashed and f.perforation.w > 0.24 and f.hole_flow_m3s > 0.0
		"rollover": return f.crashed and f.basis.y.y < 0.0
		"runway": return f.on_ground and f.gs_kt > 10.0
		"nose": return f.detached.engine and f.detached.prop
		"tree": return f.detached.wing_l
	return false


class Surface extends "res://tests/sim_env.gd":
	var slope := 0.0

	func ground(x: float, z: float) -> float:
		return level + slope * (x * 0.16 + sin(z * 0.37) * 0.54)


static func accident(f, id: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 973429 + id * 56791
	var env := Surface.new()
	f.env = env
	env.air = Vector3(rng.randf_range(-2, 2), rng.randf_range(-1, 1), rng.randf_range(-2, 2))
	env.kind = [&"grass", &"dirt", &"paved", &"water"][id % 4]
	env.slope = 0.0 if id % 4 >= 2 else rng.randf_range(-1.4, 1.4)
	var height := rng.randf_range(1.7, 9.0)
	f.reset(Vector3.UP * height, rng.randf_range(38, 107), rng.randf_range(-6, 6))
	f.basis = Basis.from_euler(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.35, 0.35),
			rng.randf_range(-PI, PI)))
	f.velocity = Vector3(rng.randf_range(-3, 3), rng.randf_range(-15, -2), rng.randf_range(-49, -8))
	f.omega = Vector3(rng.randf_range(-2, 2), rng.randf_range(-1, 1), rng.randf_range(-2, 2))
	if id % 3 != 0:
		env.obstacles = Grid.new()
		var x := rng.randf_range(-3, 3)
		env.obstacles.add_tree(Vector3(x, 0, -6), 22.0, 0.18)
		if id % 3 == 1:
			env.obstacles.add_box(Vector3(-x, 1.2, -11), Vector3(8, 2.4, 3),
					rng.randf_range(-0.5, 0.5), &"hangar")
	if id % 5 == 0: f.meteor_hit(f.METEOR_CENTER, Vector3(0, -108, 39), 5.0, 0.07)
	if id % 7 == 0: f.fail(&"engine")
	f._read_state()
	return {"throttle": rng.randf(), "roll": rng.randf_range(-0.7, 0.7), "assisted": id % 2 == 0,
			"flaps": (id % 4) * 10, "brake": rng.randf()}
