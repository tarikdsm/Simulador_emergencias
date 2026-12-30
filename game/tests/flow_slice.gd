# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## A vazão do campo de visualização deve concordar com o cálculo de
## perfuração na seção completa, inclusive fora da linha de centro.
const Probe := preload("res://sim/flow_probe.gd")
const Section := preload("res://sim/flow_slice.gd")
const Guide := preload("res://sim/lab_model_surface.gd")
const Mount := preload("res://sim/tunnel.gd")
const LabSkin := preload("res://aircraft/lab_skin.gd")
const Flow := preload("res://sim/flow_field.gd")
const Volume := preload("res://sim/flow_volume.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<12 or not label.begins_with("integral"): printerr("FAIL ",label)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	_flux()
	_small_holes()
	_between_parts()
	_flat_edges()
	_split_columns()
	_surface()
	print("FLOW_SLICE checks=%d failures=%d" % [checks,failures])
	quit(int(failures!=0))


func _small_holes() -> void:
	var cut := Section.new()
	var volume := Volume.new(cut)
	for mm in range(30,100):
		var radius := mm*.0005
		cut.step = Probe.aperture_extent(2.*radius)/(Section.H-1)
		cut.field._bore_radius = radius
		for plane in 3:
			cut.plane = plane
			var h := volume.spacing()
			var faces := 0
			for x in range(-5,6):
				for z in range(-5,6):
					if Vector2(x*h.x,z*h.z).length()<radius: faces += 1
			var area := PI*radius*radius
			check(h.y*48.>=.34 and radius>=2.*maxf(h.x,h.z),"resolução mínima "+str(mm))
			check(absf(faces*h.x*h.z/area-1.)<.000001,"área da seção "+str(mm))


func _flux() -> void:
	var t := Mount.new()
	t.preset(5)
	var field := Flow.new()
	var max_error := 0.
	var count := 0
	for angle in [-18.,-6.,0.,6.,12.,25.]:
		for side in [-30.,0.,30.]:
			t.azimuth = deg_to_rad(side)
			t.incidence = deg_to_rad(angle)
			for d in [.03,.15,.50]:
				t.set_hole(d)
				t.evaluate()
				field.configure(t)
				var normal := Mount.Bore.normal(t.f,t.bore_center)
				var axis := Vector3.RIGHT.slide(normal).normalized()
				var flux := 0.
				for ring in 12:
					var arm: Vector3 = axis*(.5*d*sqrt((ring+.5)/12.))
					for i in 24:
						var at := t.bore_center+arm.rotated(normal,TAU*i/24.)
						flux += field.velocity(at).dot(normal)
				flux *= PI*d*d*.25/(12.*24.)
				var expected := t.f.hole_flow_m3s*signf(t.f.hole_delta_pa)
				var error := absf((flux-expected)/expected)
				max_error = maxf(max_error,error)
				check(is_finite(error) and error<.0001,"integral da abertura "+str([angle,side,d,error]))
				count += 1
	print("FLUX cases=%d points=%d max_relative=%.9f" % [count,count*12*24,max_error])


func _between_parts() -> void:
	var t := Mount.new()
	var probe := Probe.new()
	var solver := preload("res://sim/mesh_aero.gd").new()
	var box := BoxMesh.new()
	probe.point = Vector3(.013,0.,-.017)
	probe.width = 2.
	for axis in 3:
		var direction: Vector3 = Probe.AXES[axis]
		box.size = Vector3.ONE-direction*.75
		var faces := Transform3D(Basis.IDENTITY,direction*.5)*box.get_faces()
		faces.append_array(Transform3D(Basis.IDENTITY,-direction*.5)*box.get_faces())
		check(solver.configure(faces),"caixas separadas")
		t.mount(solver,30.,Vector3.ZERO,1.25)
		t.evaluate()
		probe.axis = axis
		probe.sample(t)
		check(probe.visible[24] and not probe.visible[12] and not probe.visible[36],
			"ar entre duas caixas no eixo "+str(axis))
		check(probe.visible[0] and probe.visible[48],"ar nas extremidades")
		if axis!=1: continue
		for plane in 3:
			var s := Section.new()
			s.begin(t,probe.point,probe.width,plane)
			s.advance(Section.W)
			check(s.mask[s.index(Section.MID)] and s.flow[s.index(Section.MID)]==probe.velocity,
				"corte no espaço entre caixas "+str(plane))
			if plane==2: continue
			check(not s.mask[s.index(Vector2i(48,12))] and not s.mask[s.index(Vector2i(48,36))],
				"interiores fechados na seção")
			if plane==0 and "--volume" in OS.get_cmdline_user_args():
				var volume := Volume.new(s)
				volume.run()
				check(volume.result!=null and volume.grid.blocked>0,"volume com paredes")
				for layer in volume.sections:
					var in_box := absf(layer.center.x)<.5
					check(layer.mask[layer.index(Section.MID)] and
						bool(layer.mask[layer.index(Vector2i(48,12))])!=in_box and
						bool(layer.mask[layer.index(Vector2i(48,36))])!=in_box,"camadas entre caixas")
	# Uma caixa fechada contendo outra não expõe um vão ao exterior.
	var outer := BoxMesh.new()
	outer.size = Vector3.ONE*1.5
	var nested := outer.get_faces()
	nested.append_array(box.get_faces())
	var hull := Guide.new()
	check(hull.configure(nested),"casca dupla")
	for direction: Vector3 in Probe.AXES:
		var spans := hull.occlusion(probe.point,direction,Vector4.ZERO)
		check(spans.size()==1 and Guide.masked(spans,0.) and Guide.masked(spans,.63),
			"casca dupla permanece fechada")


func _flat_edges() -> void:
	var guide := Guide.new()
	var p := Vector3(.013,0.,-.017)
	var foil := PlaneMesh.new()
	check(guide.configure(foil.get_faces()) and guide.occlusion(p,Vector3.UP,Vector4.ZERO,.02).is_empty(),
		"uma placa sem espessura não forma um volume oculto")
	var box := BoxMesh.new()
	box.size = Vector3(2.4,.12,1.2)
	var solver := preload("res://sim/mesh_aero.gd").new()
	check(solver.configure(box.get_faces()),"parede plana alinhada à grade")
	var t := Mount.new()
	t.mount(solver,30.,Vector3.ZERO,2.4)
	t.evaluate()
	var probe := Probe.new()
	probe.point = p
	probe.width = .96
	probe.sample(t)
	var s := Section.new()
	s.begin(t,p,probe.width,0)
	s.advance(Section.W)
	for i in Probe.COUNT:
		var air := absi(i-Probe.HALF)>=3
		check(bool(probe.visible[i])==air and bool(s.mask[s.index(Vector2i(48,48-i))])==air,
			"sonda e corte concordam nas faces da placa "+str(i))
	var spans := solver.surface.occlusion(p,Vector3.UP,Vector4.ZERO,.02)
	check(Guide.masked(spans,-.0599) and Guide.masked(spans,.0599),"0,1 mm para dentro permanece sólido")


func _split_columns() -> void:
	var solver := preload("res://sim/mesh_aero.gd").new()
	check(solver.configure(BoxMesh.new().get_faces()),"corpo do ensaio fracionado")
	var b := Mount.new()
	b.mount(solver,30.,Vector3.ZERO,1.)
	b.set_drive(Mount.SINGLE_JET)
	b.equilibrate()
	var original := Section.new()
	var partial := Section.new()
	var second := Section.new()
	original.begin(b,Vector3.ZERO,2.,2)
	check(original.advance(Section.W) and original.samples>0 and original.samples<Section.W*Section.H,
		"planta com ar e sólido")
	partial.begin(b,Vector3.UP,2.,2)
	check(not partial.advance(1,4) and partial.progress==0 and partial.samples==4,"interromper dentro da primeira coluna")
	partial.begin(b,Vector3.ZERO,2.,2)
	second.begin(b,Vector3.ZERO,2.,2)
	for i in 12: partial.advance(1,4)
	check(partial.progress==0 and second.progress==0,"nenhuma coluna inteiramente pronta")
	partial.advance(1,4)
	check(partial.progress==1 and second.progress==0,"a linha 49 fecha só a primeira coluna")
	for i in Section.W*Section.H:
		if partial.advance(1,4): break
		if second.progress<Section.W: second.advance(1,7)
	for s in [partial,second]:
		check(s.progress==Section.W and s.samples==original.samples and s.mask==original.mask and
			s.flow==original.flow and s.density==original.density and s.limits==original.limits,
			"cortes simultâneos com a mesma máscara, velocidades, densidades e escalas")


func _surface() -> void:
	var t := Mount.new()
	t.preset(5)
	var probe := Probe.new()
	probe.place(t)
	var plane := LabSkin.Trainer.new()
	root.add_child(plane)
	var skin := LabSkin.new()
	# O índice do túnel é extraído da asa íntegra antes de aplicar o
	# recorte de cada ensaio. Isso permite fechar e deslocar a abertura.
	skin.extract(plane)
	plane.sync(t.f,0.,false)
	var guide := skin.assemble(skin.poses(plane))
	var s := Section.new()
	for angle in [6.,-18.]:
		t.incidence = deg_to_rad(angle)
		t.evaluate()
		var fixed := t.snapshot()
		probe.sample(t,guide)
		for mode in 3:
			s.begin(t,probe.point,probe.width,mode,guide)
			check(not s.advance(7) and s.progress==7,"avançar parcialmente")
			while not s.advance(17): pass
			check(s.samples>0 and s.samples<Section.W*Section.H,"superfície e abertura")
			var k := s.index(Section.MID)
			check(s.position(48,24)==probe.point and s.mask[k] and s.flow[k]==probe.velocity,"mira no centro")
			check(s.quantity(k,1)*angle>0.,"inversão do jato")
			check(absf(s.quantity(k,2)-probe.pressure)<.001,"pressão dinâmica")
			if mode!=2:
				for i in Probe.COUNT:
					k = s.index(Vector2i(48,48-i))
					check(s.mask[k]==probe.visible[i] and s.flow[k].distance_to(probe.samples[i])<.0001,"perfil vertical")
			var original := s.flow.duplicate()
			var mask := s.mask.duplicate()
			s.begin(t,probe.point,probe.width,mode,guide)
			check(s.advance(Section.W) and s.flow==original and s.mask==mask,"fracionamento determinístico")
		check(t.snapshot()==fixed,"corte não altera a balança")
	t.set_hole(0.)
	t.evaluate()
	s.begin(t,probe.point,probe.width,0,guide)
	s.advance(Section.W)
	check(not s.mask[s.index(Section.MID)],"fechar o furo oculta a passagem")
	t.set_drive(Mount.BARE)
	t.speed = 0.
	t.evaluate()
	s.begin(t,Vector3.UP*5.,1.,0,guide)
	s.advance(Section.W)
	check(s.samples==Section.W*Section.H and s.limits[0]==Vector2.ZERO and s.bounds(0).y>0.,"ar parado")
	plane.free()
