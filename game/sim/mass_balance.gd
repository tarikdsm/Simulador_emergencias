# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## O é o ponto fixo da malha. C é o CG instantâneo. As colunas de cada
## Basis de inércia são as de uma matriz simétrica em kg m². Ver docs/inercia.md.

const Propeller := preload("res://sim/propeller.gd")
const Structure := preload("res://sim/structure.gd")
const EMPTY := 1012.23
const DRY_I := Vector3(2180.,2656.,1136.)
const FUEL_KG_L := .72
const TANK_X := 1.6733200530681511 # sqrt(2.8)
const DRY := {&"wing_l":57., &"wing_r":57., &"gear_l":10., &"gear_r":10.,
		&"gear_n":7., &"engine":132., &"prop":10., &"tail":24.}


static func add(a: Basis, b: Basis) -> Basis:
	return Basis(a.x+b.x, a.y+b.y, a.z+b.z)


## Transferência de eixos paralelos. Usar massa negativa para retirar a parcela.
static func shift(i: Basis, m: float, r: Vector3) -> Basis:
	var d := (Vector3.ONE * r.length_squared() - r * r) * m
	var xy := -m * r.x * r.y
	var xz := -m * r.x * r.z
	var yz := -m * r.y * r.z
	return Basis(i.x + Vector3(d.x,xy,xz), i.y + Vector3(xy,d.y,yz), i.z + Vector3(xz,yz,d.z))


## O tanque restante passa a contribuir também para o primeiro momento.
static func update(f, fuel: float) -> void:
	var side := int(f.fragments.has(&"wing_l")) - int(f.fragments.has(&"wing_r"))
	var m: float = f._dry_mass + fuel + f.hole_water_l
	var first: Vector3 = f._dry_first + Vector3.RIGHT * (side * TANK_X * fuel)
	var about_o: Basis = add(f._dry_tensor, Basis.from_scale(Vector3(0.,2.8,2.8) * fuel))
	if f.hole_water_l > 0.:
		first += f.ballast_arm * f.hole_water_l
		about_o = shift(about_o, f.hole_water_l, f.ballast_arm)
	var c := first / m
	var tensor := shift(about_o, -m, c)
	f.mass = m
	f.cg_local = c
	f.tensor = tensor
	f.inv_tensor = tensor.inverse()
	f.inertia = Vector3(tensor.x.x, tensor.y.y, tensor.z.z)


## Reter o momento e a distribuição da substância que saiu junto à peça.
## O centro mecânico de uma asa carregada difere do pivô da sua malha.
static func load_piece(f, id: StringName, dry_centre: Vector3, specific_i: float) -> Dictionary:
	var dry: float = DRY[id]
	var wing := id == &"wing_l" or id == &"wing_r"
	var left := id == &"wing_l"
	var arm := dry_centre
	var dry_i := Basis.from_scale(Vector3.ONE * (specific_i * dry))
	var tensor := dry_i
	var fuel_l := 0.
	var water_l := 0.
	var m := dry
	if wing:
		var sign_side := -1. if left else 1.
		var rest := Vector3(2.05 * sign_side, .82, Structure.SPAR_Z)
		dry_centre = rest + Structure.offset(f.flex[id],rest).limit_length(.08)
		dry_i = Basis.from_scale(Vector3(13.,96.,86.))
		var other := &"wing_r" if left else &"wing_l"
		fuel_l = f.fuel_l * (1. if f.fragments.has(other) else .5)
		water_l = f.hole_water_l if left else 0.
		var tank := Vector3.RIGHT * (sign_side * TANK_X)
		var fuel := fuel_l * FUEL_KG_L
		var wet: Vector3 = f.ballast_arm
		m += fuel + water_l
		arm = (dry * dry_centre + fuel * tank + water_l * wet) / m
		tensor = shift(dry_i, dry, dry_centre-arm)
		tensor = shift(tensor, fuel, tank-arm)
		tensor = shift(tensor, water_l, wet-arm)
	elif id == &"prop":
		dry_i = Basis.from_scale(Vector3.ONE * Propeller.INERTIA)
		tensor = dry_i
	return {"mass":m, "fuel_l":fuel_l, "water_l":water_l, "release_arm":arm,
			"dry_centre":dry_centre, "dry_tensor":dry_i, "tensor":tensor,
			"inv_tensor":tensor.inverse(), "anisotropic":wing,
			"inertia":(tensor.x.x+tensor.y.y+tensor.z.z)/(3.*m)}


## Os modos da peça deixam de mover o avião após a ruptura. Só a energia
## cinética desses modos pode alimentar velocidade relativa de separação.
static func _take_modes(f, id: StringName) -> float:
	var twice := 0.
	match id:
		&"wing_l", &"wing_r":
			var span: Structure.Span = f._structure.left if id == &"wing_l" else f._structure.right
			for axis: Structure.Axis in [span.axial,span.vertical,span.chord,span.twist]:
				twice += axis.mass.dot(axis.v * axis.v)
				axis.v = Vector4.ZERO
		&"gear_l", &"gear_r", &"gear_n":
			var leg: Structure.Leg = f._structure.legs[0 if id == &"gear_l" else (1 if id == &"gear_r" else 2)]
			twice = leg.mass * leg.v.length_squared()
			leg.v = Vector3.ZERO
		&"engine", &"tail":
			# Só as cavernas exclusivas da peça, nunca as compartilhadas.
			var velocities: PackedVector4Array = f._frame.velocity
			for i in range(0,2) if id == &"engine" else range(10,velocities.size()):
				twice += f._frame._op.mass[i].dot(velocities[i] * velocities[i])
				velocities[i] = Vector4.ZERO
	return .5 * twice


static func separate(f, id: StringName, p: Dictionary) -> void:
	var dry: float = DRY[id]
	f._dry_mass -= dry
	f._dry_first -= dry * p.dry_centre
	f._dry_tensor = shift(add(f._dry_tensor, p.dry_tensor * -1.), -dry, p.dry_centre)
	f.fuel_l -= p.fuel_l
	if p.water_l > 0.:
		f.hole_water_l = 0.
		f.ballast_arm = Vector3.ZERO
	if id == &"prop":
		f.rpm = 0.
	if f.fuel_l <= 0. or id == &"prop" or id == &"engine":
		f.engine_running = false
	f.fragments[id] = p
	f._mass_properties()
	var r: Vector3 = p.release_arm
	var relative: Vector3 = p.mode_velocity
	var budget := _take_modes(f, id)
	p.release_budget_j = budget
	p.release_work_j = 0.
	p.velocity = f.velocity + f.basis * f.omega.cross(r)
	if budget <= 0. or relative.length_squared() < 1.e-10:
		return
	# Impulsos opostos na mesma posição preservam P e H. A peça recebe
	# um impulso no próprio centro. O restante ganha também rotação.
	var direction := relative.normalized()
	var axis: Vector3 = (r - f.cg_local).cross(direction)
	var dw: Vector3 = f.inv_tensor * axis
	var q: float = 1. / p.mass + 1. / f.mass + axis.dot(dw)
	var b: float = -dw.dot(Vector3.FORWARD) * Propeller.INERTIA * f.rpm * TAU / 60.
	var limit := (sqrt(b*b + 2.*q*budget) - b) / q
	var j := minf(p.mass * relative.length(), limit)
	p.velocity += f.basis * direction * (j / p.mass)
	f.apply_local_impulse(r, -direction * j)
	p.release_work_j = (.5 * q * j + b) * j


## Ponto médio implícito das equações de Euler sem torque. A iteração de
## Newton opera sobre o momento angular no meio do intervalo em eixos locais.
static func midpoint(w: Vector3, tensor: Basis, inv: Basis, dt: float) -> Vector3:
	var h0 := tensor * w
	var h := h0
	var half := .5 * dt
	for i in 4:
		var rate := inv * h
		var residual := (h - h0) + half * rate.cross(h)
		if residual.length_squared() <= 1.e-14 * h0.length_squared():
			return rate
		var derivative := Basis(
				Vector3.RIGHT + half * (rate.cross(Vector3.RIGHT) + inv.x.cross(h)),
				Vector3.UP + half * (rate.cross(Vector3.UP) + inv.y.cross(h)),
				Vector3.BACK + half * (rate.cross(Vector3.BACK) + inv.z.cross(h)))
		h -= derivative.inverse() * residual
	return inv * h


## A rotação de Cayley é conjugada ao mesmo ponto médio da equação de Euler.
static func turn(mid: Vector3, dt: float) -> Quaternion:
	var v := mid * (.5 * dt)
	return Quaternion(v.x, v.y, v.z, 1.).normalized()
