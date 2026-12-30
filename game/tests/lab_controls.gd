# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Ensaios de dobradiças rígidas e consistência entre as três geometrias.
const Model := preload("res://aircraft/lab_model.gd")
const GLIDER := "res://art/plane/planador.glb"
const DENSITY := 1.225
const Q := 0.5 * DENSITY * 100.
const CONTACT_M := .0001
const FLAP := {"channel":"flaps","axis":[1,0,0],"travel_deg":[0,30]}
var checks := 0
var failures := 0
var model := Model.new()
var path := ""


func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		printerr("Use -- --test para criar os arquivos temporários em .cache.")
		model.free()
		quit(2)
		return
	var folder := ProjectSettings.globalize_path("res://../.cache/ciclo03/rig")
	path = folder.path_join("articulação %d-%d.glb" % [OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(folder)==OK:
		_glider()
		_envelope()
		_plate()
		_invalid()
		_check(DirAccess.remove_absolute(path)==OK,"limpeza do GLB temporário")
	else:
		_check(false,"pasta temporária")
	model.free()
	print("LAB_CONTROLS checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<=12: printerr("FAIL ",label," ",model.error)


## Comparação direta dos vértices transformados e do centro de uma face
## visível de cada peça com os triângulos usados no traçado das linhas.
func _alignment() -> void:
	var visual := PackedVector3Array()
	var guide := model.solver.surface
	for piece: MeshInstance3D in model._mount.get_children():
		var faces: PackedVector3Array = model._mount.transform * (piece.transform * piece.mesh.get_faces())
		var first := visual.size()/3
		visual.append_array(faces)
		var best := 0.
		var id := 0
		var normal := Vector3.ZERO
		for i in range(0,faces.size(),3):
			var n := (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i])
			if n.length_squared()>best:
				id = i
				best = n.length_squared()
				normal = n.normalized()
		var mid := (faces[id]+faces[id+1]+faces[id+2])/3.
		var hit := guide.first_hit(mid-.002*normal,mid+.002*normal)
		_check(not hit.is_empty() and hit.face_index==first+id/3 and mid.distance_to(hit.position)<CONTACT_M,"triângulo da superfície")
	_check(visual==model.solver._triangles,"vértices iguais na malha e na balança")


func _glider() -> void:
	var ok := model.load_glb(GLIDER)
	_check(ok,"planador de ensaio")
	if not ok: return
	_check(model.controls.size()==4 and is_equal_approx(model.flaps_max,deg_to_rad(35.)),"quatro canais e curso de flaps")
	for channel in ["aileron","elevator","rudder","flaps"]:
		_check(channel in model.controls,"canal "+channel)
	_check(is_equal_approx(model.diameter,12.),"envergadura de 12 m")
	var reference := model.bounds
	var center := model.center
	var area := model.solver.area
	var neutral := model.solver._triangles
	var wind := Vector3.BACK*30.
	model.solver.evaluate(wind,DENSITY)
	var base_force := model.solver.force
	var base_moment := model.solver.moment
	var envelope := model.solver.projection_bounds
	_check(envelope.size.y>reference.size.y,"curso do profundor coberto")
	model.mass_kg = 245.
	model.cg_local = Vector3(.02,-.41,-.92)
	var probe = model.solver.probe_copy()
	_alignment()
	for sign_ in [-1.,1.]:
		_check(model.set_controls(sign_,0.,0.,0.),"ailerons")
		model.solver.evaluate(wind,DENSITY)
		_check((model.solver.moment.z-base_moment.z)*sign_ < -80.,"sinal de rolagem")
		_check(model.set_controls(0.,sign_,0.,0.),"profundor")
		model.solver.evaluate(wind,DENSITY)
		_check((model.solver.moment.x-base_moment.x)*sign_ > 50.,"sinal de arfagem")
		_check(model.set_controls(0.,0.,sign_,0.),"leme")
		model.solver.evaluate(wind,DENSITY)
		_check((model.solver.moment.y-base_moment.y)*sign_ < -50.,"sinal de guinada")
	var last := base_moment.x
	for j in range(4,11):
		_check(model.set_controls(0.,j*.1,0.,0.),"curso intermediário do profundor")
		model.solver.evaluate(wind,DENSITY)
		_check(model.solver.moment.x>last,"resposta crescente do profundor sob vento frontal")
		last = model.solver.moment.x
	_check(model.set_controls(0.,0.,0.,model.flaps_max),"flaps")
	model.solver.evaluate(wind,DENSITY)
	_check(model.solver.force.y>base_force.y+100. and model.solver.force.z>base_force.z+50.,"flaps aumentam força vertical e arrasto")
	for i in 12:
		var s := sin(i*.83)
		_check(model.set_controls(s,-.65*s,.7*s,model.flaps_max*.5*(1.+s)),"combinação de comandos")
		_check(model.bounds==reference and model.center==center and model.solver.area==area,"referência fixa")
		_check(envelope==model.solver.projection_bounds and envelope.grow(.00001).encloses(model.solver.bounds),"raios fixos e geometria contida")
		_check(model.mass_kg==245. and model.cg_local==Vector3(.02,-.41,-.92),"massa e CG preservados")
		if i in [2,8]: _alignment()
	probe.evaluate(wind,DENSITY)
	_check(probe.force==base_force and probe.moment==base_moment,"varredura neutra independente")
	_check(model.set_controls(0.,0.,0.,0.) and neutral==model.solver._triangles,"sem deriva na volta ao neutro")
	model.solver.evaluate(wind,DENSITY)
	_check(model.solver.force==base_force and model.solver.moment==base_moment,"repetibilidade da balança")
	_check(model.set_controls(-.6,.7,.5,.3),"pose para as cópias")
	wind = Vector3(-5.,4.,35.)
	model.solver.evaluate(wind,DENSITY)
	var posed := model.solver
	var flow = posed.flow_copy()
	var scan = posed.probe_copy()
	var sample := Vector3(-3.,-.45,-.75)
	var offset := posed.flow_offset(sample)
	model.make_canopy()
	_check(model.controls.is_empty() and model.solver.projection_bounds==AABB(),"canópia sem articulações")
	scan.evaluate(wind,DENSITY)
	for item in [flow,scan]:
		_check(item.bounds==posed.bounds and item.projection_bounds==envelope,"caixa real e de projeção preservadas")
		_check(item._u==posed._u and item._v==posed._v and item._raster==posed._raster,"eixos após a troca de modelo")
		_check(item.flow_offset(sample)==offset and item._owner==posed._owner,"mesmo desvio após a troca")
	_check(scan.force==posed.force and scan.moment==posed.moment,"cópia articulada conserva a medição")


## Chapa de 2 × 1 m, dobradiça no bordo de ataque (z = 0).
func _write(nodes: Array, repeats := 1, roots := []) -> void:
	var tri := PackedVector3Array([
		Vector3(-1.,0.,0.),Vector3(-1.,0.,1.),Vector3(1.,0.,1.),
		Vector3(-1.,0.,0.),Vector3(1.,0.,1.),Vector3(1.,0.,0.)])
	var data := tri.to_byte_array()
	var primitives := []
	for i in repeats: primitives.append({"attributes":{"POSITION":0}})
	var header := JSON.stringify({"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":range(nodes.size()) if roots.is_empty() else roots}],
		"nodes":nodes,"meshes":[{"primitives":primitives}],"buffers":[{"byteLength":data.size()}],
		"bufferViews":[{"buffer":0,"byteLength":data.size()}],
		"accessors":[{"bufferView":0,"componentType":5126,"count":6,"type":"VEC3"}]}).to_utf8_buffer()
	while header.size()%4: header.append(32)
	var file := FileAccess.open(path,FileAccess.WRITE)
	for value in [0x46546c67,2,28+header.size()+data.size(),header.size(),0x4e4f534a]: file.store_32(value)
	file.store_buffer(header)
	file.store_32(data.size())
	file.store_32(0x004e4942)
	file.store_buffer(data)
	file.close()


func _node(spec: Variant) -> Dictionary:
	return {"mesh":0,"extras":{"sdv_control":spec}}


func _envelope() -> void:
	var moving := _node({"channel":"rudder","axis":[0,1,0],"travel_deg":[-85,85]})
	_write([{"mesh":0,"translation":[0,-.2,0]},moving])
	var ok := model.load_glb(path)
	_check(ok,"placas fixa e móvel")
	if not ok: return
	var projection := model.solver.projection_bounds
	_check(absf(projection.size.x-2.*sqrt(2.))<.00001,"extremo do giro a 45° entre os limites")
	for deg in [-85.,-45.,-9.,0.,45.,75.,85.]:
		_check(model.set_controls(0.,0.,deg/85.,0.),"giro sob o envelope")
		_check(projection.grow(.00001).encloses(model.solver.bounds),"projeção cobre a peça")
	var again = model.solver.probe_copy()
	_check(again.configure(model.solver._triangles) and again.projection_bounds==AABB(),"reinício da projeção")


func _plate() -> void:
	_write([_node(FLAP)])
	for rotation: Basis in [Basis.IDENTITY,Basis(Vector3.BACK,PI*.5)]:
		var scale := 1. if rotation==Basis.IDENTITY else .5
		var ok := model.load_geometry(path,scale,rotation)
		_check(ok,"montar chapa")
		if not ok: return
		var original := model.solver
		_check(model.set_controls(.9,.5,-1.,0.) and original==model.solver,"ignorar comandos ausentes")
		var snapshot = original.flow_copy()
		_check(model.set_controls(0.,0.,0.,PI) and original!=model.solver,"limitar flap e alterar balança")
		var pose := model.solver
		_check(model.set_controls(0.,0.,0.,deg_to_rad(30.)) and pose==model.solver,"manter a pose se o curso não mudou")
		_check(not model.set_controls(NAN,0.,0.,0.) and pose==model.solver,"preservar pose ao rejeitar comando")
		var angle := deg_to_rad(30.)
		var n := rotation*Vector3.UP.rotated(Vector3.RIGHT,angle)
		var arm := rotation*(Vector3.BACK.rotated(Vector3.RIGHT,angle)-Vector3.BACK)*.5*scale
		var force := Q*scale*scale*(n*1.28*.5+(Vector3.BACK-n*.5)*.008)
		pose.evaluate(Vector3.BACK*10.,DENSITY)
		_check(absf(pose.projected_area-scale*scale)<.00001 and absf(pose.area-2.*scale*scale)<.00001,"projeção e área de referência")
		_check(pose.force.distance_to(force)<.001 and pose.moment.distance_to(arm.cross(force))<.001,"força e braço após escala e rotação")
		var p := arm+Vector3.FORWARD
		var q := arm+Vector3.BACK
		var hit := pose.surface.first_hit(p,q)
		_check(not hit.is_empty() and arm.distance_to(hit.position)<CONTACT_M,"linha intercepta chapa deslocada")
		_check(snapshot.surface.first_hit(p,q).is_empty(),"superfície antiga congelada")
		_alignment()
	var parent := {"translation":[12,1,0],"rotation":[0,0,sqrt(.5),sqrt(.5)],"children":[1]}
	_write([parent,_node(FLAP)],1,[0])
	_check(model.load_glb(path) and model.set_controls(0.,0.,0.,PI),"dobradiça com pai rotacionado")
	model.solver.evaluate(Vector3.BACK*10.,DENSITY)
	_check(model.solver.force.x < -30. and absf(model.solver.force.y)<.001,"direção do eixo local")
	_alignment()
	_write([_node({"channel":"rudder","axis":[0,1,0],"travel_deg":[-26,26]})])
	_check(model.load_geometry(path,450.),"chapa próxima ao limite")
	var previous := model.solver
	_check(not model.set_controls(0.,0.,1.,0.) and previous==model.solver,"pose acima de 1 km recusada")
	_alignment()


func _invalid() -> void:
	var old := model.solver
	for spec in [null,{},false,"elevator",["rudder"],{"channel":"pitch","axis":[1,0,0],"travel_deg":[-1,1]},
			{"channel":"flaps","axis":[0,0,0],"travel_deg":[0,10]},
			{"channel":"flaps","axis":[0,1,0],"travel_deg":[-10,20]},
			{"channel":"aileron","axis":[1,0,0],"travel_deg":[0,30]},
			{"channel":"elevator","axis":[1,0,0],"travel_deg":[-20,92]},
			{"channel":"rudder","axis":[0,1,0],"travel_deg":[-20,"23"]},
			{"channel":"flaps","axis":[1,0],"travel_deg":[0,20]},
			{"channel":"flaps","axis":[1,0,0],"travel_deg":[0,30],"script":"externo"}]:
		_write([_node(spec)])
		_check(not model.load_glb(path) and not model.error.is_empty() and old==model.solver,"articulação inválida")
	var node := _node(FLAP)
	node.skin = 0
	_write([node])
	_check(not model.load_glb(path),"esqueleto incompatível")
	node = _node(FLAP)
	node.children = [1]
	_write([node,{"mesh":0}],1,[0])
	_check(not model.load_glb(path),"dobradiça com filhos recusada")
	_write([{"mesh":0},_node(false)],1,[0])
	_check(model.load_glb(path) and model.controls.is_empty(),"comando fora da cena ativa ignorado")
	old = model.solver
	var nodes := []
	for i in 17: nodes.append(_node(FLAP))
	_write(nodes)
	_check(not model.load_glb(path),"17 dobradiças")
	nodes.pop_back()
	_write(nodes,170)
	_check(not model.load_glb(path) and old==model.solver,"orçamento de peças rígidas")
	_write(nodes)
	_check(model.load_glb(path) and model.controls.size()==1,"16 dobradiças no mesmo comando")
	_write([{"mesh":0,"name":"SDV_Hinge_1","extras":{"flaps":FLAP}}])
	_check(model.load_glb(path) and model.controls.is_empty(),"nome e outros extras não ativam comandos")
	_check(model.load_glb(GLIDER),"remontar planador")
	model.unmount()
	_check(model.controls.is_empty() and model.flaps_max==0. and not model.solver.surface,"liberar referências")
