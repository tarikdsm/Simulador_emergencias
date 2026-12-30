# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Casos analíticos de projeção e verificações do adaptador de malhas.
const Model := preload("res://aircraft/lab_model.gd")
const Aero := preload("res://sim/mesh_aero.gd")
const FlowTest := preload("res://tests/lab_model_flow.gd")
const VISITOR := "res://art/plane/visitante.glb"
const DENSITY := 1.225
const Q := 0.5 * DENSITY * 100.0
var checks := 0
var failures := 0
var _flow := FlowTest.new(_check)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		printerr("Use -- --test para executar o ensaio em .cache.")
		quit(2)
		return
	_plates()
	_layers()
	_diagonals()
	_narrow()
	_opening()
	_flow.solids()
	_nodes()
	_canopy()
	_files()
	if "--flow-sweep" in OS.get_cmdline_user_args(): _flow.aircraft(root)
	_flow.report()
	print("LAB_MODEL checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<=12: printerr("FAIL ",label)


func _balance(m: Aero) -> void:
	var f := Vector3.ZERO
	var t := Vector3.ZERO
	var area := 0.0
	for sample in m.points:
		var arm: Vector3 = sample.arm
		var load: Vector3 = sample.force
		f += load
		t += arm.cross(load)+sample.couple
		area += sample.area
		_check(sample.id==&"panel" and sample.label.length()>0 and arm.is_finite() and load.is_finite(),"setor")
	_check(m.points.size()<=20 and m.points.size()>0,"quantidade de setores")
	_check(f.distance_to(m.force)<maxf(.001,1.e-5*m.force.length()),"soma de forças")
	_check(t.distance_to(m.moment)<maxf(.002,1.e-5*m.moment.length()),"soma de momentos")
	_check(absf(area-m.projected_area)<1.e-5,"soma de áreas")


static func _rectangle(left: float, right: float, bottom: float, top: float, z := 0.0) -> PackedVector3Array:
	var a := Vector3(left,bottom,z)
	var b := Vector3(right,bottom,z)
	var c := Vector3(right,top,z)
	var d := Vector3(left,top,z)
	return PackedVector3Array([a,b,c,a,c,d])


func _plates() -> void:
	var m := Aero.new()
	var faces := _rectangle(-1.,1.,-.5,.5)
	_check(m.configure(faces),"placa sem espessura")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	var expected := 156.8
	_check(absf(m.area-2.)<.0001 and absf(m.projected_area-2.)<.0001,"área normal")
	_check(m.force.distance_to(Vector3.BACK*expected)<.001 and m.moment.length()<.001,"pressão e simetria")
	_balance(m)
	var saved := m.force
	m.evaluate(Vector3.BACK*20.,DENSITY)
	_check(m.force.distance_to(saved*4.)<.001,"quadrado da velocidade")
	m.evaluate(Vector3.BACK*10.,DENSITY*.5)
	_check(m.force.distance_to(saved*.5)<.001,"proporcionalidade com densidade")
	m.evaluate(Vector3.FORWARD*10.,DENSITY)
	_check(m.force.distance_to(-saved)<.001,"sinal invertido")
	m.evaluate(Vector3.RIGHT*10.,DENSITY)
	_check(m.force.is_zero_approx() and m.projected_area==0. and m.points.is_empty(),"vista de perfil")
	m.evaluate(Vector3(0.,1.,1.).normalized()*10.,DENSITY)
	_check(absf(m.projected_area-sqrt(2.))<.001,"área da placa inclinada")
	_check(m.force.z>m.force.y and m.force.y>0.,"força normal e cisalhamento")
	for err in [Vector3.ZERO,Vector3.INF]:
		m.evaluate(err,DENSITY)
		_check(m.force==Vector3.ZERO and m.moment==Vector3.ZERO and m.points.is_empty(),"ar parado ou inválido")
	m.evaluate(Vector3.BACK*10.,0.)
	_check(m.force==Vector3.ZERO and m.projected_area==0.,"vácuo")
	var later := _rectangle(-1.,1.,-.5,.5,1.)
	faces.append_array(later)
	_check(m.configure(faces),"placas sobrepostas")
	for d in [Vector3.BACK,Vector3.FORWARD]:
		m.evaluate(d*10.,DENSITY)
		_check(absf(m.force.length()-expected)<.001 and absf(m.projected_area-2.)<.001,"oclusão")
		for sample in m.points:
			_check(absf(sample.arm.z-(0. if d.z>0 else 1.))<.001,"profundidade a montante")
	faces = _rectangle(-.25,1.75,-.5,.5)
	_check(m.configure(faces),"braço excêntrico")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	_check(m.moment.distance_to(Vector3.DOWN*expected*.75)<.003,"momento de guinada")
	var torque := m.moment
	var load := m.force
	_check(m.configure(Transform3D.IDENTITY.scaled(Vector3.ONE*2.)*faces),"escala em metros")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	_check(m.force.distance_to(4.*load)<.001 and m.moment.distance_to(8.*torque)<.001,"escala de força e momento")
	_check(not m.configure(PackedVector3Array([Vector3.ZERO,Vector3.ONE,Vector3.INF])),"coordenada não finita")
	_check(not m.configure(PackedVector3Array([Vector3.ONE,Vector3.UP,Vector3.UP])),"triângulo degenerado")


func _layers() -> void:
	var m := Aero.new()
	var faces := PackedVector3Array()
	for i in 64: faces.append_array(_rectangle(-1.,1.,-.5,.5,float(i)/63.))
	_check(m.configure(faces),"placas em camadas")
	for d in [Vector3.BACK,Vector3.FORWARD]:
		m.evaluate(d*10.,DENSITY)
		_check(absf(m.force.length()-Q*2.*Aero.PRESSURE)<.001 and absf(m.projected_area-2.)<.001,"oclusão em camadas")
		for sample in m.points:
			_check(absf(sample.arm.z-(0. if d.z>0 else 1.))<.001,"camada exposta")
	var other := m.probe_copy()
	var wind := Vector3(1.,.5,-3.).normalized()*10.
	m.evaluate(wind,DENSITY)
	faces.reverse()
	_check(other.configure(faces),"ordem inversa")
	other.evaluate(wind,DENSITY)
	_check(m.force.distance_to(other.force)<.001 and m.moment.distance_to(other.moment)<.001,"independência da ordem")
	var shape := SphereMesh.new()
	shape.radial_segments = 128
	shape.rings = 63
	_check(m.configure(shape.get_faces()) and m.face_count>16000 and m.panel_count<=Aero.MAX_PANELS,"redução da esfera")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	_check(absf(m.projected_area-PI*.25)<.04,"área projetada após redução")
	print("SPHERE faces=%d panels=%d area=%.4f Cd=%.4f" % [m.face_count,m.panel_count,m.projected_area,m.force.z/(Q*PI*.25)])


## Uma linha de suspensão vista de lado tem uma única célula por linha,
## além da ponta mais larga. Conferir os dois sentidos e ambas as diagonais.
func _diagonals() -> void:
	var m := Aero.new()
	var last := Aero.GRID-1
	for mirror in [false,true]:
		for invert in [false,true]:
			var faces := PackedVector3Array([Vector3(last if mirror else 0,0,1),
				Vector3(0 if mirror else last,last,last+1),Vector3(0 if mirror else last,last-1,last+1)])
			if invert: faces.reverse()
			_check(m.configure(faces),"barra diagonal")
			m.projection_bounds = AABB(Vector3(-.5,-.5,-Aero.GRID),Vector3(Aero.GRID,Aero.GRID,2*Aero.GRID))
			m.evaluate(Vector3.BACK*10.,DENSITY)
			var valid := m._owner.count(0)==Aero.GRID+1
			for y in Aero.GRID:
				var slot := y*Aero.GRID+(last-y if mirror else y)
				valid = valid and m._owner[slot]==0 and m._front[slot]==float(y+1)
			var tip := (last-1)*Aero.GRID+(0 if mirror else last)
			_check(valid and m._owner[tip]==0 and m._front[tip]==float(last+1),"cobertura e profundidade da diagonal")


## Moldura de um metro, com barras de 10 mm. Os centros da grade
## uniforme passam todos pelo espaço vazio quando o vento é frontal.
static func _frame(divisions: int) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in divisions:
		var a := float(i)/divisions
		var b := float(i+1)/divisions
		for pos in [-.5,.49]:
			faces.append_array(_rectangle(a-.5,b-.5,pos,pos+.01))
			faces.append_array(_rectangle(pos,pos+.01,.98*a-.49,.98*b-.49))
	return faces


func _narrow() -> void:
	var m := Aero.new()
	var expected := 1.-.98*.98
	for n in [1,800]:
		var frame := _frame(n)
		_check(m.configure(frame) and m.panel_count<=Aero.MAX_PANELS,"barras com %d divisões" % n)
		for direction in [Vector3.BACK,Vector3.FORWARD,Vector3(.6,0,.8)]:
			m.evaluate(direction*10.,DENSITY)
			_check(absf(m.projected_area/(expected*absf(direction.z))-1.)<.02,"projeção de barras")
			_check(m.force.dot(direction)>0. and m.moment.is_finite(),"pressão em barras")
		m.evaluate(Vector3.BACK*10.,DENSITY)
		_probe(m,Vector3.BACK*10.)
		_check(m.flow_offset(Vector3.ZERO)==Vector3.ZERO,"abertura da moldura")
		_check(absf(m.force.z/(Q*Aero.PRESSURE*expected)-1.)<.02,"força frontal na moldura")
	var pair := _frame(1)
	pair.append_array(Transform3D(Basis.IDENTITY,Vector3.BACK*.2)*_frame(1))
	_check(m.configure(pair),"molduras em série")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	_check(absf(m.projected_area-expected)<1.e-5,"moldura posterior oculta")
	var box := BoxMesh.new()
	box.size = Vector3(.02,1.,.9)
	var fins: PackedVector3Array = Transform3D(Basis.IDENTITY,Vector3.LEFT)*box.get_faces()
	fins.append_array(Transform3D(Basis.IDENTITY,Vector3.RIGHT)*box.get_faces())
	_check(m.configure(fins),"duas derivas")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	_check(absf(m.projected_area-.04)<1.e-5,"área das duas derivas")
	# Dois braços retangulares de um quadricóptero. A área geométrica
	# da cruz desconta o quadrado em comum na interseção.
	box.size = Vector3(1.2,.02,.02)
	var cross := box.get_faces()
	box.size = Vector3(.02,1.2,.02)
	cross.append_array(box.get_faces())
	_check(m.configure(cross),"braços do quadricóptero")
	var previous := Vector3.ZERO
	for degree in 91:
		var d := Vector3.BACK.rotated(Vector3.UP,deg_to_rad(degree))
		var projected := .02*(1.2*d.z+.02*d.x) + 1.18*.02*(d.z+d.x)
		m.evaluate(d*10.,DENSITY)
		_check(absf(m.projected_area/projected-1.)<.02 and m.force.dot(d)>0.,"cruz · %d°" % degree)
		if degree>0:
			_check(previous.distance_to(m.force)<.06*previous.length(),"continuidade na cruz · %d°" % degree)
		previous = m.force
	_balance(m)
	_check(not m.configure(_rectangle(-.0025,.0025,-.001,.001)) and "1 cm" in m.error,"escala subcentimétrica")


func _probe(m: Aero, wind: Vector3) -> void:
	var probe := m.probe_copy()
	var saved := m.points.duplicate(true)
	var f := m.force
	var t := m.moment
	_check(probe.bounds==m.bounds and probe.area==m.area and probe.face_count==m.face_count and probe.panel_count==m.panel_count,"geometria da cópia")
	_check(probe.points.is_empty() and probe.force==Vector3.ZERO and probe.moment==Vector3.ZERO,"nova série em repouso")
	probe.evaluate(wind,DENSITY)
	_check(probe.force==f and probe.moment==t and probe.points==saved,"reprodução da medida na cópia")
	for angle in [-.5,.1,.7,1.1]:
		probe.evaluate(wind.rotated(Vector3.RIGHT,angle),2.*DENSITY)
		_check(probe.force.is_finite() and probe.force!=f,"varredura na cópia")
	_check(m.force==f and m.moment==t and m.points==saved,"varredura sem perturbar a balança")


func _opening() -> void:
	var faces := _rectangle(-1.,-.25,-1.,1.)
	faces.append_array(_rectangle(.25,1.,-1.,1.))
	faces.append_array(_rectangle(-.25,.25,-1.,-.25))
	faces.append_array(_rectangle(-.25,.25,.25,1.))
	var m := Aero.new()
	_check(m.configure(faces),"placa perfurada")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	_check(absf(m.projected_area-3.75)<.0001,"área descontada da abertura")
	_check(m.flow_offset(Vector3.ZERO)==Vector3.ZERO,"passagem livre pela abertura")
	var p := Vector3(.7,0.,-.1)
	var offset := m.flow_offset(p)
	_check(offset.z<0. and offset.x>0.,"desvio antes da placa")
	var frozen := m.flow_copy()
	m.evaluate(Vector3.RIGHT*10.,DENSITY)
	_check(m.flow_offset(p)==Vector3.ZERO and frozen.flow_offset(p)==offset,"cópia da projeção isolada")
	m.evaluate(Vector3.BACK*10.,DENSITY)
	_check(m.flow_offset(p)==offset,"repetição da projeção")


func _nodes() -> void:
	var pivot := Node3D.new()
	var block := MeshInstance3D.new()
	block.mesh = BoxMesh.new()
	block.mesh.size = Vector3(1.,2.,3.)
	block.position = Vector3(3.,2.,1.)
	pivot.add_child(block)
	pivot.rotation = Vector3(0.,PI*.5,0.)
	var hidden := MeshInstance3D.new()
	hidden.mesh = BoxMesh.new()
	hidden.position = Vector3.ONE*10.
	hidden.visible = false
	pivot.add_child(hidden)
	var m := Model.new()
	_check(m.load_model(pivot,"Volume",2.),"modelo em memória")
	_check(m.center.length()<.001 and m.bounds.size.distance_to(Vector3(6.,4.,2.))<.001,"unidades, hierarquia e caixa")
	_check(pivot.get_child_count()==2 and hidden.get_parent()==pivot,"originais intactos")
	pivot.free()
	m.solver.evaluate(Vector3.BACK*10.,DENSITY)
	_check(absf(m.solver.projected_area-24.)<.001,"área após conversão de unidades")
	m.free()


func _canopy() -> void:
	var m := Model.new()
	m.make_canopy()
	var solver := m.solver
	_check(m.error.is_empty() and m.get_child_count()==1 and m.cg_local.y<0.,"canópia e carga")
	solver.evaluate(Vector3.UP*7.,DENSITY)
	_probe(solver,Vector3.UP*7.)
	var support := solver.force.y
	var cd := support/(.5*DENSITY*49.*solver.area)
	_check(absf(cd-1.10)<.07 and solver.force.slide(Vector3.UP).length()<.01*support,"pressão interna da calota")
	_check(absf(solver.projected_area/solver.area-1.)<.04,"boca da calota")
	_balance(solver)
	var balance := 7.*sqrt(m.mass_kg*9.80665/support)
	solver.evaluate(Vector3.UP*balance,DENSITY)
	_check(absf(solver.force.y-m.mass_kg*9.80665)<.001,"equilíbrio vertical")
	solver.evaluate(Vector3.DOWN*7.,DENSITY)
	_check(solver.force.y<0. and -solver.force.y<support,"inversão do escoamento")
	print("CANOPY faces=%d Cd=%.4f balance=%.3f m/s" % [solver.face_count,cd,balance])
	_flow.model(m,true)
	m.free()


func _files() -> void:
	var model := Model.new()
	for file in [VISITOR,"res://art/plane/pilot.glb","res://art/plane/pt_sdv.glb","res://art/plane/wreck.glb"]:
		_check(model.load_glb(file),"importação " + file)
		_check(model.solver.panel_count<=Aero.MAX_PANELS and model.solver.panel_count>0,"limite de painéis")
		_check(model.error.is_empty() and model.center.length()<.001 and model.get_child_count()==1,"troca do modelo")
		print("MESH ",model.title," panels=",model.solver.panel_count," faces=",model.solver.face_count)
		_flow.model(model)
		for dir in [Vector3.UP,Vector3.RIGHT,Vector3.FORWARD,Vector3(2.,.3,-1.).normalized()]:
			model.solver.evaluate(dir*17.,DENSITY)
			if dir==Vector3.FORWARD: _probe(model.solver,dir*17.)
			_check(model.solver.force.dot(dir)>0. and model.solver.projected_area>0.,"arrasto em diferentes direções")
			_balance(model.solver)
	_check(model.load_glb(ProjectSettings.globalize_path(VISITOR)),"GLB por caminho absoluto")
	var current := model.solver
	for path in ["../outro.glb","//remoto/aparelho.glb","https://example.invalid/modelo.glb","res://../outro.glb",
			"res:///art/plane/visitante.glb","res://user://outro.glb","res://art/plane/visitante.gd"]:
		_check(not model.load_glb(path) and not model.error.is_empty(),"origem recusada")
	var folder := ProjectSettings.globalize_path("res://../.cache/ciclo03/modelos")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		_check(false,"pasta do ensaio")
		model.free()
		return
	var path := folder.path_join("fixture-%d.glb" % OS.get_process_id())
	var raw := FileAccess.get_file_as_bytes(VISITOR)
	var pos := raw.decode_u32(12)+20
	var body: Dictionary = JSON.parse_string(raw.slice(20,pos).get_string_from_utf8())
	var binary := raw.slice(pos+8)
	for case_ in ["cabeçalho","destino","ciclo","limite","uri","não finito","normal","cor","tipo","rotação","mistura","espalhado","passo"]:
		var source: Dictionary = body.duplicate(true)
		var blob := binary.duplicate()
		match case_:
			"destino": blob.encode_u16(source.bufferViews[3].byteOffset,65535)
			"ciclo": source.nodes[0].children = [0]
			"limite": source.accessors[0].count = 10000000
			"uri": source.buffers[0].uri = "fora.bin"
			"não finito": blob.encode_float(0,NAN)
			"normal": blob.encode_float(source.bufferViews[1].byteOffset,INF)
			"cor": blob.encode_float(source.bufferViews[2].byteOffset,NAN)
			"tipo": source.accessors[0].count = "2"
			"rotação": source.nodes[0].rotation = [0,0,0,0]
			"mistura": source.nodes[0].matrix = [1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]
			"espalhado": source.accessors[0].sparse = {}
			"passo": source.bufferViews[0].byteStride = 8
		_write(path,source,blob,case_=="cabeçalho")
		_check(not model.load_glb(path) and model.solver==current and model.title=="visitante","falha sem troca · "+case_)
	body["images"] = [{"uri":"ignorada.png"}]
	body["extensionsUsed"] = ["Exemplo"]
	body.nodes[0].extensions = {"Exemplo":{"uri":"ignorada.bin"}}
	_write(path,body,binary,false)
	_check(model.load_glb(path) and model.solver.face_count==3202,"somente geometria e cor")
	_flat_glb(path,model)
	_check(DirAccess.remove_absolute(path)==OK,"limpeza da amostra")
	model.free()


## Placa plana de 2×1 m, posição intercalada com cor RGBA, índice de
## 8, 16 ou 32 bits e preenchimento final até múltiplo de quatro.
func _flat_glb(path: String, model: Model) -> void:
	for width in [1,2,4]:
		var blob := PackedByteArray()
		blob.resize((64+6*width+3)&~3)
		for i in 4:
			var x := 1. if i in [1,2] else -1.
			blob.encode_float(16*i,x)
			blob.encode_float(16*i+4,-.5 if i<2 else .5)
			blob.encode_u32(16*i+12,0xff4080c0)
		var ids := [0,1,2,0,2,3]
		for i in 6: blob[64+width*i] = ids[i]
		var content := {
			"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0]}],
			"nodes":[{"mesh":0,"translation":[3,2,1]}],
			"meshes":[{"primitives":[{"attributes":{"POSITION":0,"COLOR_0":1},"indices":2}]}],
			"buffers":[{"byteLength":64+6*width}],
			"bufferViews":[{"buffer":0,"byteLength":64,"byteStride":16},{"buffer":0,"byteOffset":64,"byteLength":6*width}],
			"accessors":[{"type":"VEC3","bufferView":0,"componentType":5126,"count":4},
				{"type":"VEC4","bufferView":0,"componentType":5121,"normalized":true,"byteOffset":12,"count":4},
				{"type":"SCALAR","bufferView":1,"componentType":{1:5121,2:5123,4:5125}[width],"count":6}]}
		_write(path,content,blob,false)
		_check(model.load_glb(path),"GLB de placa, índice de %d bytes" % width)
		_check(model.bounds.size.distance_to(Vector3(2.,1.,0.))<.0001,"caixa sem profundidade")
		var plate := model.get_child(0).get_child(0) as MeshInstance3D
		var mat := plate.get_active_material(0) as BaseMaterial3D
		_check(mat and mat.cull_mode==BaseMaterial3D.CULL_DISABLED,"placa visível nos dois sentidos")
		model.solver.evaluate(Vector3.BACK*10.,DENSITY)
		_check(absf(model.solver.force.z-2.*Q*Aero.PRESSURE)<.001,"área e força na placa GLB")
		model.solver.evaluate(Vector3.UP*10.,DENSITY)
		_check(model.solver.force==Vector3.ZERO and model.solver.points.is_empty(),"GLB de perfil")
		content.nodes[0].translation = [0.,500000.,0.]
		content.nodes[0].scale = [1.,.015,1.]
		_write(path,content,blob,false)
		_check(model.load_glb(path) and absf(model.bounds.size.y-.015)<1.e-6,"15 mm com nó a 500 km")
		model.solver.evaluate(Vector3.BACK*10.,DENSITY)
		_check(absf(model.solver.projected_area-.03)<1.e-6,"escala local antes da translação")
		blob[64+5*width] = 4
		_write(path,content,blob,false)
		_check(not model.load_glb(path),"índice fora da placa")


static func _write(path: String, body: Dictionary, binary: PackedByteArray, truncated: bool) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	var header := JSON.stringify(body).to_utf8_buffer()
	while header.size()%4: header.append(32)
	for n in [0x46546c67,2,28+header.size()+binary.size(),header.size(),0x4e4f534a]:
		file.store_32(n)
	file.store_buffer(header)
	file.store_32(binary.size())
	file.store_32(0x004e4942)
	if not truncated: file.store_buffer(binary)
	file.close()
