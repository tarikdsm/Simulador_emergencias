# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Medição opcional no instante do passo em que força e massa já estão
## definidas, antes do impulso. Eixos do mundo, exceto a incidência.
var mass := 0.
var gravity := 0.
var density := 0.
var incidence := 0.
var air := Vector3.ZERO
var axial := Vector3.ZERO
var normal := Vector3.ZERO
var propulsion := Vector3.ZERO
var support := Vector3.ZERO
# Velocidade do CG em cada fronteira. Um impulso de contato ou de
# desprendimento não deve ser atribuído às forças contínuas do passo.
var entry := Vector3.ZERO
var before_kick := Vector3.ZERO
var before_contact := Vector3.ZERO
var after_contact := Vector3.ZERO
var before_drift := Vector3.ZERO
var centre_shift := Vector3.ZERO
var released := 0
var external_release := Vector3.ZERO
var _arm := Vector3.ZERO
var _spin := Vector3.ZERO
var _before := Vector3.ZERO


func begin_step() -> void:
	# Iniciar antes dos eventos entre passos, inclusive falhas manuais.
	centre_shift = Vector3.ZERO
	external_release = Vector3.ZERO
	released = 0


func read(f) -> void:
	var frame: Basis = f.basis
	before_kick = f.cg_velocity()
	mass = f.mass
	gravity = f.gravity
	density = f.rho
	incidence = f._aero.alpha
	air = frame*f.air_local
	var axis: Vector3 = f._frame.thrust_axis if f._frame.active else Vector3.FORWARD
	propulsion = frame*(axis*f._aero.thrust)
	var aero: Vector3 = frame*f._aero.force-propulsion
	var u := air.normalized()
	axial = u*aero.dot(u)
	normal = aero-axial
	support = frame*f._contacts.force


func begin_release(f) -> void:
	_arm = f.cg_local
	_spin = f.omega
	_before = f.cg_velocity()


func end_release(f, index: int, external := false) -> void:
	# Com o campo de velocidades anterior à ruptura, perguntar o que
	# mediria um sensor que passa do centro antigo ao novo. Repetir em
	# ordem se mais de uma peça for liberada no mesmo passo.
	centre_shift += f.basis*_spin.cross(f.cg_local-_arm)
	released |= 1<<index
	if external: external_release += f.cg_velocity()-_before
