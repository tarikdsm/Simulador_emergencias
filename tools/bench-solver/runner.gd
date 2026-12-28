# SPDX-License-Identifier: GPL-3.0-only
extends Node
## Dois modelos no mesmo processo. A prova de estado precede qualquer cronometragem.

const A := preload("res://base/flight.gd")
const B := preload("res://candidate/flight.gd")
const Cases := preload("res://cases.gd")
const Samples := preload("res://bench/samples.gd")
const DT := Cases.DT

var models := [A.new(Cases.Env.new()), B.new(Cases.Env.new())]
var report := {
	"failures": 0, "steps": 0, "events": 0, "fields": 0, "omitted": [], "conversions": 0,
	"max_delta": {"position_m": 0.0, "velocity_m_s": 0.0, "omega_rad_s": 0.0,
			"basis": 0.0, "flex": 0.0, "speed_kt": 0.0},
	"pairs": [],
}


# Cada reset recria as duas asas e as pernas. Religar as referências antes da
# comparação. Coeficientes e estados ficam em objetos distintos entre A e B.
class State:
	var objects: Array
	var keys: Array[Array] = []
	var extra_keys: Array = []

	func _init(f) -> void:
		objects = [f, f._contacts, f._contacts._hydro, f._aero, f._frame, f._frame._op, f._structure]
		for span in [f._structure.left, f._structure.right]:
			objects.append_array([span, span.axial, span.vertical, span.chord, span.twist])
		objects.append_array(f._structure.legs)
		for obj in objects:
			var fields := []
			for item in obj.get_script().get_script_property_list():
				if not (item.usage & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
				if item.name == &"legs" or typeof(obj.get(item.name)) == TYPE_OBJECT: continue
				fields.append(StringName(item.name))
			keys.append(fields)

	func common(other: State, omitted: Array) -> int:
		var count := 0
		for i in objects.size():
			var shared := []
			for key in keys[i]:
				if other.keys[i].has(key):
					shared.append(key)
				else:
					_note(omitted, "A", i, key)
			for key in other.keys[i]:
				if not keys[i].has(key): _note(omitted, "B", i, key)
			keys[i] = shared
			other.keys[i] = shared
			count += shared.size()
		# Descobrir campos de telemetria no formato do evento de cada revisão.
		# As partes, os danos e a quantidade de eventos nunca são filtrados.
		var a: Dictionary = objects[0]._event(&"test", &"test", Vector3.ZERO, 0.0, &"test")
		var b: Dictionary = other.objects[0]._event(&"test", &"test", Vector3.ZERO, 0.0, &"test")
		for key in a:
			if not b.has(key):
				extra_keys.append(key)
				_note(omitted, "A.event", 0, key)
		for key in b:
			if not a.has(key):
				other.extra_keys.append(key)
				_note(omitted, "B.event", 0, key)
		return count

	func _note(omitted: Array, side: String, i: int, key: StringName) -> void:
		var label := "%s[%d].%s" % [side, i, key]
		if not omitted.has(label): omitted.append(label)

	func _value(i: int, key: StringName) -> Variant:
		var data: Variant = objects[i].get(key)
		if i != 0 or extra_keys.is_empty() or (key != &"events" and key != &"_pending"): return data
		var events: Array = data.duplicate(true)
		for event in events:
			for field in extra_keys: event.erase(field)
		return events

	func capture() -> PackedByteArray:
		var values := []
		for i in objects.size():
			for key in keys[i]: values.append(_value(i, key))
		return var_to_bytes(values)

	func first_difference(other: State) -> String:
		for i in objects.size():
			for key in keys[i]:
				if var_to_bytes(_value(i, key)) != var_to_bytes(other._value(i, key)):
					return "[%d].%s" % [i, key]
		return "estado"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--test" not in args or DisplayServer.get_name() != "headless" or not OS.has_feature("release"):
		get_tree().quit(2)
		return
	var options := {"pairs": 12, "cycles": 4, "block": 60, "fuzz": 96}
	for arg in args:
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() == 2 and options.has(parts[0]):
			options[parts[0]] = int(parts[1])
	report.merge({"cpu": OS.get_processor_name(), "release": true, "options": options,
			"godot": Engine.get_version_info().string})
	_tables()
	for route in Cases.STEPS: _verify(route)
	for i in int(options.fuzz): _verify("accident", i)
	if not report.failures:
		# Não manter o relevo do último acidente na bateria de tempo.
		for f in models: f.env = Cases.Env.new()
		for route in Cases.STEPS:
			_measure(route, -1, 1, options.block)
			var repeat := int(720 * options.cycles / Cases.STEPS[route])
			for pair in int(options.pairs): _measure(route, pair, repeat, options.block)
	var file := FileAccess.open(OS.get_executable_path().get_base_dir().path_join("result.json"), FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(report, "\t") + "\n"):
		printerr("Falha ao gravar o relatório")
		get_tree().quit(2)
		return
	file.close()
	print("SOLVER steps=", report.steps, " fields=", report.fields, " failures=", report.failures)
	get_tree().quit(1 if report.failures else 0)


func _fail(text: String) -> void:
	if report.failures < 6: printerr(text)
	report.failures += 1


func _tables() -> void:
	var delta: Dictionary = report.max_delta
	for flap in [0.0, 0.25, 5.0, 9.999, 10.0, 10.001, 15.0, 20.0, 25.0, 30.0]:
		for i in range(-100, 24001):
			var kt := i * 0.01
			var x := A.Aero.calibrated(kt, flap)
			var y := A.Aero.indicated(kt, flap)
			var a := B.Aero.calibrated(kt, flap)
			var b := B.Aero.indicated(kt, flap)
			delta.speed_kt = maxf(delta.speed_kt, maxf(absf(a - x), absf(b - y)))
			if var_to_bytes([x, y]) != var_to_bytes([a, b]):
				_fail("Conversão divergente com %.2f kt e flape %.3f" % [kt, flap])
			report.conversions += 2


func _verify(route: String, id := -1) -> void:
	var controls := []
	for f in models:
		controls.append(Cases.prepare(f, route) if id < 0 else Cases.accident(f, id))
	var a = models[0]
	var b = models[1]
	var before := State.new(a)
	var after := State.new(b)
	report.fields = before.common(after, report.omitted)
	var d: Dictionary = report.max_delta
	var steps: int = Cases.STEPS[route] if id < 0 else 150
	for tick in range(steps + 1):
		if tick:
			a.step(DT, controls[0])
			b.step(DT, controls[1])
			report.steps += 1
			report.events += a.events.size()
		d.position_m = maxf(d.position_m, a.position.distance_to(b.position))
		d.velocity_m_s = maxf(d.velocity_m_s, a.velocity.distance_to(b.velocity))
		d.omega_rad_s = maxf(d.omega_rad_s, a.omega.distance_to(b.omega))
		for i in 3: d.basis = maxf(d.basis, a.basis[i].distance_to(b.basis[i]))
		for side in [&"wing_l", &"wing_r"]:
			for i in 5: d.flex = maxf(d.flex, a.flex[side][i].distance_to(b.flex[side][i]))
		if before.capture() != after.capture():
			_fail("%s %d passo %d, campo %s" % [route, id, tick, before.first_difference(after)])
	if id < 0 and (not Cases.valid(a, route) or not Cases.valid(b, route)):
		_fail("Trajetória inválida em " + route)


func _measure(route: String, pair: int, repeat: int, block: int) -> void:
	var steps: int = Cases.STEPS[route]
	var samples := [PackedFloat64Array(), PackedFloat64Array()]
	for series in samples: series.resize(repeat * steps)
	var order := [0, 1] if pair % 2 == 0 else [1, 0]
	var commands := [{}, {}]
	for trial in repeat:
		for k in order: commands[k] = Cases.prepare(models[k], route)
		for start in range(0, steps, block):
			order.reverse()
			for k in order:
				var f = models[k]
				var command: Dictionary = commands[k]
				var series: PackedFloat64Array = samples[k]
				var index := trial * steps + start
				for i in range(start, mini(steps, start + block)):
					var t := Time.get_ticks_usec()
					f.step(DT, command)
					series[index] = Time.get_ticks_usec() - t
					index += 1
		for f in models:
			if not Cases.valid(f, route): _fail("Trajetória inválida em " + route)
	if pair >= 0:
		report.pairs.append({"route": route, "pair": pair, "a": Samples.stats(samples[0]),
				"b": Samples.stats(samples[1])})
