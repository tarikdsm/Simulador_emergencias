# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## A potência simulada demora a cair. A separação da hélice ou do motor
## deve anular a tração no primeiro passo sem a peça e igualar as forças
## e os momentos aos obtidos com potência zero.

const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const Grid := preload("res://world/obstacles.gd")
const DT := 1.0 / 120.0
const MANUAL := {"assisted": false, "throttle": 1.0, "brake": 1.0}

var checks := 0
var failures := 0


func _init() -> void:
	for ground in [false, true]:
		for part in [&"engine", &"prop"]:
			_separation(ground, part)
	_obstacle()
	_windmill()
	print("PROPULSION checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or checks < 30 else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _separation(ground: bool, part: StringName) -> void:
	var f := Flight.new(Env.new())
	if not ground:
		f.reset(Vector3.UP * 350.0, 84.0)
	for i in 240:
		f.step(DT, MANUAL)
	var initial := f._aero.thrust
	_check(initial > 1000.0 and f.power > 0.98, "driven propeller")
	f.impact_external(part, f.position + f.basis * Flight.Airframe.HUB, 1.0, &"test")
	_check(f.detached.prop and f.fragments.has(&"prop"), "propeller release")
	f.step(DT, MANUAL)
	var first := f._aero.thrust
	_check(first == 0.0, "zero thrust on first step after losing %s" % part)
	_check(not f.engine_running, "engine shut down")
	var residual := f.power
	f._aero.evaluate(f)
	var force := f._aero.force
	var moment := f._aero.moment
	f.power = 0.0
	f._aero.evaluate(f)
	_check(force == f._aero.force, "no residual thrust or slipstream load")
	_check(moment == f._aero.moment, "no residual shaft or slipstream torque")
	f.power = residual
	for i in 45:
		f.step(DT, MANUAL)
	_check(f._aero.thrust == 0.0, "no detached windmilling drag")
	print("SEPARATION ground=%s part=%s before_N=%.2f first_N=%.2f residual=%.4f" %
			[ground, part, initial, first, residual])


func _obstacle() -> void:
	var env := Env.new()
	env.obstacles = Grid.new()
	env.obstacles.add_tree(Vector3(0.0, 0.0, -2.45), 16.0, 0.14)
	var f := Flight.new(env)
	f.reset(Vector3.UP * 7.0, 80.0)
	f.step(DT, MANUAL)
	_check(f.detached.prop, "tree detaches propeller during contact")
	f.step(DT, MANUAL)
	_check(f._aero.thrust == 0.0, "next force evaluation after contact")


func _windmill() -> void:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP * 450.0, 81.0)
	f.fail(&"engine")
	for i in 360:
		f.step(DT, {})
	_check(f.rpm > 700 and not f.detached.prop, "intact propeller windmills")
	_check(f._aero.thrust < -30.0, "intact unpowered propeller still causes drag")
	print("WINDMILL rpm=%.1f thrust_N=%.2f" % [f.rpm, f._aero.thrust])
