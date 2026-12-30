# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Impactos da célula entre duas amostras de 120 Hz. A sequência dos
## contatos pode mudar o dano, o movimento e as leituras da cabine.
const Flight := preload("res://sim/flight.gd")
const Contact := Flight.Contacts.Contact
const Env := preload("res://tests/sim_env.gd")
const Ledger := preload("res://tests/sim_balance_audit.gd")
const DT := 1.0 / 120.0
const OFF := {"assisted": false, "throttle": 0.0, "fuel": false, "brake": 0.0}
var checks := 0
var failures := 0


class Ramp extends Env:
	var slope := 0.0

	func ground(x: float, _z: float) -> float:
		return x * slope


func _init() -> void:
	for slope in [0.0, 0.15, -0.30]:
		_phase(slope)
	for gap in [0.0, 0.02]:
		_check(_ordered(gap, false) == _ordered(gap, true), "ordem das sondas")
	var level := _inverted(0.0)
	var left := _inverted(-0.1)
	var right := _inverted(0.1)
	_check(absf(level) < 0.0001, "sem rolagem espúria no choque simétrico")
	_check(absf(left + right) < 0.0001 and absf(left) > 0.01, "atitudes espelhadas")
	for sink in [17.0, 21.0, 28.0, 35.0, 45.0]:
		_drop(sink)
	print("CONTACT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		return
	failures += 1
	if failures <= 10:
		printerr("FAIL ", label)


## A sonda inferior da hélice é a única a atingir este plano. Deslocar
## somente o instante do choque, mantendo as velocidades de incidência.
func _phase(slope: float) -> void:
	var e := Ramp.new()
	e.slope = slope
	if slope != 0.0:
		e.kind = &"grass"
	var reference := Vector3.ZERO
	var spin := Vector3.ZERO
	for fraction in [0.05, 0.50, 0.95]:
		var f := Flight.new(e)
		var v := Vector3(2.0, -4.0, -12.0)
		var t: float = fraction * DT
		var p := Vector3.UP * (0.965 + (v.x * slope - v.y) * t)
		f.reset(p, 80.0)
		f.basis = Basis.IDENTITY
		f.velocity = v
		f.rpm = 0.0
		f._read_state()
		f._integrating = true
		f._contacts.collide(f, p, f.basis, DT)
		var end := f.position + f.velocity * DT
		var expected := p + v * t + f.velocity * (DT - t)
		_check(f.on_ground and f.velocity.y > v.y, "detecção na rampa")
		_check(end.distance_to(expected) < 0.00001, "trecho anterior ao impulso")
		if reference == Vector3.ZERO:
			reference = f.velocity
			spin = f.omega
		_check(reference.distance_to(f.velocity) < 0.0001 and spin.distance_to(f.omega) < 0.0001,
				"impulso independente do instante de contato")


func _ordered(gap: float, reverse: bool) -> PackedByteArray:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP * 0.6, 80.0)
	f.basis = Basis.IDENTITY
	f.velocity = Vector3(0.0, -18.0, -29.0)
	f._integrating = true
	var hits: Array[Contact] = []
	for p in [[&"fuselage", 0.25], [&"engine", -1.65], [&"tail", 3.24]]:
		var point := Vector3(0.0, gap, p[1])
		hits.append(Contact.new(f, p[0], point, Vector3.UP, &"paved", Vector3.ZERO, gap, true))
	if reverse:
		hits.reverse()
	f._contacts._resolve(f, hits, f.basis, DT)
	_check(f.touchdowns == 1 and f.damage.fuselage > 0.0, "múltiplas sondas, um toque")
	return var_to_bytes([f.events, f.position, f.basis, f.velocity, f.omega, f.damage])


func _inverted(bank: float) -> float:
	var f := Flight.new(Env.new())
	f.reset(Vector3.UP * 2.0, 80.0)
	f.velocity = Vector3(0.0, -25.0, -29.0)
	f.rpm = 0.0
	f.basis = Basis(Vector3.RIGHT, deg_to_rad(-5.0)) * Basis(Vector3.FORWARD, deg_to_rad(bank)) \
			* Basis(Vector3.LEFT, Vector3.DOWN, Vector3.BACK)
	var height := 0.0
	for shape in Flight.Contacts.SHELL:
		if shape[3] > 0.0:
			height = maxf(height, shape[3] - (f.basis * shape[1]).y)
	f.position.y = height + 0.1 * DT * 25.0
	f._read_state()
	f._integrating = true
	var before := f.mass * f.velocity.length_squared()
	f._contacts.collide(f, f.position, f.basis, DT)
	var after := f.mass * f.velocity.length_squared() + f.omega.dot(f.tensor * f.omega)
	_check(after < before, "choque dissipativo")
	if bank == 0.0:
		_check(f.damage.wing_l > 0.0 and f.damage.wing_l == f.damage.wing_r, "dano simétrico")
	return f.omega.z


## Variar a fase da queda, sem alterar a integração ou filtrar as leituras.
## O balanço inclui a hélice, as peças soltas e a energia potencial.
func _drop(sink: float) -> void:
	var low := INF
	var high := 0.0
	var state := -1
	var rebound := 0.0
	var ratio := 0.0
	for h in [1.340, 1.345, 1.348, 1.349, 1.350, 1.351, 1.352, 1.360, 1.370, 1.380]:
		var f := Flight.new(Env.new())
		f.reset(Vector3.UP * h, 80.0)
		f.basis = Basis.IDENTITY
		f.velocity = Vector3(0.0, -sink, -29.0)
		f._read_state()
		f.occupant.reset(f)
		var start: float = Ledger.ledger(f).energy
		for tick in 44:
			f.step(DT, OFF)
			var book := Ledger.ledger(f)
			var potential: float = f.gravity * (book.mass * (f.position.y - h) + book.first.y)
			ratio = maxf(ratio, (book.energy + potential) / start)
			rebound = maxf(rebound, f.velocity.y)
		if state < 0:
			state = f.occupant.state
		_check(f.occupant.state == state and f.crashed, "desfecho consistente a %.1f m/s" % sink)
		low = minf(low, f.occupant.trauma)
		high = maxf(high, f.occupant.trauma)
	_check(high > 0.0 and high - low < high * 0.08, "dispersão entre alturas vizinhas")
	_check(ratio <= 1.001 and rebound < 0.20 * sink, "energia e rebote")
	print("DROP sink=%.1f trauma=%.3f..%.3f rebound=%.3f ratio=%.5f" % [sink, low, high, rebound, ratio])
