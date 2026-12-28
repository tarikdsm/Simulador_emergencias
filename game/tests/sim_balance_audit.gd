# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Diagnóstico portátil para comparar a revisão anterior e a atual sem
## executar outros esforços entre os dois lados do instante de separação.
const Flight := preload("res://sim/flight.gd")
const Env := preload("res://tests/sim_env.gd")
const ROTOR := 1.45
const DRY := {&"wing_l":57., &"wing_r":57., &"gear_l":10., &"gear_r":10.,
		&"gear_n":7., &"engine":132., &"prop":10., &"tail":24.}


static func ledger(f: Flight) -> Dictionary:
	var modern := f.has_method(&"cg_velocity")
	var r: Vector3 = f.basis * f.get(&"cg_local") if modern else Vector3.ZERO
	var vc: Vector3 = f.call(&"cg_velocity") if modern else f.velocity
	var m := f.mass
	var p := vc * m
	var s := r * m
	var spin: Vector3 = f.get(&"tensor") * f.omega if modern else f.inertia * f.omega
	var h := r.cross(p) + f.basis * spin
	var k := 0.5 * (p.dot(vc) + spin.dot(f.omega))
	if not f.detached.prop:
		var rotor := Vector3.FORWARD * (TAU * f.rpm / 60.)
		h += f.basis * rotor * ROTOR
		k += ROTOR * (f.omega.dot(rotor) + 0.5 * rotor.length_squared())
	for part in f.fragments:
		var d: Dictionary = f.fragments[part]
		# ad9ac33 só tinha a inércia específica escalar. Atribuir massa
		# seca idêntica à da revisão nova torna a comparação reproduzível.
		var mass: float = d.get(&"mass",DRY[part])
		var arm: Vector3 = d.position - f.position
		var velocity: Vector3 = d.velocity
		var angular: Vector3 = d.spin
		var l: Vector3 = d.basis * (d.tensor * (d.basis.transposed() * angular)) if modern \
				else angular * (mass * d.inertia)
		m += mass
		s += arm * mass
		p += velocity * mass
		h += l + arm.cross(velocity * mass)
		k += 0.5 * (mass * velocity.length_squared() + angular.dot(l))
	return {"mass":m, "first":s, "p":p, "h":h, "energy":k, "cg":r}


func _initialize() -> void:
	var f := Flight.new(Env.new())
	for part in DRY:
		f.reset(Vector3.UP * 3.,80.)
		f.basis = Basis.IDENTITY
		f.velocity = Vector3(6., -4., -41.)
		f.omega = Vector3(.38, -.42, .54)
		f.rpm = 2400.
		var before := ledger(f)
		f.strike(part, f.position, 1., &"overload")
		f._mass_properties()
		var after := ledger(f)
		print("SPLIT %-7s fuel=%.1f cg=(%.4f,%.4f,%.4f) dm=%.4f dS=%.5f dP=%.5f dH=%.5f dK=%.4f" % [
				part, f.fuel_l, after.cg.x, after.cg.y, after.cg.z, after.mass-before.mass,
				after.first.distance_to(before.first), after.p.distance_to(before.p),
				after.h.distance_to(before.h), after.energy-before.energy])
	quit(0)
