# SPDX-License-Identifier: GPL-3.0-only
extends Node3D
## Cena isolada do terreno. Só lê a balança e nunca avança a simulação.
const Tunnel := preload("res://sim/tunnel.gd")
const Jet := preload("res://sim/turbojet.gd")
const Trainer := preload("res://aircraft/trainer.gd")
const LabModel := preload("res://aircraft/lab_model.gd")
const Trails := preload("res://aircraft/lab_trails.gd")
const Effects := preload("res://world/effects.gd")
const GRID := preload("res://aircraft/lab_grid.gdshader")
const LIFT := Color("53edbe")
const DRAG := Color("ff846c")
const THRUST := Color("ffb756")
const SIDE := Color("91baff")
const WEIGHT := Color("c0aadf")
const HOLE := Color("ff62ae")
const TOTAL := Color("eef9fb")
const CAMERAS := ["Órbita","Perfil","Planta","Frontal","Abertura","Por baixo"]
const FORCES := ["Por peça","Componentes","Resultante","Ocultos","Carga nas asas"]

var bench: Tunnel
var camera := Camera3D.new()
var plane := Trainer.new()
var model := LabModel.new()
var trails := Trails.new()
var labels: Array[Dictionary] = []
var view := 0
var vector_mode := 0
var vector_window := Vector2(.10,.86)
var vector_fit := 1.
var _adjusted := false
var _from_hole := false
var wing_loads := PackedFloat64Array()
var wing_station := 0
var wing_asymmetric := false
var wing_hover := -1
var wing_ruler := false
var proportional := false
var factor := 1.0
var draw_grid := true
var show_labels := true
var target := Vector3.ZERO
var distance := 16.0
var yaw := -2.45
var pitch := .32
var _pixel := .02
var _floor := MeshInstance3D.new()
var _grid := ShaderMaterial.new()
var _arrows: Array[Node3D] = []
var _paints := {}
var _pods: Array[Node3D] = []
var _lights: Array[DirectionalLight3D] = []
var _seen := 0
var _fire: Effects
var _fire_s := -1.
var _fire_wind := Vector3.ZERO


func _ready() -> void:
	var studio := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("132832")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c7dbed")
	env.ambient_light_energy = .81
	env.tonemap_exposure = .82
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	studio.environment = env
	add_child(studio)
	for data in [[Vector3(-49,-32,0),1.8,Color("fff2da")],[Vector3(-22,145,0),2.3,Color("bddfff")],
			[Vector3(44,75,0),.52,Color("9fdfea")]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = data[0]
		lamp.light_energy = data[1]
		lamp.light_color = data[2]
		lamp.shadow_enabled = _lights.is_empty()
		lamp.directional_shadow_max_distance = 38.
		lamp.shadow_blur = 1.6
		_lights.append(lamp)
		add_child(lamp)
	camera.fov = 38.
	add_child(camera)
	camera.current = true
	add_child(plane)
	add_child(model)
	trails.trainer = plane
	add_child(trails)
	_grid.shader = GRID
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * 26.
	_floor.mesh = mesh
	_floor.material_override = _grid
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor)
	for i in 2: _pods.append(_make_pod())
	reset_view()


func _paint(color: Color, flat := true, overlay := false) -> StandardMaterial3D:
	var key := color.to_html() + str(flat) + str(overlay)
	if not _paints.has(key):
		var paint := StandardMaterial3D.new()
		if flat: paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = color
		if overlay:
			paint.no_depth_test = true
			paint.render_priority = 2
		if not flat:
			paint.metallic = .48
			paint.roughness = .41
		_paints[key] = paint
	return _paints[key]


func _piece(parent: Node3D, mesh: Mesh, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _cylinder(top: float, bottom: float, length: float, segments := 16) -> CylinderMesh:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = segments
	cylinder.height = length
	cylinder.top_radius = top
	cylinder.bottom_radius = bottom
	return cylinder


func _make_pod() -> Node3D:
	# Dispositivo de teste removível, com entrada escura e bocal convergente.
	var node := Node3D.new()
	add_child(node)
	var shell := _paint(Color("a5b7bd"),false)
	var rim := _paint(Color("344955"),false)
	for part in [[.24,.24,1.02,0.,shell],[.255,.255,.07,-.50,rim],
			[Jet.INLET_RADIUS,Jet.INLET_RADIUS,Jet.INTAKE_LENGTH,Jet.INTAKE_Z,_paint(Color("111820"))],
			[.11,.23,.29,.61,rim],
			[Jet.BASE_RADIUS,Jet.BASE_RADIUS,Jet.LIP_LENGTH,Jet.LIP_Z,_paint(Color("201e20"))],
			[.245,.245,.06,-.27,_paint(THRUST)]]:
		var obj := _piece(node,_cylinder(part[0],part[1],part[2],36),part[4])
		obj.rotation.x = PI*.5
		obj.position.z = part[3]
	var bar := BoxMesh.new()
	bar.size = Vector3(.095,.53,.39)
	_piece(node,bar,rim).position.y = .46
	return node


func reset_view(index := 0) -> void:
	if index >= 4 and (bench.bore_diameter == 0. or bench.generic): index = 0
	_adjusted = false
	_from_hole = false
	view = index
	var scale_ := bench.diameter/11.
	target = Vector3(0.,.27,.79) if not bench.generic else model.center
	distance = 15.2 * scale_
	yaw = -2.44
	pitch = .33
	if bench.generic:
		# Uma carga suspensa tem quase toda a extensão na vertical. Deixar
		# espaço para a legenda acima e a barra de visualização abaixo.
		var vertical := model.bounds.size.y/bench.diameter
		distance *= maxf(1.,1.72*vertical)
		if vertical>.67:
			pitch = .09
			target.y -= .126*bench.diameter
	match index:
		1:
			yaw = -PI*.5
			pitch = .015
		2:
			pitch = PI*.5-.001
			yaw = 0.
		3:
			yaw = -PI
			pitch = .07
		4,5:
			target = bench.bore_center
			distance = 2.10
			yaw = -1.93
			pitch = .87 if index == 4 else -.83
	_pose()


func orbit(delta: Vector2) -> void:
	if not delta.is_zero_approx(): _adjusted = true
	yaw = wrapf(yaw-delta.x,-PI,PI)
	pitch = clampf(pitch+delta.y,-PI*.5+.001,PI*.5-.001)
	_pose()


func zoom(delta: float) -> void:
	if not is_zero_approx(delta): _adjusted = true
	distance = clampf(distance*exp(delta),bench.diameter*.05,bench.diameter*4.2)
	_pose()


func pan(delta: Vector2) -> void:
	if not delta.is_zero_approx(): _adjusted = true
	var origin := bench.bore_center if view >= 4 else Vector3.ZERO
	target -= (camera.basis.x*delta.x-camera.basis.y*delta.y) * _pixel
	target = origin + (target - origin).limit_length(bench.diameter)
	_pose()


func _pose() -> void:
	var arm := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	camera.near = maxf(.001,distance*.004)
	camera.far = maxf(50.,bench.diameter*20.)
	camera.look_at_from_position(target+arm.z*distance,target)
	_pixel = 2.*distance*tan(deg_to_rad(camera.fov*.5))/maxf(240.,get_viewport().get_visible_rect().size.y)


func next_vectors() -> void:
	vector_mode = (vector_mode+1)%(4 if bench.generic and not bench.lifting else 5)
	if _adjusted: return
	# Nas duas vistas da abertura o CG fica fora da imagem.
	if view>=4 and vector_mode in [1,2]:
		reset_view()
		_from_hole = true
	elif vector_mode==4 and (view>=4 or _from_hole):
		reset_view(3)


func oblique() -> bool:
	return Vector2(bench.propulsion.x,bench.propulsion.y).length_squared()>.0001


func _extent(magnitude: float) -> float:
	var fraction := magnitude / maxf(1., bench.weight.length())
	return bench.diameter * .275 * factor * (fraction if proportional else sqrt(fraction))


func _fit_vectors(forces: Array[Vector3]) -> float:
	# Limitar todas as pontas pelo mesmo fator nos quatro planos do
	# enquadramento útil. Respeitar o zoom e a escala escolhidos à mão.
	if _adjusted or view>=4 or proportional or factor!=1.: return 1.
	var size := get_viewport().get_visible_rect().size
	var y := tan(deg_to_rad(camera.fov*.5))
	var x := y*size.x/maxf(1.,size.y)*.94
	var slope := Vector4(x,x,y*(1.-2.*vector_window.x),y*(2.*vector_window.y-1.))
	var p := camera.to_local(bench.cg)
	var room := slope*(-p.z)-Vector4(-p.x,p.x,p.y,-p.y)
	if room[room.min_axis_index()]<=0.: return 1.
	var fit := 1.
	for force in forces:
		var n := force.length()
		if n<.01: continue
		var d := (force*camera.basis)*(_extent(n)/n)
		var delta := Vector4(-d.x,d.x,d.y,-d.y)+slope*d.z
		for i in 4:
			if delta[i]>room[i]: fit = minf(fit,room[i]/delta[i])
	return fit


func _arrow(arm: Vector3, force: Vector3, color: Color, label: String, value := NAN) -> void:
	var magnitude := force.length()
	if magnitude < .01: return
	var extent := _extent(magnitude)*vector_fit
	if view >= 4: extent *= .52
	if extent < _pixel * 2.: return
	if _seen == _arrows.size():
		var node := Node3D.new()
		add_child(node)
		_arrows.append(node)
		_piece(node,_cylinder(1.,1.,1.),_paint(color))
		_piece(node,_cylinder(0.,1.,1.),_paint(color))
		var dot := SphereMesh.new()
		dot.radius = .5
		dot.height = 1.
		_piece(node,dot,_paint(color))
	var holder := _arrows[_seen]
	_seen += 1
	holder.visible = true
	var axis := force.normalized()
	var cross := axis.cross(Vector3.BACK if absf(axis.z)<.9 else Vector3.RIGHT).normalized()
	holder.transform = Transform3D(Basis(cross,axis,cross.cross(axis)),arm)
	var radius := minf(_pixel*2.3,extent*.065)
	var top := minf(extent*.40,radius*6.4)
	var stem := holder.get_child(0) as MeshInstance3D
	var head := holder.get_child(1) as MeshInstance3D
	var base := holder.get_child(2) as MeshInstance3D
	stem.position.y = .5*(extent-top)
	stem.scale = Vector3(radius,extent-top,radius)
	head.position.y = extent-.5*top
	head.scale = Vector3(radius*2.75,top,radius*2.75)
	base.scale = Vector3.ONE*radius*3.15
	# As componentes e a resultante nascem no CG, dentro da fuselagem.
	# Nesses modos, projetar as setas sobre a carenagem.
	var paint := _paint(color,true,vector_mode==1 or vector_mode==2)
	stem.material_override = paint
	head.material_override = paint
	base.material_override = paint
	if show_labels and not label.is_empty():
		labels.append({"point":arm+axis*extent,"arm":arm,"label":label,"color":color,
			"n":magnitude if is_nan(value) else value})


func near_hole(j: int) -> bool:
	return not bench.generic and j>0 and j<5 and bench.bore_diameter>0. and bench.f._structure.left.hole_weights[j-1]>0.


func _wing_vectors() -> void:
	# Mesma projeção da balança e do gráfico. Inclui sinais negativos e
	# estações pequenas demais para a seta aparecer na escala atual.
	var forces := PackedVector3Array()
	var arms := PackedVector3Array()
	if bench.lifting:
		var line := bench.lifting.wing_stations()
		if line:
			forces = line.forces
			arms = line.arms
	else:
		forces = bench.wing_stations()
	var half := forces.size()/2
	wing_loads.resize(forces.size())
	for i in forces.size(): wing_loads[i] = forces[i].dot(bench.lift_dir)
	wing_station = wing_hover
	if wing_station<0 or wing_station>=half:
		# Sem apontador, destacar o par com maior assimetria. Na condição
		# simétrica, destacar a maior carga em vez de ruído de arredondamento.
		var peak := 0.
		var delta := 0.
		var peak_id := 0
		var delta_id := 0
		for j in half:
			var load := maxf(absf(wing_loads[j]),absf(wing_loads[j+half]))
			var gap := absf(wing_loads[j]-wing_loads[j+half])
			if load>peak:
				peak = load
				peak_id = j
			if gap>delta:
				delta = gap
				delta_id = j
		wing_asymmetric = delta>peak*.00001
		wing_station = delta_id if wing_asymmetric else peak_id
	for i in forces.size():
		var left := i<half
		var j := i%half
		var origin: Vector3
		if bench.lifting:
			origin = arms[i]
		else:
			var x := Tunnel.Beam.ROOT_X+j*Tunnel.Beam.SPACING
			origin = Vector3(-x if left else x,.79+.029*x,.1)
		var lift := wing_loads[i]
		var paint := LIFT if left else SIDE
		if left and near_hole(j): paint = HOLE
		var tag := ""
		if j==wing_station or (not bench.lifting and wing_ruler):
			tag = ("E" if left else "D")+str(j)
		_arrow(origin,bench.lift_dir*lift,paint,tag,lift)


func _vectors() -> void:
	_seen = 0
	vector_fit = 1.
	labels.clear()
	if vector_mode!=4 and not wing_loads.is_empty(): wing_loads.clear()
	var b := bench
	match vector_mode:
		0:
			for p in b.points:
				var id: StringName = p.get("id",&"panel")
				if view >= 4 and id!=&"hole": continue
				var color := LIFT
				match id:
					&"thrust": color = THRUST
					&"hole": color = HOLE
					&"fin",&"body": color = SIDE
				# Os braços das forças das semiasas no modelo são os do
				# plano de referência. Mostrar a seta na pele da asa.
				var arm: Vector3 = p.arm
				if id in [&"wing_l",&"wing_r"]: arm.y += .93
				if id==&"elevator": arm.y += .23
				var label: String = p.label if id!=&"panel" else ""
				# A hélice mede tração axial. Em molinete ela pode frear o avião.
				var signed_prop := id==&"thrust" and b.drive==Tunnel.PISTON
				_arrow(arm,p.force,color,label,b.thrust if signed_prop else NAN)
		1:
			var parts: Array[Vector3] = [b.lift_dir*b.lift,b.wind_dir*b.drag,b.side_dir*b.side,b.propulsion,b.weight]
			vector_fit = _fit_vectors(parts)
			_arrow(b.cg,parts[0],LIFT,"Sustentação",b.lift)
			_arrow(b.cg,parts[1],DRAG,"Arrasto",b.drag)
			_arrow(b.cg,parts[2],SIDE,"Lateral",b.side)
			if oblique(): _arrow(b.cg,b.propulsion,THRUST,"Propulsão total")
			else: _arrow(b.cg,b.propulsion,THRUST,"Tração",b.thrust)
			_arrow(b.cg,b.weight,WEIGHT,"Peso",b.weight.y)
		2:
			vector_fit = _fit_vectors([b.force+b.weight])
			_arrow(b.cg,b.force+b.weight,TOTAL,"Resultante")
		4: _wing_vectors()
	for i in range(_seen,_arrows.size()): _arrows[i].visible = false


func sync(dt: float) -> void:
	var b := bench
	if view >= 4 and b.bore_diameter <= 0.0: reset_view()
	plane.visible = b.generic == null
	model.visible = not plane.visible
	if plane.visible:
		plane.sync(b.f,dt,false)
		plane.parts.prop.visible = b.drive == Tunnel.PISTON
		var scale_ := b.f.rotor.diameter/Tunnel.Propeller.DIAMETER
		plane.parts.prop.scale = Vector3(scale_,scale_,1.)
		plane._headlight.visible = false
	for i in _pods.size():
		var node := _pods[i]
		node.visible = i<b.jets.size()
		if node.visible:
			node.position = b.jets[i].arm
			node.rotation = Vector3(asin(b.jets[i].axis.y),-b.jets[i].heading(),0.)
			var width := b.jets[i].nozzle_radius()/Jet.BASE_RADIUS
			node.get_child(4).scale = Vector3(width,1.,width)
			var strut: Node3D = node.get_child(-1)
			strut.visible = not b.generic and b.jets[i].offset.is_zero_approx()
			if strut.visible:
				var single := b.drive==Tunnel.SINGLE_JET
				strut.position = Vector3(0.,.30 if single else .56,.12)
				strut.scale = Vector3(1.,.45 if single else 1.40,.60)
	_floor.visible = draw_grid and pitch>0.0 and view<4
	_floor.scale = Vector3.ONE * (b.diameter/11.)
	_floor.position.y = minf(-b.diameter*.24,model.bounds.position.y-.065*b.diameter) if b.generic else -b.diameter*.24
	_combustion(dt)
	_grid.set_shader_parameter("unit",b.diameter/11.)
	_vectors()
	trails.visible = trails.active
	trails.sync(b,dt,view>=4,_pixel)


func _combustion(dt: float) -> void:
	if DisplayServer.get_name()=="headless": return
	if bench.rupture_s<0.:
		_fire_s = -1.
		if _fire and _fire.visible:
			_fire.reset()
			_fire.hide()
		return
	if not _fire:
		_fire = Effects.new()
		add_child(_fire)
		_fire.reset()
	_fire.show()
	_fire.elapsed = bench.f.time_s
	var jumped := _fire_s<0. or _fire.elapsed<_fire_s or _fire.elapsed-_fire_s>maxf(dt+.1,.25)
	var refresh := jumped or (dt<=0. and (_fire_s!=_fire.elapsed or _fire_wind!=bench.wind))
	_fire_s = _fire.elapsed
	_fire_wind = bench.wind
	var scale_ := dt/maxf(1.e-6,get_process_delta_time())
	_fire.smoke.speed_scale = scale_
	_fire.flames.speed_scale = scale_
	_fire.combustion(bench.f,dt,false)
	# Em bancada o vento transporta a fumaça, e o corpo está parado.
	var velocity := Vector3.UP*2.5 + bench.wind
	var plume: ParticleProcessMaterial = _fire.smoke.process_material
	plume.direction = velocity.normalized()
	plume.initial_velocity_min = .44*velocity.length()
	plume.initial_velocity_max = .82*velocity.length()
	plume.gravity = Vector3.UP*1.6
	_fire.flames.process_material.direction = (Vector3.UP*15.+bench.wind).normalized()
	if refresh:
		# Um salto na caixa-preta não pode deixar a pluma do instante
		# anterior. Pré-visualização local, sem avançar a bancada em pausa.
		_pose_particles(_fire.flames, .34)
		_pose_particles(_fire.smoke, minf(1.4,24./maxf(1.,velocity.length())))


func _pose_particles(p: GPUParticles3D, span: float) -> void:
	var show_now := p.emitting
	p.restart(true)
	p.emitting = show_now
	if show_now:
		var age := bench.elapsed-bench.flame_s if not bench.carried_line else bench.f.fire*2.4
		p.request_particles_process(clampf(age,1./60.,span))
