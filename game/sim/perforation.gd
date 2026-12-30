# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Um único impacto em um vão livre da asa esquerda. Grandezas em SI.
## As hipóteses específicas do PT-SDV estão em docs/perfuracao.md.

const Structure := preload("res://sim/structure.gd")
const CENTER := Vector3(-4.12, 0.910195, 0.11)
const TOLERANCE := Vector3(0.30, 0.11, 0.08)
const RADIUS := 0.25
const SKIN_WORK := 2.0 * 0.00060 * 290.0e6 * 0.085
const MIN_RADIUS := 0.015
const AREA := PI * RADIUS * RADIUS
const CLEARANCE := 0.020
const PART := &"wing_l"
const BAY_L := 48.0


static func radius_limit(p: Vector3) -> float:
	var t := (absf(p.x) - 2.37) / 2.94
	var le := -0.633 + 0.158 * t
	var chord := 1.604 - 0.378 * t
	# Distância normal às duas longarinas, incluindo o afilamento da asa.
	var fore := (p.z - le - 0.25 * chord) / sqrt(1.0 + ((0.158 - 0.378 * 0.25) / 2.94) ** 2)
	var aft := (le + 0.70 * chord - p.z) / sqrt(1.0 + ((0.158 - 0.378 * 0.70) / 2.94) ** 2)
	return clampf(minf(fore, aft) - CLEARANCE, 0.0, RADIUS)


static func normal(f, p: Vector3) -> Vector3:
	var shape: PackedVector4Array = f.flex[PART]
	var at := (absf(p.x) - Structure.ROOT_X) / Structure.SPACING
	var i := clampi(int(at), 0, 3)
	var slope := (0.015 + shape[i + 1].y - shape[i].y) / Structure.SPACING
	var twist := lerpf(shape[i].w, shape[i + 1].w, at - i)
	return Vector3(slope, 1.0, twist).normalized()


static func hit(f, centre: Vector3, rel: Vector3, mass: float, radius: float) -> Dictionary:
	if f.perforation_s >= 0.0 or f.detached[PART]:
		return {}
	if not centre.is_finite() or not rel.is_finite() or not is_finite(mass) or not is_finite(radius):
		return {}
	var error := (centre - CENTER).abs() - TOLERANCE
	if mass <= 0.0 or radius <= 0.0 or error[error.max_axis_index()] > 1e-6:
		return {}
	var n := normal(f, centre)
	if rel.dot(n) < 0.0:
		n = -n
	var closing := rel.dot(n)
	if closing < 0.01:
		return {}
	var arm := centre + Structure.offset(f.flex[PART], centre)
	var lever: Vector3 = (arm - f.cg_local).cross(n)
	var inverse: float = 1.0 / mass + 1.0 / f.mass + lever.dot(f.inverse_moment(lever))
	var available := 0.5 * closing * closing / inverse
	var initiation := 180.0 + SKIN_WORK * PI * radius * radius
	var opening_work := maxf(0.0, 0.36 * available - initiation)
	var bore := minf(radius_limit(centre), sqrt(opening_work / (PI * SKIN_WORK)))
	if bore < maxf(radius, MIN_RADIUS):
		bore = 0.0
	# A fração que abre as duas chapas e o trabalho de excitação dos nós
	# são retirados do movimento relativo normal do par pedra/avião.
	var exit_ratio := sqrt(1.0 - 0.40) if bore > 0.0 else -0.12
	var impulse := (1.0 - exit_ratio) * closing / inverse
	var spent := impulse * (closing - 0.5 * inverse * impulse)
	var skin := initiation + SKIN_WORK * PI * bore * bore if bore > 0.0 else 0.0
	var j := n * impulse
	f.apply_local_impulse(arm, j)
	f._structure.impact(PART, centre, n, maxf(0.0, spent - skin), impulse)
	f.perforation_s = f.time_s
	var severity := minf(0.20, spent / 54000.0)
	if bore > 0.0:
		f.perforation = Vector4(centre.x, centre.y, centre.z, bore)
		var fraction := bore * bore / (RADIUS * RADIUS)
		var section: float = f._structure.left.perforate(centre, bore)
		var structural := minf(0.23, 0.14 * fraction + 0.055 * section)
		f._hole_skin = minf(structural, 1.0 - f.damage[PART])
		severity = structural + clampf((spent - 9900.0) / 35000.0, 0.0, 1.0)
	f.impact = maxf(f.impact, clampf(impulse / 145.0, 0.0, 1.0))
	f.impact_external(PART, f.position + f.basis * arm, severity, &"meteor")
	return {"energy_j": 0.5 * mass * rel.length_squared(), "spent_j": spent,
			"impulse_ns": impulse, "residual_local": rel - j / mass, "radius": bore}


## Força adicional no centro da abertura. A perda direta de pressão e a
## perturbação do escoamento a jusante formam uma única correção local.
static func aerodynamic(f, lift_coefficient: float, wing_area: float) -> Vector3:
	var p: Vector4 = f.perforation
	var area := PI * p.w * p.w
	var rest := Vector3(p.x, p.y, p.z)
	var arm := rest + Structure.offset(f.flex[PART], rest)
	var flow: Vector3 = f.air_local + f.omega.cross(arm)
	var speed := flow.length()
	var span = f._structure.left
	span.hole_arm = arm
	if speed < 0.1:
		return Vector3.ZERO
	var open := 1.0 - clampf(f.hole_water_l / BAY_L, 0.0, 1.0)
	var chord := 1.604 - 0.378 * (absf(p.x) - 2.37) / 2.94
	var local_area: float = Structure.DISTRIBUTION.dot(span.hole_weights) * 0.5 * wing_area
	var cp := lift_coefficient * local_area / (Structure.SPACING * chord)
	var q: float = 0.5 * f.rho * (flow.z * flow.z + flow.y * flow.y)
	var pressure := q * cp
	f.hole_delta_pa = pressure
	var jet := 0.62 * sqrt(2.0 * absf(pressure) / f.rho)
	var wake := smoothstep(0.25, 1.05, absf(cp))
	f.hole_flow_m3s = open * area * jet
	f.hole_lift_n = open * area * pressure * (1.0 + 1.55 * wake)
	f.hole_drag_n = open * area * q * 0.16 + 0.21 * f.rho * speed * f.hole_flow_m3s
	var direction := flow / speed
	var up := normal(f, rest).slide(direction).normalized()
	return -up * f.hole_lift_n - direction * f.hole_drag_n
