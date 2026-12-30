# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Três condições locais da bancada. Guardar somente escalares e vetores
## de uma lista fechada. Malhas, recursos, caminhos e câmeras ficam de fora.
const Lab := preload("res://sim/tunnel.gd")
const DIRECTORY := "user://ensaios/condicoes"
const SLOTS := 3
const MAGIC := 0x31545653
const VERSION := "bancada/1-pt-sdv/5"
const MAX_BYTES := 16384
const INVALID := "Condição inválida ou de outra versão."
const WRONG_MODEL := "Monte o mesmo arquivo com a escala e os eixos usados ao salvar."
const KIND := ["PT-SDV","Paraquedas","Modelo local","Planador"]
# Cada intervalo estabelece os limites da bancada, inclusive uma
# velocidade vinda da caixa-preta acima do curso do seletor manual.
const FIELDS := {
	"speed":[0.,500.],"incidence":[-PI*.5,PI*.5],"azimuth":[-PI,PI],
	"height":[1.25,1000.],"altitude":[-500.,Lab.Air.LIMIT],
	"gravity":[.5,25.],"pressure":[12000.,180000.],"temperature":[180.,370.],"rho":[.1,3.5],
	"gust":[0.,30.],"period":[.5,20.],"elapsed":[0.,1.e8],
	"elevator":[-1.,1.],"aileron":[-1.,1.],"rudder":[-1.,1.],"flap_angle":[0.,1.571],
	"throttle":[0.,1.],"throttle_r":[0.,1.],"mixture":[0.,1.],
	"bore_diameter":[0.,.500001],"jet_span":[0.,500.],
	"payload_kg":[0.,150.],"fuel_l":[0.,Lab.Flight.TANK_L],
	"mass":[.01,1.e6],"ref_area":[1.e-9,2.e6],"ref_length":[1.e-5,2000.],
	"diameter":[.009999,1000.],"rupture_s":[-1.,1.e8],"flame_s":[-1.,1.e8],"extinguished_s":[-1.,1.e8],
	"bore_center":TYPE_VECTOR3,"payload_arm":TYPE_VECTOR3,"cg":TYPE_VECTOR3,
	"ignition":TYPE_BOOL,"ignition_r":TYPE_BOOL,"valve":TYPE_BOOL,"pump":TYPE_BOOL,"interlock":TYPE_BOOL,
	"gas_mode":TYPE_INT,"drive":TYPE_INT,"motor_origin_s":[-1.,1.e8],"carried_line":TYPE_BOOL,
	"motor_faults":TYPE_INT,"prop_damage":[0.,1.]}
const ENGINE := {
	"rpm":[0.,4200.1],"power":[0.,1.],"fuel_flow_lph":[0.,150.],
	"engine_running":TYPE_BOOL,"battery":[0.,1.],"volts":[0.,30.],
	"prop_angle":[0.,TAU],"fire":[0.,1.],"line_flow_lps":[0.,.006501],
	"film_kg":[0.,.02],"exhaust_k":[100.,2000.],"ignition_s":[0.,.14],
	"_starter_s":[0.,1.e8],"_power_rate":[-.4,.4],"_start_air_s":[0.,1.35],
	"throttle":[0.,1.],"mixture":[0.,1.],"ignition":TYPE_BOOL,"pump":TYPE_BOOL,"fuel":TYPE_BOOL}
const ROTOR := {"rating":[60000.,180000.],"diameter":[1.68,2.12],"inertia":[.6,3.]}
const JET := {"axis":TYPE_VECTOR3,"offset":TYPE_VECTOR3,"area_m2":[.003,.018],
	"pressure_ratio":[1.8,10.],"turbine_limit_k":[960.,1520.],"response_s":[.35,5.],
	"spool":[0.,1.],"fuel_valve":[0.,1.]}


static func _fields(obj: Object, schema: Dictionary) -> Dictionary:
	var result := {}
	for k in schema: result[k] = obj.get(k)
	return result


static func _apply(obj: Object, schema: Dictionary, saved: Dictionary) -> void:
	for k in schema: obj.set(k,saved[k])


static func _number(v: Variant, low: float, high: float) -> bool:
	return v is float and is_finite(v) and v>=low-1.e-10 and v<=high+1.e-10


static func _valid_fields(row: Variant, schema: Dictionary) -> bool:
	if not row is Dictionary or row.size()!=schema.size(): return false
	for key in schema:
		var value: Variant = row.get(key)
		var rule: Variant = schema[key]
		if rule is Array:
			if not _number(value,rule[0],rule[1]): return false
		elif typeof(value)!=rule: return false
		elif rule==TYPE_VECTOR3 and not value.is_finite(): return false
	return true


static func capture(b: Lab, kind := 0, setup_id := 0, name_ := "") -> Dictionary:
	if kind<0 or kind>=KIND.size() or (kind==0)!=(b.generic==null): return {}
	var title := str(KIND[kind])
	if kind==2 and not name_.is_empty(): title = name_.get_file().left(40)
	var state := {"version":VERSION,"kind":kind,"name":title,
		"date":Time.get_datetime_string_from_system(false,true),"id":setup_id if kind==2 else 0,
		"values":_fields(b,FIELDS),"motor":_fields(b.f,ENGINE),"rotor":_fields(b.f.rotor,ROTOR),
		"damage":float(b.f.damage.engine),"jets":[]}
	for jet in b.jets: state.jets.append(_fields(jet,JET))
	return state


static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=10 or not data.get("version") is String or data.version!=VERSION: return false
	if not data.get("kind") is int or data.kind<0 or data.kind>=KIND.size() or not data.get("id") is int: return false
	if not data.get("date") is String or data.date.length()!=19 or not data.get("name") is String: return false
	if data.name.is_empty() or data.name.length()>40 or data.name!=data.name.get_file(): return false
	if "\n" in data.name or "\r" in data.name or "\n" in data.date or "\r" in data.date: return false
	if not _valid_fields(data.get("values"),FIELDS) or not _valid_fields(data.get("motor"),ENGINE): return false
	if not _valid_fields(data.get("rotor"),ROTOR) or not _number(data.get("damage"),0.,1.): return false
	var b: Dictionary = data.values
	if b.gas_mode<Lab.ISA or b.gas_mode>Lab.PR or b.drive<Lab.PISTON or b.drive>Lab.BARE: return false
	var count: int = b.drive if b.drive in [Lab.SINGLE_JET,Lab.TWIN_JET] else 0
	if not data.get("jets") is Array or data.jets.size()!=count: return false
	for jet in data.jets:
		if not _valid_fields(jet,JET) or absf(jet.axis.length_squared()-1.)>1.e-5: return false
		if absf(jet.axis.y)>.343 or jet.axis.z>-.81 or jet.offset.length()>2.*b.diameter: return false
	if data.kind!=0 and (b.bore_diameter!=0. or b.drive==Lab.PISTON): return false
	if b.motor_faults<0 or b.motor_faults>=(1<<Lab.MOTOR_FAULTS.size()): return false
	if b.motor_origin_s<0. and (b.motor_origin_s!=-1. or b.carried_line or b.motor_faults!=0 or b.prop_damage>0.): return false
	if b.motor_origin_s>=0. and b.drive!=Lab.PISTON: return false
	if b.carried_line and b.rupture_s!=0.: return false
	if data.motor.fire>0. and b.flame_s<0.: return false
	if b.rupture_s>b.elapsed or b.flame_s>b.elapsed or b.extinguished_s>b.elapsed: return false
	if b.rupture_s<0. and (b.interlock or data.motor.fire>0. or data.motor.line_flow_lps>0.): return false
	if b.rupture_s>=0. and b.drive!=Lab.PISTON: return false
	if b.flame_s>=0. and (b.rupture_s<0. or b.flame_s<b.rupture_s): return false
	if b.extinguished_s>=0. and (b.flame_s<0. or b.extinguished_s<b.flame_s): return false
	if b.payload_arm.abs()!=b.payload_arm.abs().min(Vector3(.6,.6,1.7)): return false
	if b.cg.length()>2.*b.diameter or b.jet_span>b.diameter: return false
	if b.ref_area>2.01*b.diameter*b.diameter or b.ref_length>2.01*b.diameter: return false
	var delta: Vector3 = (b.bore_center-Lab.Bore.CENTER).abs()
	var limit: Vector3 = Lab.Bore.TOLERANCE+Vector3.ONE*.00001
	if delta!=delta.min(limit): return false
	if b.bore_diameter>0. and (b.bore_diameter<2.*Lab.Bore.MIN_RADIUS or b.bore_diameter>2.*Lab.Bore.radius_limit(b.bore_center)+1.e-6): return false
	if data.kind==0 and (b.diameter!=Lab.Aero.SPAN or b.flap_angle>deg_to_rad(30.01)): return false
	return true


## A malha e as articulações compatíveis precisam estar montadas antes.
## Os estados térmicos e de rotação são aplicados depois de qualquer ação
## que leve os eixos ao equilíbrio. O primeiro avanço é do jogador.
static func restore(b: Lab, data: Dictionary, kind := 0, setup_id := 0) -> String:
	if not valid(data): return INVALID
	if data.kind!=kind or (kind==0)!=(b.generic==null) or (kind==2 and data.id!=setup_id):
		return WRONG_MODEL
	var saved: Dictionary = data.values
	if b.diameter!=saved.diameter: return WRONG_MODEL
	_apply(b,FIELDS,saved)
	b.f.rotor.configure(data.rotor.rating,data.rotor.diameter,data.rotor.inertia)
	b._configure_mount()
	b.set_hole(saved.bore_diameter)
	b.set_drive(saved.drive)
	for i in data.jets.size(): _apply(b.jets[i],JET,data.jets[i])
	for k in ["interlock","rupture_s","flame_s","extinguished_s"]: b.set(k,saved[k])
	_apply(b.f,ENGINE,data.motor)
	b.f.damage.engine = data.damage
	b.f.failures.clear()
	for k in ["motor_origin_s","carried_line","prop_damage","motor_faults"]: b.set(k,saved[k])
	b.f.time_s = maxf(0.,b.motor_origin_s)+b.elapsed
	if b.rupture_s>=0.:
		b.f.line_source = &"flight" if b.carried_line else &"bench"
		b.f.failures[&"fuel_line"] = true
	if b.f.fire>0.: b.f.failures[&"fire"] = true
	b.f.events.clear()
	b.evaluate()
	return ""


static func path_for(folder: String, index: int) -> String:
	return folder.path_join("condicao_%02d.svt" % (index+1))


static func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()<=8 or file.get_length()>MAX_BYTES+8 or file.get_32()!=MAGIC: return {}
	var checksum := file.get_32()
	var bytes := file.get_buffer(file.get_length()-8)
	if hash(bytes)!=checksum: return {}
	var data: Variant = bytes_to_var(bytes)
	return data if valid(data) else {}


static func load_slot(folder: String, index: int) -> Dictionary:
	if index<0 or index>=SLOTS: return {}
	return _read(path_for(folder,index))


static func info(folder: String, index: int) -> Dictionary:
	if index<0 or index>=SLOTS or not FileAccess.file_exists(path_for(folder,index)): return {}
	var data := load_slot(folder,index)
	if data.is_empty(): return {"error":INVALID,"label":"","model":"","date":"","external":false}
	var row: Dictionary = data.values
	var drive := ["Hélice","1 turbojato","2 turbojatos","Sem motor"][row.drive] as String
	var label := "%.1f m/s  ·  Fluxo vertical %+.1f°  ·  Origem %+.1f°\n%s" % [
		row.speed,rad_to_deg(row.incidence),rad_to_deg(row.azimuth),drive]
	if row.bore_diameter>0.: label += "  ·  Furo de %.1f cm" % (100.*row.bore_diameter)
	if data.motor.fire>0.:
		label += "  ·  Fogo" if data.motor.ignition_s>=Lab.Flight.EngineBay.IGNITION_S else "  ·  Fumaça"
	elif data.motor.line_flow_lps>0.: label += "  ·  Vazamento"
	elif row.motor_faults or row.prop_damage>0. or data.damage>0.: label += "  ·  Avaria"
	label = label.replace(".",",")
	return {"model":data.name,"label":label,"date":data.date,"error":"","external":data.kind==2}


static func save(folder: String, index: int, data: Dictionary) -> String:
	if index<0 or index>=SLOTS or not valid(data): return "Confira as condições antes de salvar."
	var raw := var_to_bytes(data)
	if raw.is_empty() or raw.size()>MAX_BYTES: return INVALID
	var dir := ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return "Não foi possível criar a pasta de condições."
	var path := path_for(dir,index)
	var tmp := path+".%d-%d.tmp" % [OS.get_process_id(),Time.get_ticks_usec()]
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if not file: return "Não foi possível gravar a condição."
	file.store_32(MAGIC)
	file.store_32(hash(raw))
	file.store_buffer(raw)
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	if not ok or _read(tmp)!=data or DirAccess.rename_absolute(tmp,path)!=OK:
		DirAccess.remove_absolute(tmp)
		return "Falha na gravação. A condição anterior foi preservada."
	return ""
