extends RefCounted
## Contato com terreno por roda e por zona da célula, em SI.
## O solo usa suspensão e atrito. As colisões rígidas usam massa efetiva
## no ponto de impacto e impulsos sequenciais dissipativos.

const Soil := preload("res://sim/soil.gd")
const REST_HEIGHT := 1.25
const Airframe := preload("res://sim/airframe.gd")
const Structure := preload("res://sim/structure.gd")
const Hydrodynamics := preload("res://sim/hydrodynamics.gd")
const GEAR := [
	[&"gear_l", Vector3(-1.27, -1.25, 0.38), 85000.0, 5100.0],
	[&"gear_r", Vector3(1.27, -1.25, 0.38), 85000.0, 5100.0],
	[&"gear_n", Vector3(0.0, -1.25, -1.27), 47000.0, 3900.0],
]

# Centro local, raio das esferas varridas contra obstáculos verticais e
# espessura para sondar o solo. O disco da hélice tem sondas na periferia.
const SHELL := [
	[&"prop", Vector3(0, -0.90, -2.30), 0.11, 0.065],
	[&"prop", Vector3(-0.80, 0, -2.30), 0.18, 0.16],
	[&"prop", Vector3(0.80, 0, -2.30), 0.18, 0.16],
	[&"prop", Vector3(0, 0.90, -2.30), 0.11, 0.065],
	[&"engine", Vector3(0, 0, -1.65), 0.60, 0.46],
	[&"fuselage", Vector3(0, 0.12, -0.69), 0.67, 0.65],
	[&"fuselage", Vector3(0, 0.12, 0.25), 0.67, 0.70],
	[&"fuselage", Vector3(0, 0.15, 1.29), 0.58, 0.56],
	[&"fuselage", Vector3(0, 0.19, 2.31), 0.49, 0.45],
	[&"tail", Vector3(0, 0.22, 3.24), 0.44, 0.36],
	[&"tail", Vector3(0, 0.23, 4.08), 0.39, 0.30],
	[&"tail", Vector3(0, 0.23, 4.88), 0.44, 0.24],
	[&"tail", Vector3(0, 0.23, 5.71), 0.29, 0.20],
	[&"tail", Vector3(0, 1.22, 5.34), 0.28, 0.25],
	[&"tail", Vector3(-1.26, 0.23, 5.18), 0.49, 0.08],
	[&"tail", Vector3(1.26, 0.23, 5.18), 0.49, 0.08],
	[&"wing_l", Vector3(-1.04, 0.86, -0.02), 0.52, 0.11],
	[&"wing_l", Vector3(-2.05, 0.88, 0.00), 0.52, 0.11],
	[&"wing_l", Vector3(-3.06, 0.89, 0.03), 0.52, 0.11],
	[&"wing_l", Vector3(-4.07, 0.91, 0.05), 0.52, 0.1],
	[&"wing_l", Vector3(-5.06, 0.92, 0.08), 0.49, 0.1],
	[&"wing_r", Vector3(1.04, 0.86, -0.02), 0.52, 0.11],
	[&"wing_r", Vector3(2.05, 0.88, 0.00), 0.52, 0.11],
	[&"wing_r", Vector3(3.06, 0.89, 0.03), 0.52, 0.11],
	[&"wing_r", Vector3(4.07, 0.91, 0.05), 0.52, 0.1],
	[&"wing_r", Vector3(5.06, 0.92, 0.08), 0.49, 0.1],
	[&"gear_l", Vector3(-1.27, -1.02, 0.38), 0.23, 0.0],
	[&"gear_r", Vector3(1.27, -1.02, 0.38), 0.23, 0.0],
	[&"gear_n", Vector3(0, -1.04, -1.27), 0.21, 0.0],
]

var force := Vector3.ZERO
var moment := Vector3.ZERO
var _on := false
var _air_time := 0.0
var _wheel_loaded := [false, false, false]
var _last_strike := [-1.0, -1.0, -1.0]
var _embed_time := 0.0
var _probe := Airframe.Sample.new()
var _hydro := Hydrodynamics.new()
## Cumulative energy removed by skin friction, independent of wheel work.
## Difference successive readings to include intermediate contacts at 120 Hz.
var scrape_j := 0.0


func reset() -> void:
	_on = false
	_air_time = 0.0
	_wheel_loaded.fill(false)
	_last_strike.fill(-1.0)
	_embed_time = 0.0
	scrape_j = 0.0


func _touch(f, p: Vector3, kind: StringName, part: StringName) -> void:
	if not _on and (_air_time > 0.18 or (f.touchdowns == 0 and not f.on_ground)):
		f.record_touchdown(p, kind, part)
	_on = true
	_air_time = 0.0
	f.on_ground = true


static func _normal(f, p: Vector3, kind: StringName) -> Vector3:
	if kind in [&"paved", &"water"]:
		return Vector3.UP
	var dx: float = f.env.ground(p.x + 0.3, p.z) - f.env.ground(p.x - 0.3, p.z)
	var dz: float = f.env.ground(p.x, p.z + 0.3) - f.env.ground(p.x, p.z - 0.3)
	return Vector3(-dx, 0.6, -dz).normalized()


func _wheel(f, i: int, dt: float, wet: bool) -> void:
	var wh: Array = GEAR[i]
	var id: StringName = wh[0]
	if f.detached[id]:
		_wheel_loaded[i] = false
		return
	var nose := i == 2
	var k: float = wh[2]
	var damping: float = wh[3]
	var static_load: float = (0.38 / 1.65 if nose else 0.635 / 1.65) * 11343.0
	var extension := static_load / k
	var leg = f._structure.legs[i]
	var collapse: float = 0.36 * f.damage[id] * f.damage[id] + leg.permanent.y
	f.compression[id] = collapse - extension
	if f.agl_m > 3.2:
		_wheel_loaded[i] = false
		return
	var r: Vector3 = wh[1] + Vector3(leg.u.x, 0.0, leg.u.z)
	r.y += collapse - extension
	var p: Vector3 = f.position + f.basis * r
	var depth: float = f.env.ground(p.x, p.z) - p.y
	if depth <= 0.0:
		_wheel_loaded[i] = false
		return
	var kind: StringName = f.env.surface(p.x, p.z)
	if kind == &"water":
		return
	_touch(f, p, kind, id)
	var normal := _normal(f, p, kind)
	r.y += minf(depth, 0.38)
	var v: Vector3 = f.velocity + f.basis * f.omega.cross(r)
	var descent := -v.dot(normal)
	var front: Vector3 = (-f.basis.z).slide(normal).normalized()
	if nose:
		front = front.rotated(normal, -deg_to_rad(10.0) * f.rudder)
	var right := front.cross(normal)
	var longitudinal := v.dot(front)
	var lateral := v.dot(right)
	var rough := 1.0 if kind == &"paved" else (1.17 if kind == &"grass" else 1.31)
	var severity := sqrt(maxf(0.0, descent) ** 2 + 0.38 * lateral * lateral) * rough
	if not _wheel_loaded[i] and f.time_s - _last_strike[i] > 0.24:
		_last_strike[i] = f.time_s
		var threshold := 2.45 if nose else 2.8
		var amount := maxf(0.0, severity - threshold) ** 2 * (0.012 if nose else 0.009)
		if kind == &"dirt" and nose and severity > 6.0 and longitudinal > 11.0:
			_embed_time = 0.17
		f.impact = maxf(f.impact, clampf((severity - 0.4) / 6.0, 0.0, 1.0))
		if amount>0. and kind!=&"paved":
			Soil.deposit(f.soil,id,wh[1]+Vector3.UP*(.21 if nose else .23),kind,amount*2.2)
		f.strike(id, p, amount, kind)
	_wheel_loaded[i] = true
	f.compression[id] = minf(0.35, depth - extension + collapse)
	# Batente progressivo e amortecimento maior na extensão. A pista
	# nunca atrai o avião, mesmo durante a expansão rápida da mola.
	var spring := k * depth + 640000.0 * maxf(0.0, depth - 0.155) ** 2
	var normal_load := maxf(0.0, spring + damping * descent * (1.0 if descent > 0.0 else 1.55))
	if normal_load <= 0.0:
		return
	normal_load = minf(normal_load, 120000.0)
	var brake: float = 0.0 if nose else (f.brake_l if i == 0 else f.brake_r)
	var sliding := 0.74 if kind == &"paved" else (0.44 if kind == &"grass" else 0.57)
	var rolling := 0.022 if kind == &"paved" else (0.046 if kind == &"grass" else 0.073)
	if wet and (kind == &"paved" or kind == &"grass"):
		# Velocidade da roda no plano da pista, sem componente vertical ou
		# vento. A perda de aderência afeta tanto o freio como a força lateral.
		# Os fatores são estimativas para o jogo, descritas em docs/aderencia.md.
		var speed_sq := longitudinal * longitudinal + lateral * lateral
		var loss := speed_sq / (speed_sq + 15.0 * 15.0)
		sliding *= (1.0 - 0.45 * loss) if kind == &"paved" else (0.92 - 0.37 * loss)
	var brake_limit: float = rolling + brake * sliding * 0.73 + f.damage[id] * 0.24
	var braking := brake_limit * tanh(longitudinal / 0.42)
	if f.dynamic_propulsion and absf(longitudinal) < 0.18:
		# A marcha lenta gera tração. Enquanto o pneu está em repouso,
		# a resistência inicial pode equilibrá-la até o limite de aderência.
		var drive: float = f._aero.thrust * (-f.basis.z).dot(front) / (f.mass * f.gravity)
		braking = clampf(braking + drive * (1.0 - smoothstep(0.0, 0.18, absf(longitudinal))),
				-brake_limit, brake_limit)
	var scrub := sliding * tanh(lateral / maxf(0.51, absf(longitudinal) * 0.15))
	var friction := (front * braking + right * scrub).limit_length(sliding)
	# O garfo dianteiro pode enterrar-se em solo fofo sob carga alta.
	if nose and kind != &"paved" and depth > 0.12:
		var dig := smoothstep(0.12, 0.24, depth) * (1.38 if kind == &"dirt" else 0.46)
		friction += front * dig * tanh(longitudinal / 4.0)
		f.strike(id, p, dig * normal_load * dt / 14000.0, kind)
	if kind!=&"paved" and f.damage[id]>.06 and absf(longitudinal)>4.:
		var work := normal_load*dt*(absf(lateral*scrub)+absf(braking*longitudinal))
		Soil.deposit(f.soil,id,wh[1]+Vector3.UP*(.21 if nose else .23),kind,work/15000.)
	var reaction: Vector3 = f.basis.transposed() * (normal - friction) * normal_load
	leg.force = reaction
	force += reaction
	moment += r.cross(reaction)


func _water(f, dt: float) -> void:
	_hydro.solve(f, dt)
	Soil.immersed(f,dt)
	force += _hydro.force
	moment += _hydro.moment
	# Rodas e asas podem tocar antes. A entrada que orienta a esteira,
	# a caixa-preta e a missão é o primeiro contato da cabine com a água.
	if _hydro.cabin_weight <= 0.0:
		return
	var p := _hydro.entry
	if not f.in_water:
		var speed: float = maxf(0.0, -f.velocity.y)
		var severity: float = speed * 0.09 + absf(f.pitch_deg) / 36.0 + absf(f.bank_deg) / 32.0
		_touch(f, p, &"water", &"fuselage")
		f.in_water = true
		f.ditch_entry = p
		f.ditch_speed = f.velocity
		f.ditch_time = f.time_s
		f.engine_running = false
		f.impact = clampf(severity, 0.34, 1.0)
		f.strike(&"fuselage", p, clampf(severity * 0.45, 0.09, 1.0), &"water")
		if severity > 1.2 or f.gs_kt > 83.0:
			f.mark_crash(&"fuselage", p, &"water")
	_on = true


func support(f, dt: float) -> void:
	force = Vector3.ZERO
	moment = Vector3.ZERO
	_on = false
	# O ambiente de bancada pode omitir o clima. Uma tempestade também
	# pode começar depois do reset, inclusive durante a corrida de pouso.
	var wet: bool = f.agl_m <= 3.2 and f.env.get(&"weather") == 2
	for i in 3:
		_wheel(f, i, dt, wet)
	if _embed_time > 0.0:
		_embed_time -= dt
		var r := Vector3(0.0, -1.55, -1.27)
		var v: Vector3 = f.basis.transposed() * f.velocity + f.omega.cross(r)
		var resistance := minf(215000.0, 1750.0 * maxf(0.0, -v.z) ** 2)
		force.z += resistance
		moment += r.cross(Vector3.BACK * resistance)
	if f.surface == &"water" and f.agl_m < 6.0 + f._structure.reach:
		_water(f, dt)


static func _effective_mass(f, r: Vector3, direction: Vector3) -> float:
	var axis: Vector3 = (r - f.cg_local).cross(f.basis.transposed() * direction)
	return 1.0 / (1.0 / f.mass + axis.dot(f.inverse_moment(axis)))


static func _apply(f, r: Vector3, j: Vector3) -> void:
	var dw: Vector3 = f.inverse_moment((r - f.cg_local).cross(f.basis.transposed() * j))
	f.velocity += j / f.mass
	f.omega += dw
	if f.offset_mass:
		f.velocity -= f.basis * dw.cross(f.cg_local)


static func _severity(part: StringName, energy: float) -> float:
	# Energia de deformação disponível no modo de impacto local.
	match part:
		&"prop":
			return maxf(0.0, energy - 55.0) / 1800.0
		&"gear_l", &"gear_r", &"gear_n":
			return maxf(0.0, energy - 500.0) / 11500.0
		&"wing_l", &"wing_r":
			return maxf(0.0, energy - 220.0) / 15600.0
		&"tail":
			return maxf(0.0, energy - 400.0) / 18700.0
		&"engine":
			return maxf(0.0, energy - 1500.0) / 119000.0
	return maxf(0.0, energy - 1600.0) / 117000.0


## Um candidato só existe no passo corrente. As posições e velocidades são
## globais. O braço permanece no referencial local da aeronave até o avanço.
class Contact:
	var part: StringName
	var point: Vector3
	var arm: Vector3
	var normal: Vector3
	var kind: StringName
	var node_speed: Vector3
	var gap: float
	var terrain: bool

	func _init(f, id: StringName, p: Vector3, n: Vector3, material: StringName,
			local_motion: Vector3, clearance := 0.0, on_terrain := false) -> void:
		part = id
		point = p
		arm = f.basis.transposed() * (p - f.position)
		normal = n
		kind = material
		node_speed = local_motion
		gap = clearance
		terrain = on_terrain


## No caso simétrico, duas reações de mesma intensidade equivalem a uma
## resultante no ponto médio. Distribuir o trabalho sem escolher um lado.
static func _opposite(f, hit: Contact, remaining: Array[Contact]) -> Contact:
	if not hit.terrain or (hit.part != &"wing_l" and hit.part != &"wing_r"):
		return null
	if absf(f.basis.x.dot(hit.normal)) > 1.e-5 or absf(f.cg_local.x) > 1.e-5 or \
			absf(f.omega.z) > 1.e-5 or absf(f.omega.y) > 1.e-5 or \
			f.damage.wing_l != f.damage.wing_r:
		return null
	var other := &"wing_r" if hit.part == &"wing_l" else &"wing_l"
	var mirror := hit.arm
	mirror.x = -mirror.x
	for i in remaining.size():
		var peer := remaining[i]
		if peer.part == other and peer.terrain and peer.kind == hit.kind and \
				peer.normal.distance_squared_to(hit.normal) < 1.e-10 and \
				peer.node_speed.distance_squared_to(hit.node_speed) < 1.e-8 and \
				absf(peer.gap - hit.gap) < 1.e-5 and peer.arm.distance_squared_to(mirror) < 1.e-8:
			return remaining.pop_at(i)
	return null


func _impact(f, hit: Contact, pair: Contact = null) -> void:
	var part := hit.part
	var n := hit.normal
	var kind := hit.kind
	var count := 1 if pair == null else 2
	var r := hit.arm if pair == null else (hit.arm + pair.arm) * 0.5
	var v: Vector3 = f.velocity + f.basis * f.omega.cross(r)
	var closing := -v.dot(n)
	var combined := closing - hit.node_speed.dot(n)
	if combined <= 0.0:
		return
	var local_normal: Vector3 = f.basis.transposed() * n
	if closing <= 0.0:
		# Só a deformação local fechou a folga. Dissipar o movimento dos
		# nós sem transferir energia espúria para o corpo inteiro.
		if f.flex.has(part):
			f._structure.impact(part, hit.arm, local_normal, 0.0, INF)
			if pair != null:
				f._structure.impact(pair.part, pair.arm, local_normal, 0.0, INF)
		else:
			f._frame.impact(part, r, local_normal, 0.0, INF)
		return
	var me := _effective_mass(f, r, n)
	var j := minf(closing, combined) * 1.027 * me
	var energy := 0.5 * me * closing * closing
	if f.flex.has(part):
		# Reservar a parcela dos nós flexíveis antes de repartir o trabalho.
		energy = 0.65 * j * (closing - 0.5 * j / me) / count
	elif f._frame.active:
		energy = j * (closing - 0.5 * j / me)
	var loss := _severity(part, energy)
	if part == &"prop" and f.rpm > 320.0:
		loss = maxf(loss, 0.80)
	for i in count:
		var target := hit if i == 0 else pair
		if kind == Soil.EARTH or kind == Soil.GRASS:
			Soil.deposit(f.soil, target.part, target.arm, kind, energy / 6200.0)
		f.strike(target.part, target.point, loss, kind)
	f.impact = maxf(f.impact, clampf(closing / 6.0, 0.0, 1.0))
	if f.detached[part]:
		j *= 0.34 if part == &"engine" else 0.24
	var work := j * (closing - 0.5 * j / me)
	if f.flex.has(part):
		for i in count:
			var target := hit if i == 0 else pair
			f._structure.impact(target.part, target.arm, local_normal, work / count, j / count)
	else:
		f._frame.impact(part, r, local_normal, work, j)
	_apply(f, r, n * j)
	var slide: Vector3 = (f.velocity + f.basis * f.omega.cross(r)).slide(n)
	var speed := slide.length()
	if speed > 0.0001:
		var direction := slide / speed
		var limit := 0.54 if kind == &"paved" else 0.66
		var tangent_mass := _effective_mass(f, r, direction)
		var friction := minf(j * limit, speed * tangent_mass)
		_apply(f, r, -direction * friction)
		if not f.detached[part]:
			var scrape := friction * (speed - 0.5 * friction / tangent_mass)
			scrape_j += scrape
			for i in count:
				var target := hit if i == 0 else pair
				if kind == Soil.EARTH or kind == Soil.GRASS:
					Soil.deposit(f.soil, target.part, target.arm, kind, scrape / count / 14500.0)
				f.strike(target.part, target.point, minf(0.08, friction * speed / count / 330000.0), kind)


## Cada impulso muda a velocidade das demais sondas. Recalcular o instante
## em que cada uma alcança seu plano tangente. Em caso de empate, atender
## primeiro a maior penetração e usar a posição para um desempate estável.
func _resolve(f, hits: Array[Contact], rotation: Basis, dt: float) -> void:
	var clock := 0.0
	var drift := Vector3.ZERO
	var spin := Vector3.ZERO
	while not hits.is_empty():
		var next := dt
		var depth := -INF
		var index := -1
		for i in hits.size():
			var hit := hits[i]
			if f.detached[hit.part]:
				continue
			var gap := hit.gap + hit.normal.dot(drift + rotation * spin.cross(hit.arm))
			var speed := -hit.normal.dot(f.velocity + rotation * f.omega.cross(hit.arm) + hit.node_speed)
			if speed <= 0.0 and (clock > 0.0 or gap > 0.0):
				continue
			var t := maxf(clock, gap / speed) if speed > 0.0 else 0.0
			if t >= dt:
				continue
			if t < next or (t == next and (-gap > depth or (-gap == depth and hit.point < hits[index].point))):
				next = t
				depth = -gap
				index = i
		if index < 0:
			break
		var hit: Contact = hits.pop_at(index)
		clock = next
		var v: Vector3 = f.velocity
		var w: Vector3 = f.omega
		if hit.terrain:
			_touch(f, hit.point, hit.kind, hit.part)
		_impact(f, hit, _opposite(f, hit, hits))
		drift += (v - f.velocity) * clock
		spin += (w - f.omega) * clock
	# Flight integra a velocidade final pelo passo inteiro. Repor somente a
	# diferença anterior ao choque, inclusive a rotação de primeira ordem.
	f.position += drift
	if spin.length_squared() > 1.e-12:
		f.basis = rotation * Basis(spin.normalized(), spin.length())
		if f.offset_mass:
			# A correção da atitude não pode acelerar o centro de massa.
			var cg: Vector3 = f.cg_local
			f.position += rotation * (spin.cross(cg) + cg) - f.basis * cg
			var arm_velocity: Vector3 = f.omega.cross(cg)
			f.velocity += rotation * arm_velocity - f.basis * arm_velocity


func collide(f, origin: Vector3, rotation: Basis, dt: float) -> void:
	var nearest := 1.01
	var closest := {}
	var closest_probe := Vector3.INF
	var closest_speed := Vector3.ZERO
	var part: StringName = &""
	var near_terrain: bool = f.agl_m < 8.5
	# A esfera inclui todas as sondas e o arco de rotação do ponto mais
	# distante. A rejeição espacial nunca desabilita o teste do terreno.
	var near_obstacle := true
	var bent: bool = f._frame.active
	if f.env.has_method(&"may_hit"):
		var radius: float = 6.02 + maxf(f._structure.reach, f._frame.reach)
		near_obstacle = f.env.may_hit(origin, origin + f.velocity * dt, radius * (1.0 + f.omega.length() * dt))
	if not near_obstacle and not near_terrain:
		f.on_ground = false
		_air_time += dt
		return
	var up := rotation.transposed() * Vector3.UP
	var frame: Airframe = f._frame
	var structure: Structure = f._structure
	var flex: Dictionary = f.flex
	var current: Dictionary = f.frame_flex
	var detached: Dictionary = f.detached
	var hits: Array[Contact] = []
	for shape in SHELL:
		var id: StringName = shape[0]
		var height: float = shape[3]
		# As esferas de roda só participam da varredura de obstáculos.
		if detached[id] or (not near_obstacle and height <= 0.0):
			continue
		var r: Vector3 = shape[1]
		var wing_or_gear := flex.has(id)
		var frame_part := bent and not wing_or_gear and id != &"prop"
		var node_speed := Vector3.ZERO
		var p: Vector3
		var v: Vector3
		var end: Vector3
		# A célula amassada toca o solo no pé da esfera. Calcular também
		# o movimento do centro apenas se houver obstáculo ao alcance.
		if near_obstacle or not frame_part:
			if wing_or_gear:
				var old := Structure.offset(structure.previous[id], r)
				node_speed = rotation * (Structure.offset(flex[id], r) - old) / dt
				r += old
			elif bent:
				var owner := &"engine" if id == &"prop" else id
				Airframe.locate(_probe, owner, Airframe.HUB if id == &"prop" else r)
				var old := _probe.offset(frame.previous[owner])
				if frame.moving:
					node_speed = rotation * (_probe.offset(current[owner]) - old) / dt
				r += old
			p = origin + rotation * r
			v = f.velocity + rotation * f.omega.cross(r) + node_speed
			end = p + v * dt
		if near_terrain and height > 0.0:
			var center := p
			var final := end
			var local_speed := node_speed
			if frame_part:
				var base: Vector3 = shape[1] - up * height
				Airframe.locate(_probe, id, base)
				var old := _probe.offset(frame.previous[id])
				if frame.moving:
					local_speed = rotation * (_probe.offset(current[id]) - old) / dt
				var arm := base + old
				center = origin + rotation * arm + Vector3.UP * height
				final = center + (f.velocity + rotation * f.omega.cross(arm) + local_speed) * dt
			var terrain: float = f.env.ground(final.x, final.z)
			if final.y < terrain + height:
				var kind: StringName = f.env.surface(final.x, final.z)
				if kind != &"water":
					var n := _normal(f, final, kind)
					var point := center - n * height
					var gap: float = (center.y - height - f.env.ground(center.x, center.z)) * n.y
					hits.append(Contact.new(f, id, point, n, kind, local_speed, gap, true))
		if not near_obstacle:
			continue
		var hit: Dictionary = f.env.sweep(p, end, shape[2])
		if not hit.is_empty() and v.dot(hit.normal) < -0.001 and (hit.get("t", 0.0) < nearest or
				(hit.get("t", 0.0) == nearest and p < closest_probe)):
			nearest = hit.get("t", 0.0)
			closest = hit
			closest_probe = p
			closest_speed = node_speed
			part = id
	if not closest.is_empty():
		var obstacle := Contact.new(f, part, closest.position, closest.normal, closest.kind, closest_speed)
		if hits.is_empty():
			_impact(f, obstacle)
		else:
			var v: Vector3 = f.velocity + rotation * f.omega.cross(obstacle.arm) + closest_speed
			obstacle.gap = -dt * nearest * v.dot(obstacle.normal)
			hits.append(obstacle)
	if not hits.is_empty():
		_resolve(f, hits, rotation, dt)
	f.on_ground = _on
	if _on and (f.basis.y.y < 0.32 or (f.detached[&"gear_l"] and f.detached[&"gear_r"])):
		f.mark_crash(&"fuselage", f.position, f.surface)
	if not _on:
		_air_time += dt
