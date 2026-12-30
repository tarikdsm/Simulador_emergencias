extends RefCounted
## Private, in-memory snapshots for this flight. No scene nodes, user files or object
## deserialization. A row contains the fields of one fixed simulation object.
const Sortie = preload("res://play/sortie.gd")
var _objects: Array[Object] = []
var _fields: Array[Array] = []
var _session: Sortie
var _readers: Array[Callable] = []


func attach(s: Sortie) -> void:
	_session = s
	_objects.clear()
	_fields.clear()
	_readers.clear()
	# The command stream only changes the following session fields. Scenario
	# definitions, geography, controller settings and the profile remain live.
	_add(s,[&"elapsed",&"air_time",&"scheduled",&"maximum_agl",&"distance_m",&"events",
			&"final_state",&"detail",&"stopped",&"flown",&"first_event",&"planned_fired",&"boundary"])
	_add(s.env,[&"clock",&"weather",&"wind_offset",&"seed_phase",&"daylight"])
	_add(s.rng,[&"state"])
	_add(s.cases,[&"next_event",&"supply_off",&"limit",&"restricted"])
	_add_model(s.f)
	_add_model(s.f._aero)
	_add_model(s.f._contacts)
	_add_model(s.f._frame)
	_add_model(s.meteor)
	_add_model(s.env.hazards)
	var frame = s.f._structure
	_add(frame,[&"reach"])
	for span in [frame.left,frame.right]:
		_add_model(span)
		for axis in [span.axial,span.vertical,span.chord,span.twist]:
			_add_model(axis)
	for leg in frame.legs:
		_add_model(leg)
	_add_model(s.f.occupant)


func _add(obj: Object,keys: Array) -> void:
	_objects.append(obj)
	_fields.append(keys)
	_readers.append(obj.get)


func _add_model(obj: Object) -> void:
	var fields := []
	for entry in obj.get_script().get_script_property_list():
		if not (entry.usage & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
		# Um instrumento opcional também é uma referência quando está nulo.
		if entry.type==TYPE_OBJECT or typeof(obj.get(entry.name))==TYPE_OBJECT: continue
		fields.append(StringName(entry.name))
	_add(obj,fields)


# Read each row in _fields order. Snapshot the complete value tree once.
# Godot 4.8 also copies packed arrays nested in typed dictionaries here.
func capture() -> Array:
	var state := []
	for i in _objects.size():
		state.append(_fields[i].map(_readers[i]))
	return state.duplicate(true)


func restore(state: Array) -> void:
	# An editable model must never alias a saved checkpoint.
	var current := state.duplicate(true)
	for i in _objects.size():
		var obj := _objects[i]
		var row: Array = current[i]
		var keys: Array = _fields[i]
		for j in keys.size():
			obj.set(keys[j],row[j])
	# Swept contacts refer to each mutable station array by identity.
	var frame = _session.f._structure
	frame.previous[frame.left.id] = frame.left.previous
	frame.previous[frame.right.id] = frame.right.previous
	for leg in frame.legs:
		frame.previous[leg.id] = leg.previous
