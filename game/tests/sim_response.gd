# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Resposta sem assistência, sem vento e com massa fixa. Veja docs/resposta.md.

const Flight := preload("res://sim/flight.gd")
const Aero := preload("res://sim/aero.gd")
const Env := preload("res://tests/sim_env.gd")
const HZ := 120
const DT := 1.0 / HZ
const HEIGHT := 900.0
const POINTS := [65, 85, 105]
# Nome, eixo, amplitude normalizada, amostras por segmento, duração total.
const INPUTS := [
	["q", 0, 0.04, 42, 10],
	["p", 1, 0.05, 42, 10],
	["r", 2, 0.05, 42, 10],
	["slow", 0, 0.025, 240, 96],
	["turn", 1, 0.05, 78, 35],
]
const N := 6
var checks := 0
var failures := 0
var trace: FileAccess
var legacy := false

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	legacy = "legacy" in args
	if "csv" in args:
		var folder := ProjectSettings.globalize_path("res://../.cache/dynamics")
		DirAccess.make_dir_recursive_absolute(folder)
		trace = FileAccess.open(folder + "/response.csv", FileAccess.WRITE)
		if not trace:
			printerr("Falha ao abrir CSV ", folder)
			quit(2)
			return
		trace.store_line("ias,trial,sign,tick,command,tas,alpha,q,pitch,beta,p,r,bank,alt,rpm,thrust,elevator,aileron,rudder")
	for kt: int in POINTS:
		var trim := _trim(kt)
		_baseline(kt, trim)
		for trial in INPUTS:
			_run(kt, trim, trial)
	if trace:
		trace.close()
	print("RESPONSE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _init_aircraft(kt: int) -> Flight:
	var f := Flight.new(Env.new())
	f.dynamic_propulsion = not legacy
	f.elevation = 0.0
	f.reset(Vector3.UP * HEIGHT, kt)
	f.assisted = false
	return f


func _balance(f: Flight, u: PackedFloat64Array) -> PackedFloat64Array:
	f._structure.reset(Flight.Contacts.GEAR)
	f.load_g = 1.0
	f.basis = Basis(Vector3.BACK, -u[1]) * Basis(Vector3.RIGHT, u[0])
	f._read_state()
	f.elevator = u[2]
	f.aileron = u[3]
	f.rudder = u[4]
	f.throttle = u[5]
	f.power = f.throttle
	f.rpm = f._rpm_target(false)
	# Relaxação elástica com posição e atitude fixas. Sem avanço do relógio.
	for i in 96:
		f._aero.evaluate(f)
		f.load_g = f._aero.force.y / (f.mass * Aero.G)
		f._structure.advance(f, DT)
	var a := f.basis * f._aero.force / f.mass + Vector3.DOWN * Aero.G
	var w := f._aero.moment / f.inertia
	return PackedFloat64Array([a.x, a.y, a.z, w.x, w.y, w.z])


func _trim(kt: int) -> PackedFloat64Array:
	var f := _init_aircraft(kt)
	var u := PackedFloat64Array([deg_to_rad(f.aoa_deg), 0., f.elevator, 0., 0., f.throttle])
	var best := u.duplicate()
	var best_error := INF
	const EPS := 0.0005
	for iteration in 8:
		var residual := _balance(f, u)
		var error := 0.0
		for v in residual:
			error = maxf(error, absf(v))
		if error < best_error:
			best = u.duplicate()
			best_error = error
		if error < 0.000005:
			break
		var jacobian: Array[PackedFloat64Array] = []
		for i in N:
			var row := PackedFloat64Array()
			row.resize(N + 1)
			row[N] = -residual[i]
			jacobian.append(row)
		for j in N:
			var v := u.duplicate()
			v[j] += EPS
			var shifted := _balance(f, v)
			for i in N:
				jacobian[i][j] = (shifted[i] - residual[i]) / EPS
		# Gauss-Jordan com pivoteamento parcial.
		for i in N:
			var pivot := i
			for j in range(i + 1, N):
				if absf(jacobian[j][i]) > absf(jacobian[pivot][i]):
					pivot = j
			var temp := jacobian[i]
			jacobian[i] = jacobian[pivot]
			jacobian[pivot] = temp
			var scale := jacobian[i][i]
			if absf(scale) < 1.0e-8:
				_check(false, "trim singular %d" % kt)
				return u
			for k in range(i, N + 1):
				jacobian[i][k] /= scale
			for j in N:
				if j != i:
					var coeff := jacobian[j][i]
					for k in range(i, N + 1):
						jacobian[j][k] -= coeff * jacobian[i][k]
		for i in N:
			u[i] += jacobian[i][N]
	return best


func _command(f: Flight, trim: PackedFloat64Array, delta: Vector3) -> Dictionary:
	return {"assisted":false, "auto_rudder":false, "pitch":trim[2] - f._neutral + delta.x,
			"roll":trim[3] + delta.y, "yaw":trim[4] + delta.z, "throttle":trim[5]}


func _baseline(kt: int, trim: PackedFloat64Array) -> void:
	var f := _init_aircraft(kt)
	var residual := _balance(f, trim)
	var error := 0.0
	for v in residual:
		error = maxf(error, absf(v))
	var demand := _command(f, trim, Vector3.ZERO)
	var bank := f.bank_deg
	print("TRIM %d IAS %.3f CAS %.3f kg %.2f alpha %.5f bank %.5f e %.6f a %.6f r %.6f throttle %.6f rpm %.2f |res|max %.8f" % [
			kt, f.ias_kt, f.cas_kt, f.mass, f.aoa_deg, bank, f.elevator, f.aileron, f.rudder, f.throttle, f.rpm, error])
	_check(error < 0.00003 and f.throttle > 0.0 and f.throttle < 1.0, "trim %d" % kt)
	for i in 15 * HZ:
		f.fuel_l = Flight.TANK_L
		f.step(DT, demand)
	_check(absf(f.ias_kt - kt) < 0.05 and absf(f.position.y - HEIGHT) < 0.1 and absf(f.bank_deg - bank) < 0.1, "drift %d" % kt)


func _record(f: Flight, kt: int, trial: String, polarity: int, tick: int, u: float) -> void:
	if trace:
		trace.store_line("%d,%s,%d,%d,%.5f,%.8f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.6f,%.3f,%.3f,%.7f,%.7f,%.7f" % [
				kt, trial, polarity, tick, u, f.air_local.length(), deg_to_rad(f.aoa_deg), f.omega.x, deg_to_rad(f.pitch_deg),
				deg_to_rad(f.slip_deg), -f.omega.z, -f.omega.y, deg_to_rad(f.bank_deg), f.position.y, f.rpm, f._aero.thrust,
				f.elevator, f.aileron, f.rudder])


func _run(kt: int, trim: PackedFloat64Array, trial: Array) -> void:
	var name_: String = trial[0]
	var axis: int = trial[1]
	var amount: float = trial[2]
	var segment: int = trial[3]
	var ticks: int = HZ * trial[4]
	var plus := _init_aircraft(kt)
	var minus := _init_aircraft(kt)
	_balance(plus, trim)
	_balance(minus, trim)
	_record(plus, kt, name_, 1, 0, 0.)
	_record(minus, kt, name_, -1, 0, 0.)
	var peak := Vector3.ZERO
	var at_peak := 0
	var positive := 0.0
	var safe := true
	for i in ticks:
		var u := Vector3.ZERO
		if i < segment:
			u[axis] = amount
		elif i < 2 * segment and name_ in ["q", "p", "r"]:
			u[axis] = -amount
		plus.fuel_l = Flight.TANK_L
		minus.fuel_l = Flight.TANK_L
		plus.step(DT, _command(plus, trim, u))
		minus.step(DT, _command(minus, trim, -u))
		_record(plus, kt, name_, 1, i + 1, u[axis])
		_record(minus, kt, name_, -1, i + 1, -u[axis])
		var raw := (plus.omega - minus.omega) * (0.5 * 180.0 / PI)
		var rates := Vector3(raw.x, -raw.z, -raw.y)
		if i < segment:
			positive = maxf(positive, rates[axis])
		if absf(rates[axis]) > peak[axis]:
			at_peak = i + 1
		peak = peak.max(rates.abs())
		safe = safe and rates.is_finite() and not (plus.stalled or minus.stalled or plus.crashed or minus.crashed)
	print("PULSE %3d %-4s q,p,r °/s %.4f %.4f %.4f peak %.3fs" % [kt, name_, peak.x, peak.y, peak.z, at_peak * DT])
	_check(safe and positive > 0.2 and peak[axis] < 20.0, "manual response %d %s" % [kt, name_])
