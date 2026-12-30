# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Balança de um modelo com superfícies declaradas em sdv_aero.
## As malhas dão o contorno de escoamento. Aqui só entram números,
## eixos e cursos de dobradiças. Os painéis não somam uma segunda força.
const Span := preload("res://sim/span_loading.gd")
const KINDS := ["wing","tail","fin"]
var error := ""
var mass := 0.
var cg := Vector3.ZERO
var area := 0.
var chord := 0.
var surfaces: Array[Span] = []
var force := Vector3.ZERO
var moment := Vector3.ZERO
var points: Array[Dictionary] = []
var _orientation := Basis.IDENTITY
var _drag_area := Vector3.ZERO
var _unit: Array[Dictionary] = []
var _incoming := Vector3.ZERO
var _controls := Vector4.ZERO
var _q := -1.
var _wing_unit: Span.Stations
var _wing: Span.Stations
var _wing_dirty := false


static func _number(x: Variant, lo: float, hi: float) -> bool:
	return (x is float or x is int) and is_finite(x) and lo<=x and x<=hi


static func _list(a: Variant, size: int, lo: float, hi: float) -> bool:
	if not a is Array or a.size()!=size: return false
	for value in a:
		if not _number(value,lo,hi): return false
	return true


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])


func setup(spec: Dictionary, meters: float, orientation: Basis, hinges: Array[Dictionary],
		diameter: float, offset := Vector3.ZERO) -> bool:
	error = "Confira a versão, a massa e as medidas de sdv_aero."
	if not _number(spec.get("version"),1.,1.) or not _number(spec.get("mass_kg"),.01,1.e6): return false
	if not _number(meters,1.e-12,1.e6) or not _number(diameter,.01,1.e5): return false
	if not offset.is_finite() or not orientation.is_finite() or absf(orientation.determinant()-1.)>.0001: return false
	if not (orientation.transposed()*orientation).is_equal_approx(Basis.IDENTITY): return false
	var local_offset := orientation.transposed()*offset
	var unit := diameter/meters
	if not _list(spec.get("cg"),3,-unit*.5,unit*.5) or not _list(spec.get("body_cd_area"),3,0.,unit*unit): return false
	if not spec.get("surfaces") is Array or spec.surfaces.is_empty() or spec.surfaces.size()>3: return false
	var assembled: Array[Span] = []
	var kinds := []
	var channels := []
	for source in spec.surfaces:
		error = "Confira a geometria e o perfil da superfície %d de sdv_aero." % (assembled.size()+1)
		if not source is Dictionary or not source.get("kind") is String: return false
		var foil := Span.new()
		foil.kind = KINDS.find(source.kind)
		if foil.kind<0 or foil.kind in kinds or (kinds.is_empty() and foil.kind!=0): return false
		kinds.append(foil.kind)
		if not _list(source.get("root"),3,-unit,unit) or not _number(source.get("span"),.005*unit,2.*unit): return false
		if not _list(source.get("chords"),2,.001*unit,unit) or not _list(source.get("alpha0_deg"),2,-30.,30.): return false
		for key in ["sweep_deg","dihedral_deg"]:
			if not _number(source.get(key),-30.,30.): return false
		if foil.kind==2 and source.dihedral_deg!=0.: return false
		if not _number(source.get("cd0"),0.,.3) or not _number(source.get("cm0"),-.4,.4): return false
		if not _number(source.get("lift_slope"),2.,8.) or not _number(source.get("cl_max"),.3,2.5): return false
		foil.root = meters*_v3(source.root)+local_offset
		foil.span = meters*source.span
		foil.chords = meters*Vector2(source.chords[0],source.chords[1])
		foil.sweep = deg_to_rad(source.sweep_deg)
		foil.dihedral = deg_to_rad(source.dihedral_deg)
		foil.alpha0 = Vector2(deg_to_rad(source.alpha0_deg[0]),deg_to_rad(source.alpha0_deg[1]))
		foil.cd0 = source.cd0
		foil.cm0 = source.cm0
		foil.lift_slope = source.lift_slope
		foil.cl_max = source.cl_max
		if not foil.prepare() or foil.aspect<.4 or foil.aspect>65.: return false
		error = "Confira as dobradiças e os comandos de sdv_aero na superfície %d." % (assembled.size()+1)
		var bands: Variant = source.get("controls",[])
		if not bands is Array or bands.size()>4: return false
		for band in bands:
			if not band is Dictionary or not _bind(foil,band,orientation,hinges): return false
			if band.channel in channels: return false
			channels.append(band.channel)
		assembled.append(foil)
	for hinge in hinges:
		if hinge.channel not in channels: return false
	mass = spec.mass_kg
	_orientation = orientation
	cg = orientation * (meters * _v3(spec.cg))+offset
	_drag_area = meters*meters*_v3(spec.body_cd_area)
	surfaces = assembled
	area = surfaces[0].area
	chord = surfaces[0].mean_chord
	_unit.clear()
	_wing_unit = Span.Stations.new()
	_q = -1.
	error = ""
	return true


static func _bind(foil: Span, band: Dictionary, orientation: Basis, hinges: Array[Dictionary]) -> bool:
	if not _list(band.get("span"),2,0.,1.) or band.span[0]>=band.span[1]: return false
	if not _number(band.get("effectiveness"),0.,1.) or not band.get("channel") is String: return false
	var channel := Span.CHANNELS.find(band.channel)
	if channel<0: return false
	var pair: Array[Dictionary] = []
	for hinge in hinges:
		if hinge.channel==band.channel: pair.append(hinge)
	if pair.is_empty() or pair.size()>(1 if foil.kind==2 else 2): return false
	var spec := {"first":band.span[0],"last":band.span[1],"channel":channel,
		"limits":[Vector2.ZERO,Vector2.ZERO],"gain":Vector2.ZERO}
	var local := orientation.transposed()
	var occupied := [false,false]
	for hinge in pair:
		var axis: Vector3 = local*hinge.axis
		var projection := axis.y if foil.kind==2 else axis.x
		if absf(projection)<.7: return false
		var position: Vector3 = local*hinge.point-foil.root
		# Uma dobradiça central aciona a envergadura toda. Na deriva,
		# replicar o comando na imagem refletida da linha sustentadora.
		var center := foil.kind==2 or absf(position.x)<=.00001*foil.span
		if center and pair.size()!=1: return false
		var side := 0 if center else int(position.x>0.)
		if occupied[side]: return false
		occupied[side] = true
		spec.limits[side] = hinge.travel
		spec.gain[side] = signf(projection)*band.effectiveness
		if center:
			spec.limits[1] = spec.limits[0]
			spec.gain.y = spec.gain.x
	foil.add_control(spec)
	return true


func probe_copy() -> RefCounted:
	var probe: RefCounted = get_script().new()
	probe.mass = mass
	probe.cg = cg
	probe.area = area
	probe.chord = chord
	probe._orientation = _orientation
	probe._drag_area = _drag_area
	probe.surfaces.assign(surfaces)
	return probe


func _coefficients(direction: Vector3, commands: Vector4) -> void:
	_unit.clear()
	_controls = commands
	_incoming = direction
	var wind := _orientation.transposed()*direction
	var wash := 0.
	for foil in surfaces:
		var load := foil.loads(wind,wash if foil.kind==1 else 0.,commands,_unit,
			_wing_unit if foil.kind==0 else null)
		if foil.kind==0:
			# Incidência induzida de esteira distante, aplicada só à cauda.
			wash = clampf(2.*load/(PI*foil.aspect*foil.area),-.22,.22)*smoothstep(0.,.8,wind.z)
	var body := _drag_area*wind*wind.abs()
	var pivot := _orientation.transposed()*cg
	_unit.append({"arm":pivot,"force":body,"moment":pivot.cross(body),"id":&"body","label":"Corpo"})
	for point in _unit:
		for k in ["arm","force","moment","a","b"]:
			if point.has(k): point[k] = _orientation*point[k]
		point.couple = point.moment-point.arm.cross(point.force)


func evaluate(wind: Vector3, rho: float, commands: Vector4) -> void:
	var q := .5*rho*wind.length_squared()
	if rho<0. or not is_finite(q) or not commands.is_finite():
		points.clear()
		force = Vector3.ZERO
		moment = Vector3.ZERO
		_q = -1.
		return
	commands = commands.clamp(Vector4(-1.,-1.,-1.,0.),Vector4(1.,1.,1.,PI*.5))
	var direction := wind.normalized()
	if _unit.is_empty() or direction!=_incoming or commands!=_controls:
		_coefficients(direction,commands)
	elif q==_q:
		return
	_q = q
	_wing_dirty = true
	points.clear()
	force = Vector3.ZERO
	moment = Vector3.ZERO
	for item in _unit:
		var point := item.duplicate()
		point.force *= q
		point.moment *= q
		point.couple *= q
		if item.has("normal_load"): point.normal_load *= q
		points.append(point)
		force += point.force
		moment += point.moment


## Leitura em eixos do túnel. Forças em N e momentos sobre a origem,
## incluindo o momento de perfil. As cópias para polar dispensam o registro.
func wing_stations() -> Span.Stations:
	if _q<0. or not _wing_unit: return null
	if not _wing: _wing = Span.Stations.new()
	if _wing_dirty:
		for i in Span.N:
			_wing.arms[i] = _orientation*_wing_unit.arms[i]
			_wing.forces[i] = (_orientation*_wing_unit.forces[i])*_q
			_wing.moments[i] = (_orientation*_wing_unit.moments[i])*_q
		_wing_dirty = false
	return _wing
