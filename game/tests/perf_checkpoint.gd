# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Verify the complete recorder state. --profile adds paired CPU samples in µs.

const Archive := preload("res://play/archive.gd")
const Checkpoint := preload("res://play/checkpoint.gd")
const Pilot := preload("res://play/pilot.gd")
const Recorder := preload("res://play/recorder.gd")
const Sortie := preload("res://play/sortie.gd")
const Samples := preload("res://bench/samples.gd")
const ROUTES := {"normal": 360, "meteor": 720, "hail": 1320, "broken": 690}
const PAIRS := 12
const COUNT := 160
var failures := 0
var verified := 0
var packed := 0
var negative_controls := 0
var profile := false
var session := Sortie.new(Sortie.Region.new())
var pilot := Pilot.new()
var candidate := Checkpoint.new()
var prior := Legacy.new()


# Preserve the ad9ac33 scalar loops as a reference with today's field list.
class Legacy extends "res://play/checkpoint.gd":
	func _legacy_copy(value: Variant) -> Variant:
		match typeof(value):
			TYPE_ARRAY: return value.duplicate(true)
			TYPE_DICTIONARY:
				var data: Dictionary = value.duplicate(true)
				if typeof(data.get(&"wing_l")) == TYPE_PACKED_VECTOR4_ARRAY \
						or typeof(data.get(&"fuselage")) == TYPE_PACKED_VECTOR4_ARRAY:
					for part in data: data[part] = data[part].duplicate()
				return data
			TYPE_PACKED_VECTOR4_ARRAY: return value.duplicate()
			_: return value


	func capture() -> Array:
		var state := []
		for i in _objects.size():
			var obj := _objects[i]
			var row := []
			for key in _fields[i]:
				row.append(_legacy_copy(obj.get(key)))
			state.append(row)
		return state


	func restore(state: Array) -> void:
		for i in _objects.size():
			var obj := _objects[i]
			var row: Array = state[i]
			var keys: Array = _fields[i]
			for j in keys.size():
				obj.set(keys[j],_legacy_copy(row[j]))
		# Swept contacts refer to each mutable station array by identity.
		var frame = _session.f._structure
		frame.previous[frame.left.id] = frame.left.previous
		frame.previous[frame.right.id] = frame.right.previous
		for leg in frame.legs:
			frame.previous[leg.id] = leg.previous


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or "--test" not in args:
		quit(2)
		return
	profile = "--profile" in args
	session.cases.write_enabled = false
	for route in ROUTES:
		_run(route)
		if failures: break
	print("CHECKPOINT states=%d archives=%d controls=%d failures=%d" % [verified, packed, negative_controls, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		if failures < 8: printerr("FAIL ", label)
		failures += 1


func _run(route: String) -> void:
	session.begin(Sortie.HAIL if route == "hail" else Sortie.METEOR)
	pilot.reset(session.f)
	var original := Recorder.new()
	var updated := Recorder.new()
	original._frame = prior
	updated._frame = candidate
	for box in [original, updated]: box.begin(session, pilot.command)
	_check(var_to_bytes(prior._fields) == var_to_bytes(candidate._fields), "layout")
	var f := session.f
	for tick in range(ROUTES[route] + 1):
		if tick:
			if route == "broken" and tick == 660:
				f.strike(&"wing_l", f.position, 1., &"tree")
				f.strike(&"engine", f.position, 1., &"tree")
			session.step(Recorder.DT, pilot.command)
			original.record(pilot.command)
			updated.record(pilot.command)
		if var_to_bytes(prior.capture()) != var_to_bytes(candidate.capture()):
			_check(false, "%s capture at tick %d" % [route, tick])
			return
		verified += 1
		if route == "meteor" and session.meteor.collision_s >= 0.: break
	match route:
		"normal": _check(f.perforation.w == 0. and not f.crashed, "intact aircraft")
		"meteor": _check(f.perforation.w > 0.24, "perforation")
		"hail": _check(not session.env.hazards.hail_glass.is_empty(), "glass marks")
		"broken": _check(f.fragments.size() >= 2, "detached bodies")
	var bytes := Archive._pack(original)
	_check(bytes == Archive._pack(updated), route + " archive bytes")
	_check(Archive._valid(bytes_to_var(bytes), session), route + " archive layout")
	packed += 1
	_isolation(route)
	_check(bytes == Archive._pack(updated), route + " saved history")
	if profile and not failures:
		for restoring in [false, true]: _measure(route, restoring)


# Deliberately retain aliases as negative controls. An unguarded capture or
# restore must lose its byte-for-byte equality when the live model is edited.
func _shallow() -> Array:
	var rows := []
	for i in candidate._objects.size():
		var row := []
		for key in candidate._fields[i]: row.append(candidate._objects[i].get(key))
		rows.append(row)
	return rows


func _mutate(value: Variant) -> void:
	match typeof(value):
		TYPE_PACKED_VECTOR4_ARRAY: value.append(Vector4.ONE)
		TYPE_PACKED_VECTOR3_ARRAY: value.append(Vector3.ONE)
		TYPE_ARRAY:
			for item in value: _mutate(item)
			if value.is_empty(): value.append({})
			else: value.clear()
		TYPE_DICTIONARY:
			for item in value.values(): _mutate(item)
			if value.is_empty() and not value.is_typed(): value[&"test"] = 1
			else: value.clear()


func _isolation(route: String) -> void:
	var reference := prior.capture()
	var saved := candidate.capture()
	var expected := var_to_bytes(reference)
	for operation in ["capture", "restore"]:
		var alias := _shallow()
		_check(var_to_bytes(alias) == expected, route + " input")
		for row in alias:
			for field in row: _mutate(field)
		_check(var_to_bytes(alias) != expected, route + " negative control")
		negative_controls += 1
		_check(var_to_bytes(saved) == expected, route + " aliases at " + operation)
		candidate.restore(saved)
		_check(var_to_bytes(prior.capture()) == expected, route + " cross restore")
		var structure = session.f._structure
		for span in [structure.left, structure.right] + structure.legs:
			var previous: PackedVector4Array = structure.previous[span.id]
			var n := previous.size()
			previous.append(Vector4.ONE)
			_check(span.previous.size() == n + 1, route + " swept contact")
			previous.resize(n)
	prior.restore(reference)
	_check(var_to_bytes(candidate.capture()) == expected, route + " legacy restore")


func _measure(route: String, restoring: bool) -> void:
	var snapshot := prior.capture()
	var expected := var_to_bytes(snapshot)
	var operation := "restore" if restoring else "capture"
	var models := [prior, candidate]
	var series := [PackedFloat64Array(), PackedFloat64Array()]
	for times in series: times.resize(COUNT)
	for pair in range(-1, PAIRS):
		var order := [0, 1] if pair % 2 == 0 else [1, 0]
		for start in range(0, COUNT, 20):
			order.reverse()
			for k in order:
				var frame: Checkpoint = models[k]
				var times: PackedFloat64Array = series[k]
				if restoring:
					for j in range(start, start + 20):
						var t := Time.get_ticks_usec()
						frame.restore(snapshot)
						times[j] = Time.get_ticks_usec() - t
				else:
					var sample := []
					for j in range(start, start + 20):
						var t := Time.get_ticks_usec()
						sample = frame.capture()
						times[j] = Time.get_ticks_usec() - t
					_check(var_to_bytes(sample) == expected, route + " timed capture")
		_check(var_to_bytes(candidate.capture()) == expected, route + " timed state")
		if pair >= 0:
			print("AB ", JSON.stringify({"route": route + "/" + operation, "cycle": pair,
					"time": {"base": Samples.stats(series[0]), "candidate": Samples.stats(series[1])}}))
