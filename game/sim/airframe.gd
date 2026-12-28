# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Célula em coordenadas relativas ao corpo. Duas longarinas equivalentes,
## sete cavernas e três modos de dobra da empenagem. Consulte docs/deformacao.md.

const PARTS := [&"engine", &"fuselage", &"tail"]
const Z := [-2.228, -1.112, -0.10, 1.35, 2.94, 4.45, 5.98]
const WIDTH := [0.40, 0.52, 0.57, 0.50, 0.295, 0.18, 0.13]
const ROOT := {&"engine": 0, &"fuselage": 1, &"tail": 4}
const LAST := {&"engine": 1, &"fuselage": 4, &"tail": 6}
const COUNT := 17
const RAILS := 14
const DATUM := 0.10
const HUB := Vector3(0.0, 0.0, -2.30)
const ENGINE_REAR := Vector3(0.0, 0.0, -1.112)
# As três dobras usam XYZ. W nos demais nós equivale à deformação
# vertical relativa à linha de referência, conjugada a um momento.
const MASS := [36.0, 48.0, 63.0, 45.0, 18.0, 8.0, 5.0, 3.6]
const RADIUS := [0.35, 0.40, 0.46, 0.39, 0.27, 0.20, 0.17, 1.0]
const LONG := [0.0, 315.0, 460.0, 540.0, 270.0, 119.0, 88.0, 0.0]
const RING := [139.0, 177.0, 229.0, 190.0, 106.0, 66.0, 52.0, 0.0]
const ROOT_K := [0.0, 0.0, 425.0, 284.0, 0.0, 0.0, 0.0, 42.0]
const LIMIT := Vector4(0.022, 0.024, 0.032, 0.060)
const LIMIT_RING := Vector4(0.026, 0.024, 0.026, 0.075)
const LIMIT_ROOT := Vector4(0.030, 0.036, 0.040, 0.080)
const STOP := Vector4(0.36, 0.38, 0.46, 0.44)
const STOP_TIP := Vector4(0.48, 0.48, 0.48, 0.0)

var previous: Dictionary[StringName, PackedVector4Array] = {}
var active := false
var moving := false
var reach := 0.0
var engine_free := false
var tail_free := false
var u := PackedVector4Array()
var velocity := PackedVector4Array()
var plastic_rail := PackedVector4Array()
var plastic_ring := PackedVector4Array()
var plastic_root := PackedVector4Array()
var plastic_work := 0.0
var _quiet := 0
var _last_reach := 0.0
var thrust_axis := Vector3.FORWARD
var thrust_arm := HUB
var elevator_axis := Vector3.UP
var fin_axis := Vector3.RIGHT
var elevator_offset := Vector3.ZERO
var fin_offset := Vector3.ZERO
var elevator_scale := 1.0
var fin_scale := 1.0
var incidence := 0.0

# Coeficientes derivados e temporários de uma resolução. Não contêm estado
# de voo. O operador é refeito após troca de passo ou restauração de juntas.
class Operator:
	var dt := 0.0
	var detached := -1
	var mass := PackedVector4Array()
	var rail := PackedVector4Array()
	var ring := PackedVector4Array()
	var root := PackedVector4Array()
	var d := PackedVector4Array()
	var l1 := PackedVector4Array()
	var l2 := PackedVector4Array()
	var rhs := PackedVector4Array()
	var g := PackedVector4Array()

	func _init() -> void:
		for field in [mass, rail, ring, root, d, l1, l2, rhs, g]:
			field.resize(COUNT)
		for i in COUNT:
			var s := mini(i >> 1, 7)
			var r2: float = RADIUS[s] * RADIUS[s]
			mass[i] = Vector4(1.0, 1.0, 1.0, r2) * MASS[s]
			root[i] = Vector4(1.0, 1.0, 1.35, r2) * (1000.0 * ROOT_K[s])
			if i % 2:
				ring[i] = Vector4(1.35, 1.0, 0.85, r2) * (1000.0 * RING[s])

	func setup(h: float, mask: int) -> void:
		if dt == h and detached == mask:
			return
		dt = h
		detached = mask
		var kh := dt * (dt + 0.0016)
		for i in COUNT:
			var s := mini(i >> 1, 7)
			var cut := (s == 1 and (mask & 1) != 0) or (s == 5 and (mask & 2) != 0)
			var r2: float = RADIUS[s] * RADIUS[s]
			rail[i] = Vector4.ZERO if cut else Vector4(1.0, 1.0, 1.55, 0.72 * r2) * (1000.0 * LONG[s])
		# A = L D Lᵀ, com duas subdiagonais, quatro componentes em paralelo.
		for i in COUNT:
			var k := root[i] + rail[i]
			if i < RAILS:
				k += ring[i | 1]
				if i + 2 < RAILS:
					k += rail[i + 2]
			var diag := mass[i] * (1.0 + 7.0 * dt) + k * kh
			if i >= 2:
				l2[i] = -kh * rail[i] / d[i - 2]
				diag -= l2[i] * l2[i] * d[i - 2]
			if i >= 1:
				var off := -kh * ring[i]
				if i >= 2:
					off -= l2[i] * d[i - 2] * l1[i - 1]
				l1[i] = off / d[i - 1]
				diag -= l1[i] * l1[i] * d[i - 1]
			d[i] = diag

var _op := Operator.new()


func reset(output: Dictionary) -> void:
	active = false
	moving = false
	reach = 0.0
	engine_free = false
	tail_free = false
	_quiet = 0
	_last_reach = 0.0
	plastic_work = 0.0
	thrust_axis = Vector3.FORWARD
	thrust_arm = HUB
	elevator_axis = Vector3.UP
	fin_axis = Vector3.RIGHT
	elevator_offset = Vector3.ZERO
	fin_offset = Vector3.ZERO
	elevator_scale = 1.0
	fin_scale = 1.0
	incidence = 0.0
	for field in [u, velocity, plastic_rail, plastic_ring, plastic_root]:
		field.resize(COUNT)
		field.fill(Vector4.ZERO)
	for id in PARTS:
		var blank := PackedVector4Array()
		blank.resize(4 if id == &"engine" else (8 if id == &"fuselage" else 9))
		output[id] = blank
		previous[id] = blank.duplicate()


static func _section(id: StringName, z: float) -> int:
	var i: int = ROOT[id]
	var last: int = LAST[id]
	while i + 1 < last and z > Z[i + 1]:
		i += 1
	return i


static func _right(i: int, x: float) -> float:
	return clampf(0.5 + 0.5 * x / WIDTH[i], 0.0, 1.0)


static func _along(i: int, z: float) -> float:
	return clampf((z - Z[i]) / (Z[i + 1] - Z[i]), 0.0, 1.0)


static func _tips(p: Vector3) -> Vector2:
	# Anular a contribuição dos três modos na junção com o cone.
	return Vector2(clampf((absf(p.x) - 0.18) / 1.54, 0.0, 1.0),
			clampf((p.y - 0.34) / 1.10, 0.0, 1.0)) * _along(4, p.z)


## Coordenadas de um ponto material na malha em repouso. As poses atual e
## anterior são amostradas com os mesmos pesos. Guardar os escalares como
## float mantém a precisão usada por _weights no cálculo dos impulsos.
class Sample:
	var station: int
	var side_a: float
	var side_b: float
	var along: float
	var height: float
	var tip: int
	var tips: Vector2

	static func interpolate(nodes: PackedVector4Array, k: int, a: float, b: float,
			t: float, y: float, tip_index: int, weights: Vector2) -> Vector3:
		var first := nodes[k].lerp(nodes[k + 1], a)
		var second := nodes[k + 2].lerp(nodes[k + 3], b)
		var u := first.lerp(second, t)
		u.y += u.w * y
		if tip_index >= 0:
			u += nodes[tip_index] * weights.x + nodes[8] * weights.y
		return Vector3(u.x, u.y, u.z)

	func offset(nodes: PackedVector4Array) -> Vector3:
		return interpolate(nodes, station, side_a, side_b, along, height, tip, tips)


static func locate(sample: Sample, id: StringName, p: Vector3) -> void:
	var i := _section(id, p.z)
	sample.station = 2 * (i - ROOT[id])
	sample.side_a = _right(i, p.x)
	sample.side_b = _right(i + 1, p.x)
	sample.along = _along(i, p.z)
	sample.height = p.y - DATUM
	sample.tip = -1
	if id == &"tail":
		sample.tip = 6 if p.x < 0.0 else 7
		sample.tips = _tips(p)


static func _fixed(id: StringName, p: Vector3) -> Sample:
	var sample := Sample.new()
	locate(sample, id, p)
	return sample


static func offset(stations: PackedVector4Array, id: StringName, p: Vector3) -> Vector3:
	var i := _section(id, p.z)
	var k: int = 2 * (i - ROOT[id])
	var tip := -1
	var tips := Vector2.ZERO
	if id == &"tail":
		tip = 6 if p.x < 0.0 else 7
		tips = _tips(p)
	return Sample.interpolate(stations, k, _right(i, p.x), _right(i + 1, p.x),
			_along(i, p.z), p.y - DATUM, tip, tips)


## Transposta exata da interpolação da malha. O trabalho no ponto deve
## igualar o trabalho nos graus de liberdade conjugados ao impulso.
func _weights(id: StringName, p: Vector3, n: Vector3) -> void:
	var i := _section(id, p.z)
	var t := _along(i, p.z)
	var a := _right(i, p.x)
	var b := _right(i + 1, p.x)
	var dir := Vector4(n.x, n.y, n.z, n.y * (p.y - DATUM))
	_op.g.fill(Vector4.ZERO)
	_op.g[2 * i] = dir * ((1.0 - t) * (1.0 - a))
	_op.g[2 * i + 1] = dir * ((1.0 - t) * a)
	_op.g[2 * i + 2] = dir * (t * (1.0 - b))
	_op.g[2 * i + 3] = dir * (t * b)
	if id == &"tail":
		dir.w = 0.0
		var tips := _tips(p)
		_op.g[14 if p.x < 0.0 else 15] = dir * tips.x
		_op.g[16] = dir * tips.y


## Entrada em joules e N s já descontada a parcela que permaneceu no
## movimento rígido. Devolve o acréscimo líquido de energia nos modos.
func impact(id: StringName, p: Vector3, n: Vector3, work: float, impulse: float) -> float:
	if impulse <= 0.0 or (work < 20.0 and not moving):
		return 0.0
	if id == &"prop":
		# Só uma fração do choque de uma pá passa pelo cubo e pelo berço.
		id = &"engine"
		p = HUB
		work *= 0.15
		impulse *= 0.15
	if (id == &"engine" and engine_free) or (id == &"tail" and tail_free) or not ROOT.has(id):
		return 0.0
	_weights(id, p, n)
	var inv_m := 0.0
	var v := 0.0
	for i in COUNT:
		var g := _op.g[i]
		if g != Vector4.ZERO:
			inv_m += g.dot(g / _op.mass[i])
			v += g.dot(velocity[i])
	if inv_m < 1e-9:
		return 0.0
	# J v + J²/2m <= E. Se só o movimento local fecha a folga, o
	# choque o amortece sem inverter o sentido nem excitar outro modo.
	var limit := 4200.0 if id == &"tail" else 32000.0
	var budget := minf(0.30 * work, limit) if work >= 20.0 else 0.0
	var j := -v / inv_m
	if budget > 0.0:
		j += sqrt(v * v + 2.0 * budget * inv_m) / inv_m
	j = minf(j, impulse)
	if j <= 0.0:
		return 0.0
	for i in COUNT:
		if _op.g[i] != Vector4.ZERO:
			velocity[i] += _op.g[i] * j / _op.mass[i]
	moving = true
	if budget > 0.0:
		_quiet = 0
	return j * (v + 0.5 * inv_m * j)


func _solve(h: float) -> void:
	var mask := int(engine_free) + 2 * int(tail_free)
	_op.setup(h, mask)
	var rhs := _op.rhs
	var mass := _op.mass
	var root := _op.root
	var l1 := _op.l1
	var l2 := _op.l2
	var d := _op.d
	for i in COUNT:
		rhs[i] = mass[i] * velocity[i] - h * root[i] * (u[i] - plastic_root[i])
	for i in RAILS:
		if i >= 2:
			var force := _op.rail[i] * (u[i] - u[i - 2] - plastic_rail[i])
			rhs[i] -= h * force
			rhs[i - 2] += h * force
		if i % 2:
			var force := _op.ring[i] * (u[i] - u[i - 1] - plastic_ring[i])
			rhs[i] -= h * force
			rhs[i - 1] += h * force
	for i in range(1, COUNT):
		rhs[i] -= l1[i] * rhs[i - 1]
		if i >= 2:
			rhs[i] -= l2[i] * rhs[i - 2]
	for i in range(COUNT - 1, -1, -1):
		var v := rhs[i] / d[i]
		if i + 1 < COUNT:
			v -= l1[i + 1] * velocity[i + 1]
		if i + 2 < COUNT:
			v -= l2[i + 2] * velocity[i + 2]
		velocity[i] = v


func _return_map(delta: Vector4, k: Vector4, limit: Vector4) -> Vector4:
	var excess := delta - delta.clamp(-limit, limit)
	if excess != Vector4.ZERO:
		plastic_work += (k * limit).dot(excess.abs())
	return excess


func _integrate(h: float) -> void:
	var first := 2 if engine_free else 0
	var end := 10 if tail_free else COUNT
	var fastest := 0.0
	for i in range(first, end):
		var stop := STOP if i < RAILS else STOP_TIP
		var trial := u[i] + velocity[i] * h
		var next := trial.clamp(-stop, stop)
		if next != trial:
			velocity[i] = (next - u[i]) / h
		u[i] = next
		fastest = maxf(fastest, velocity[i].length_squared())
		if _op.root[i] != Vector4.ZERO:
			plastic_root[i] += _return_map(next - plastic_root[i], _op.root[i], LIMIT_ROOT)
		if i >= RAILS:
			continue
		if i >= first + 2:
			plastic_rail[i] += _return_map(next - u[i - 2] - plastic_rail[i], _op.rail[i], LIMIT)
		if i % 2:
			plastic_ring[i] += _return_map(next - u[i - 1] - plastic_ring[i], _op.ring[i], LIMIT_RING)
	_quiet = _quiet + 1 if fastest < 1.0e-6 else 0
	if _quiet >= 5:
		moving = false
		velocity.fill(Vector4.ZERO)
		if plastic_work == 0.0:
			u.fill(Vector4.ZERO)


func _publish(output: Dictionary) -> void:
	var longest := 0.0
	for i in RAILS:
		var q := u[i]
		longest = maxf(longest, Vector3(q.x, q.y, q.z).length() + 1.5 * absf(q.w))
	longest += maxf(u[14].length(), u[15].length()) + u[16].length()
	reach = maxf(_last_reach, longest)
	_last_reach = longest
	for id in PARTS:
		previous[id] = output[id]
	if not engine_free:
		output[&"engine"] = u.slice(0, 4)
	output[&"fuselage"] = u.slice(2, 10)
	if not tail_free:
		output[&"tail"] = u.slice(8, 17)
	if not moving:
		for id in PARTS:
			previous[id] = output[id].duplicate()
	active = moving or longest > 0.0


# A posição de repouso dos pontos aerodinâmicos é fixa. Somente as
# coordenadas nodais variam durante o voo.
var _hub := _fixed(&"engine", HUB)
var _rear := _fixed(&"engine", ENGINE_REAR)
var _tail_left := _fixed(&"tail", Vector3(-1.72, 0.23, 4.85))
var _tail_right := _fixed(&"tail", Vector3(1.72, 0.23, 4.85))
var _tail_foot := _fixed(&"tail", Vector3(0.0, 0.34, 4.85))
var _tail_top := _fixed(&"tail", Vector3(0.0, 1.44, 4.85))
var _tail_front := _fixed(&"tail", Vector3(0.0, 0.23, 4.45))
var _tail_rear := _fixed(&"tail", Vector3(0.0, 0.23, 5.98))
var _tail_center := _fixed(&"tail", Vector3(0.0, 0.23, 4.85))
var _tail_fin := _fixed(&"tail", Vector3(0.0, 0.52, 4.85))


func _aerodynamic_axes(f) -> void:
	if not f.detached[&"engine"]:
		var engine: PackedVector4Array = f.frame_flex[&"engine"]
		thrust_arm = HUB + _hub.offset(engine)
		thrust_axis = (thrust_arm - ENGINE_REAR - _rear.offset(engine)).normalized()
	if f.detached[&"tail"]:
		return
	var tail: PackedVector4Array = f.frame_flex[&"tail"]
	var left := _tail_left.offset(tail)
	var right := _tail_right.offset(tail)
	var foot := _tail_foot.offset(tail)
	var top := _tail_top.offset(tail)
	var a := _tail_front.offset(tail)
	var b := _tail_rear.offset(tail)
	var chord := Vector3.BACK * 1.53 + b - a
	var span := Vector3.RIGHT * 3.44 + right - left
	var upright := Vector3.UP * 1.10 + top - foot
	elevator_axis = chord.cross(span).normalized()
	fin_axis = upright.cross(chord).normalized()
	elevator_offset = _tail_center.offset(tail) * 0.5 + (left + right) * 0.25
	fin_offset = _tail_fin.offset(tail)
	elevator_scale = clampf(span.x / 3.44, 0.0, 1.0)
	fin_scale = clampf(upright.y / 1.10, 0.0, 1.0)
	incidence = clampf(atan2(elevator_axis.z, elevator_axis.y), -0.20, 0.20)


func release(part: StringName) -> void:
	if part == &"engine":
		engine_free = true
	elif part == &"tail":
		tail_free = true


func advance(f, dt: float) -> void:
	if moving:
		_solve(dt)
		_integrate(dt)
		_publish(f.frame_flex)
		_aerodynamic_axes(f)
	# O primeiro passo do impacto ainda deforma a peça. Depois, os nós
	# exclusivos deixam de transmitir esforços e a malha liberada congela.
	engine_free = f.detached[&"engine"]
	tail_free = f.detached[&"tail"]
