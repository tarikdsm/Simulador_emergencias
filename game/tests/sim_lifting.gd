# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Verifica a linha de Prandtl com um carregamento elíptico conhecido
## e a resposta da montagem articulada fora da cena.
const Span := preload("res://sim/span_loading.gd")
const Line := preload("res://sim/lifting_line.gd")
const Model := preload("res://aircraft/lab_model.gd")
const Tunnel := preload("res://sim/tunnel.gd")
const Scan := preload("res://sim/tunnel_scan.gd")
const Flow := preload("res://sim/flow_field.gd")
const GLIDER := "res://art/plane/planador.glb"
const TEST_WIND := Vector3(0.,3.345,31.825)
const DENSITY := 1.225
var checks := 0
var failures := 0


func _initialize() -> void:
	_ellipse()
	_glider()
	_schema()
	print("LIFTING checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<=12: printerr("FAIL ",label)


func _ellipse() -> void:
	var largest_l := 0.
	var largest_d := 0.
	for aspect in [4.,7.,10.,20.,30.]:
		for taper in [1.,.6,.3]:
			var s := Span.new()
			s.span = 10.
			s.chords = Vector2(1.,taper)*(2.*s.span/(aspect*(1.+taper)))
			s.lift_slope = TAU
			s.cl_max = 2.
			_check(s.prepare(),"inversão da matriz")
			# Solução fabricada com apenas A₁. Variar α₀(y) impõe Γ elíptica
			# numa asa trapezoidal. Descontar o termo viscoso de perfil.
			var target := .45
			var a1 := target/(PI*s.aspect)
			var viscous := 0.
			for i in s.N:
				var theta := (i+1.)*PI/(s.N+1.)
				var cl := 4.*s.span*a1*sin(theta)/s._chord[i]
				s._zero[i] = -(cl/s.lift_slope+a1)
				viscous += s._weight[i]*.006*cl*cl
			var result: Array[Dictionary] = []
			var lift := s.loads(Vector3.BACK,0.,Vector4.ZERO,result)
			var drag: float = result[0].force.z+result[1].force.z-viscous
			var expected := target*target/(PI*s.aspect)
			var err_l := absf(lift/(target*s.area)-1.)
			var err_d := absf(drag/(expected*s.area)-1.)
			_check(err_l<1.e-9 and err_d<.00001,"carga e arrasto elípticos")
			largest_l = maxf(largest_l,err_l)
			largest_d = maxf(largest_d,err_d)
	print("ELLIPSE 15 plantas, erros relativos máximos |L|=%.15f |Di|=%.10f" % [largest_l,largest_d])


func _glider() -> void:
	var model := Model.new()
	var ok := model.load_glb(GLIDER)
	_check(ok and model.lifting!=null,"planador com ficha")
	if not ok or not model.lifting:
		model.free()
		return
	var line := model.lifting
	var t := Tunnel.new()
	t.mount(model.solver,model.mass_kg,model.cg_local,model.diameter,line)
	_check(t.mass==245. and t.cg.distance_to(Vector3(0.,-.6045,-1.228359))<.00001,"massa e centro")
	_check(absf(t.ref_area-15.595677)<.00001 and absf(t.ref_length-1.333690)<.00001,"área e corda")
	t.speed = 32.
	t.elevator = 0.
	t.incidence = deg_to_rad(6.)
	t.evaluate()
	var force := t.force
	var torque := t.moment
	var center := t.cg
	var ref := t.snapshot()
	var geometry := Flow.new()
	geometry.configure(t)
	_check(geometry.guide!=null and geometry._a.size()==12,"malha e vórtices das duas semiasas e da cauda")
	_check(t.cl>.55 and t.cl<.61 and t.cd>.027 and t.cd<.035 and t.moment.x<0.,"regime linear e estabilidade longitudinal")
	_check(absf(t.side)<.001 and absf(t.moment.z)<.01 and absf(t.moment.y)<.001,"simetria longitudinal")
	_check(t.force==line.force and t.points.size()==6,"cargas sem duplicação de pressões")
	print("GLIDER h=1500 m V=32 m/s alfa=6 graus CL=%.6f CD=%.6f L=%.3f D=%.3f M=%.3f" % [t.cl,t.cd,t.lift,t.drag,t.moment.x])
	var sum_f := Vector3.ZERO
	var sum_m := Vector3.ZERO
	for p in t.points:
		sum_f += p.force
		sum_m += (p.arm-t.cg).cross(p.force)+p.couple
	_check(sum_f==force and torque.distance_to(sum_m)<.005,"força e momento dos vetores no CG")
	var delta := Vector3(.12,.03,.5)
	t.cg += delta
	t.evaluate()
	_check(t.force==force and t.moment.distance_to(torque-delta.cross(force))<.002,"transporte do momento")
	t.cg = center
	t.speed *= 2.
	t.evaluate()
	_check(t.force==4.*force and t.moment==4.*torque,"pressão dinâmica proporcional ao quadrado da velocidade")
	t.speed = 32.
	t.evaluate()
	var scan := Scan.new()
	scan.begin(t)
	_check(scan.probe.lifting!=line and scan.advance(100) and scan.samples.size()==81,"polar em meia unidade de grau")
	_check(scan.samples[40].lift_n==ref.lift_n and scan.samples[40].drag_n==ref.drag_n and t.snapshot()==ref,"polar independente")
	_check(scan.samples[60].lift_n>scan.samples[80].lift_n and scan.samples[60].drag_n<scan.samples[80].drag_n,"separação")
	for sign_ in [-1.,1.]:
		line.evaluate(t.wind,t.rho,Vector4(sign_,0.,0.,0.))
		_check((line.moment-center.cross(line.force)).z*sign_<-1000.,"sinal do aileron")
		line.evaluate(t.wind,t.rho,Vector4(0.,sign_,0.,0.))
		_check((line.moment-center.cross(line.force)-torque).x*sign_>1000.,"sinal do profundor")
		line.evaluate(t.wind,t.rho,Vector4(0.,0.,sign_,0.))
		_check((line.moment-center.cross(line.force)).y*sign_<-1000.,"sinal do leme")
	line.evaluate(t.wind,t.rho,Vector4(0.,0.,0.,.35))
	_check(line.force.y>force.y and line.force.dot(t.wind)>force.dot(t.wind),"flaps aumentam carga e arrasto")
	var choice := Vector4(.41,-.15,.22,.18)
	_crosswind(line)
	_inputs(line,choice)
	_mount_axes(model,line,choice)
	for angle in range(-180,181,3):
		for azimuth in [-105.,-90.,-5.,0.,45.,95.]:
			var a := deg_to_rad(angle)
			var z := deg_to_rad(azimuth)
			var wind := 45.*Vector3(sin(z)*cos(a),sin(a),cos(z)*cos(a))
			line.evaluate(wind,1.225,choice)
			_check(line.force.is_finite() and line.moment.is_finite() and line.force.dot(wind)>=0.,"arrasto dissipativo em toda a volta")
	line.evaluate(Vector3.ZERO,1.225,choice)
	_check(line.force==Vector3.ZERO and line.moment==Vector3.ZERO,"sem vento")
	line.evaluate(t.wind,t.rho,choice)
	var rot := Basis(Vector3.UP,PI/2.)
	_check(model.load_geometry(GLIDER,.5,rot) and model.lifting!=line,"remontagem")
	var small := model.lifting
	small.evaluate(rot*t.wind,t.rho,choice)
	_check(small.cg.distance_to(.5*(rot*center))<1.e-5 and small.mass==245.,"massa não é inferida da escala")
	_check(small.force.distance_to(.25*(rot*line.force))<.01,"rotação e escala da força")
	_check(small.moment.distance_to(.125*(rot*line.moment))<.01,"rotação e escala do momento")
	model.make_canopy()
	t.mount(model.solver,model.mass_kg,model.cg_local,model.diameter,model.lifting)
	_check(not model.lifting and not t.lifting and t.generic!=null,"paraquedas volta à balança por painéis")
	model.free()


## Azimute positivo significa vento vindo da direita. A força da deriva
## deve apontar para −X, com momento em −Y e deflexão de ar em +X.
func _crosswind(line: Line) -> void:
	for deg in [.1,10.,35.,75.,89.999,90.,90.001,105.,155.,179.999]:
		var air := Vector3.BACK.rotated(Vector3.DOWN,deg_to_rad(deg))*32.
		line.evaluate(air,DENSITY,Vector4.ZERO)
		var fin := line.points[4]
		var force: Vector3 = fin.force
		var torque: Vector3 = fin.moment-line.cg.cross(force)
		_check(force.x<0. and torque.y<0.,"vento pela direita e sinal da deriva")
		var delta := Vector3(.12,.27,.51)
		var moved: Vector3 = (fin.arm-line.cg-delta).cross(force)+fin.couple
		_check(moved.distance_to(torque-delta.cross(force))<.005,"braço da deriva")
		line.evaluate(air*Vector3(-1,1,1),DENSITY,Vector4.ZERO)
		var mirrored: Vector3 = line.points[4].force
		_check(mirrored.distance_to(force*Vector3(-1,1,1))<.001,"simetria da deriva")
	line.evaluate(Vector3.BACK*32.,DENSITY,Vector4(0.,0.,1.,0.))
	_check(line.points[4].force.x<0. and line.points[4].normal_load>0.,"leme e sinal da circulação")


func _inputs(line: Line, command: Vector4) -> void:
	line.evaluate(TEST_WIND,DENSITY,command)
	var f := line.force
	var m := line.moment
	for rho: float in [0.,.15,.65,1.225,2.45,3.484]:
		line.evaluate(TEST_WIND,rho,command)
		_check(line.force.distance_to(f*(rho/DENSITY))<.01 and line.moment.distance_to(m*(rho/DENSITY))<.01,"densidade e q")
	for bad in [-1.,INF,NAN]:
		line.evaluate(TEST_WIND,bad,command)
		_check(line.points.is_empty() and line.force==Vector3.ZERO and line.moment==Vector3.ZERO,"densidade inválida")
		line.evaluate(TEST_WIND,DENSITY,command)
		_check(line.force==f and line.moment==m,"recuperar medição após rejeição")
	line.evaluate(TEST_WIND,DENSITY,Vector4(0.,NAN,0.,0.))
	_check(line.points.is_empty() and line.force==Vector3.ZERO,"comando não finito")
	line.evaluate(Vector3(INF,0.,0.),DENSITY,command)
	_check(line.points.is_empty() and line.force==Vector3.ZERO,"vento não finito")
	for stop: Vector4 in [Vector4(1.,-1.,1.,0.),Vector4(-1.,1.,-1.,deg_to_rad(35.))]:
		line.evaluate(TEST_WIND,DENSITY,stop)
		f = line.force
		m = line.moment
		line.evaluate(TEST_WIND,DENSITY,stop*2.-Vector4(0.,0.,0.,.1))
		_check(line.force==f and line.moment==m,"restringir ao batente visual")


func _mount_axes(model: Model, line: Line, command: Vector4) -> void:
	var rotations: Array[Basis] = []
	var axes := [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]
	for x: Vector3 in axes:
		for y: Vector3 in axes:
			if x.dot(y)==0.: rotations.append(Basis(x,y,x.cross(y)))
	rotations.append(Basis(Vector3.UP,PI*.25))
	rotations.append(Basis(Vector3.RIGHT,PI*.25))
	rotations.append(Basis(Vector3(1.,3.,2.).normalized(),.55))
	var hinge: Vector3 = model._rig.hinges()[0].point
	line.evaluate(TEST_WIND,DENSITY,command)
	for i in rotations.size():
		var rot := rotations[i]
		var ok := model.load_geometry(GLIDER,1.,rot)
		_check(ok,"rotação da montagem")
		if not ok: continue
		var shifted: Vector3 = model._rig.hinges()[0].point-rot*hinge
		var mounted := model.lifting
		mounted.evaluate(rot*TEST_WIND,DENSITY,command)
		_check(mounted.cg.distance_to(rot*line.cg+shifted)<.00001,"mesma translação do CG e da dobradiça")
		_check(mounted.force.distance_to(rot*line.force)<.02,"força rotacionada")
		var expected := rot*line.moment+shifted.cross(mounted.force)
		_check(mounted.moment.distance_to(expected)<.03,"torque transportado à origem da caixa")
		if i<24:
			_check(mounted.force==rot*line.force and mounted.moment==rot*line.moment,"troca de eixos exata")


func _roll(line: Line) -> float:
	line.evaluate(TEST_WIND,DENSITY,Vector4(.05,0.,0.,0.))
	return (line.moment-line.cg.cross(line.force)).z


func _bands(line: Line, spec: Dictionary, hinges: Array[Dictionary]) -> void:
	for foil in line.surfaces:
		for band in foil.controls:
			var sum_ := 0.
			var total := 0.
			for j in foil.HALF:
				sum_ += band.coverage[j]*foil._weight[foil.HALF+j]
				total += foil._weight[foil.HALF+j]
			var c := foil.chords
			var first := lerpf(c.x,c.y,band.first)
			var last := lerpf(c.x,c.y,band.last)
			var expected: float = (band.last-band.first)*(first+last)/(c.x+c.y)
			_check(absf(sum_/total-expected)<.0000001,"fração de área por comando")
	var d := spec.duplicate(true)
	var fixture := Line.new()
	var roll := 0.
	for section in [[.06,.14],[.63,.65],[.999,1.],[.4999,.962],[.5001,.962]]:
		d.surfaces[0].controls[0].span = section
		_check(fixture.setup(d,1.,Basis.IDENTITY,hinges,12.),"faixa parcial")
		var current := _roll(fixture)
		_check(current<-.1,"faixa entre estações atua no rolamento")
		if section[0]==.5001: _check(absf(current-roll)<.5,"borda deslocada 1,2 mm")
		roll = current
	for sign_ in [-1.,1.]:
		var one: Array[Dictionary] = []
		for joint in hinges:
			if joint.channel=="aileron" and joint.point.x*sign_>0.: continue
			one.append(joint)
		_check(fixture.setup(spec,1.,Basis.IDENTITY,one,12.) and _roll(fixture)<-100.,"aileron único")
		var gain: Vector2 = fixture.surfaces[0].controls[0].gain
		_check(gain[int(sign_>0.)]==0. and gain[int(sign_<0.)]!=0.,"sem comando artificial no lado oposto")


func _schema() -> void:
	var raw := FileAccess.get_file_as_bytes(GLIDER)
	var doc: Dictionary = JSON.parse_string(raw.slice(20,20+raw.decode_u32(12)).get_string_from_utf8())
	var spec: Dictionary = doc.asset.extras.sdv_aero
	var model := Model.new()
	if not model.load_glb(GLIDER):
		_check(false,"ficha de referência")
		model.free()
		return
	var hinges := model._rig.hinges()
	var line := Line.new()
	_check(line.setup(spec,1.,Basis.IDENTITY,hinges,12.),"ficha v1")
	_bands(line,spec,hinges)
	for key in ["mass_kg","cg","body_cd_area","version","surfaces"]:
		for invalid in [null,[],{},0.,"0",INF]:
			var bad := spec.duplicate(true)
			bad[key] = invalid
			_check(not line.setup(bad,1.,Basis.IDENTITY,hinges,12.) and not line.error.is_empty(),"campo "+key)
	for key in spec.surfaces[0]:
		for invalid in [null,"0",INF,[-2.]]:
			var bad := spec.duplicate(true)
			bad.surfaces[0][key] = invalid
			_check(not line.setup(bad,1.,Basis.IDENTITY,hinges,12.),"perfil "+key)
	for band in [{"span":[1.,0.]},{"channel":"wheel"},{"effectiveness":-1.}]:
		var bad := spec.duplicate(true)
		bad.surfaces[0].controls[0].merge(band,true)
		_check(not line.setup(bad,1.,Basis.IDENTITY,hinges,12.),"comando inválido")
	_check(not line.setup(spec,1.,Basis.IDENTITY,[],12.),"exige a articulação declarada")
	_check(line.mass==245. and line.surfaces.size()==3,"ficha ruim preserva o modelo")
	model.free()
