# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Gás quente, máscara das carenagens e balanço das bocas dos motores.
const Lab := preload("res://sim/tunnel.gd")
const Probe := preload("res://sim/flow_probe.gd")
const Slice := preload("res://sim/flow_slice.gd")
const Volume := preload("res://sim/flow_volume.gd")
var checks := 0
var failures := 0


func check(ok: bool,what: String) -> void:
	checks += 1
	if ok: return
	if failures<10: printerr("FAIL ",what)
	failures += 1


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_confluence()
	_masks()
	if "--mix" in args:
		quit(int(failures>0))
		return
	_case("parado",0,0.)
	_case("admissão",0,0.,true)
	_stopped()
	if "--matrix" in args:
		_case("frente",1,60.)
		_case("cauda",2,60.,false,0.,0.,180.)
		_case("oblíquo",0,45.,false,15.,-21.,32.)
		_case("lateral",1,45.,false,0.,0.,90.,.003)
		_case("grande",2,0.,false,0.,0.,0.,.018)
		_case("entrada",1,42.,true,12.,23.)
		_case("ambas",0,20.,true,0.,0.,0.,.018,true)
		_case("duplo",0,50.,false,-7.,7.,-62.,.012,false,true)
	print("JET_VOLUME checks=%d failures=%d" % [checks,failures])
	quit(int(failures>0))


func _confluence() -> void:
	# Os eixos das instalações convergem longe da carenagem. Não
	# existe um motor prioritário onde os gases das duas esteiras se misturam.
	var b := Lab.new()
	b.set_drive(b.TWIN_JET)
	b.speed = 0.
	b.throttle = 1.
	b.throttle_r = 1.
	b.jet_span = .8
	b.jets[0].aim(0.,deg_to_rad(-19.))
	b.jets[1].aim(0.,deg_to_rad(19.))
	b.equilibrate()
	var field := Slice.Field.new()
	field.configure(b)
	var center := (b.jets[0].arm+b.jets[1].arm)*.5+Vector3.BACK*b.jet_span/tan(deg_to_rad(19.))
	var bias := field.velocity(center)
	check(absf(bias.x)<.0001 and bias.z>30.,"simetria dos jatos convergentes")
	b.jets[0].turbine_limit_k = 1020.
	b.jets[1].turbine_limit_k = 1490.
	b.jets[1].area_m2 = .013
	b.throttle_r = .85
	b.equilibrate()
	field.configure(b)
	var swap := Slice.Field.new()
	swap.configure(b)
	swap.pods.reverse()
	var worst := 0.
	var rho_error := 0.
	var count := 0
	var invalid := 0
	var vlim := maxf(field.pods[0].speed,field.pods[1].speed)
	var rmin := minf(field.pods[0].exit_rho,field.pods[1].exit_rho)
	for i in range(-8,9):
		for j in range(-6,7):
			for k in range(-9,10):
				var point := center+Vector3(i,j,k)*.05
				if minf(field.pods[0].fraction(point),field.pods[1].fraction(point))<=0.: continue
				var rho := field.density(point)
				var v := field.velocity(point)
				if rho<rmin or rho>b.rho or v.length()>vlim+.001 or not v.is_finite(): invalid += 1
				rho_error = maxf(rho_error,absf(swap.density(point)-rho))
				worst = maxf(worst,v.distance_to(swap.velocity(point)))
				count += 1
	print("MIXED count=",count," symmetric=",bias," order_ms=",worst," order_rho=",rho_error)
	check(count>300 and invalid==0,"limites da mistura")
	check(worst<.0001 and rho_error<1.e-10,"permutar motores")


func _masks() -> void:
	# Grade curta com o plano do bocal exatamente entre duas camadas.
	var b := Lab.new()
	b.set_drive(b.SINGLE_JET)
	var p := Probe.new()
	p.place(b,-1)
	var s := Slice.new()
	s.begin(b,p.point,p.width,0)
	var pod := s.field.pods[0]
	var v := Volume.new(s)
	var g := v.grid
	var h := s.step
	check(g.create(Vector3i.ONE*13,Vector3.ONE*h),"grade curta do bocal")
	v.origin = pod.outlet-Vector3(6.,6.,6.5)*h
	g.ambient_rho = b.rho
	for z in g.n.z:
		for y in g.n.y:
			for x in g.n.x:
				if pod.inside(v.origin+Vector3(x,y,z)*h): g.cell[g.index(x,y,z)] = 0
	g._connected()
	var clear := Volume.Port.new()
	clear.impose(g,v.origin,pod,true)
	check(clear.resolved and clear.ids.size()==37,"boca inteira e centrada")
	var plate := Slice.Surface.new()
	var q := pod.outlet+Vector3(.25,0.,.25)*h
	var a := q-Vector3.UP*.1
	var d := q+Vector3.UP*.1
	var c := d+Vector3.RIGHT*.1
	var e := a+Vector3.RIGHT*.1
	check(plate.configure(PackedVector3Array([a,e,c,c,d,a])),"placa fina parcial")
	g.w.fill(0.)
	var half := Volume.Port.new()
	half.impose(g,v.origin,pod,true,plate)
	half.measure(g)
	check(half.blocked and not half.resolved and half.ids.size()==22,"não reabrir ligação através de chapa")
	check(absf(half.measured_kg_s/half.expected_kg_s-22./37.)<.000001,"não concentrar a vazão sobre a parte livre")
	v.source.field.pods.append(pod)
	v._ports()
	check(v.error.contains("sobrepostas"),"duas bocas na mesma face ficam sem resultado")
	var partial := Volume.Port.new()
	partial.impose(g,v.origin+Vector3.RIGHT*5.*h,pod,true)
	check(partial.intersects and not partial.resolved and partial.clipped,"bocal cortado pelo limite do volume")
	var h2 := Vector3.ONE*(4./48.)
	check(g.create(Vector3i.ONE*13,h2),"grade grosseira")
	var coarse := Volume.Port.new()
	var pos := pod.outlet-Vector3(6.,6.,6.5)*h2
	g.cell[g.index(6,6,6)] = 0
	coarse.impose(g,pos,pod,true)
	check(coarse.intersects and not coarse.clipped and not coarse.blocked and
		not coarse.resolved and coarse.ids.size()==1,"bocal com uma só face")


func _case(tag: String,plane: int,wind: float,intake := false,tilt := 0.,yaw := 0.,azimuth := 0.,area := .008,both := false,twin := false) -> void:
	var b := Lab.new()
	b.set_drive(b.TWIN_JET if twin else b.SINGLE_JET)
	b.speed = wind
	b.incidence = 0.
	b.azimuth = deg_to_rad(azimuth)
	b.altitude = 0.
	b.throttle = 1.
	b.throttle_r = .75
	var j := b.jets[-1]
	j.aim(deg_to_rad(tilt),deg_to_rad(yaw))
	j.area_m2 = area
	b.equilibrate()
	var original := b.snapshot()
	var probe := Probe.new()
	probe.place(b,(-3 if twin else -2) if intake else -1)
	probe.sample(b)
	var pod := probe.field.pods[-1]
	var s := Slice.new()
	var center := pod.center if both else probe.point
	var width := 2. if both else probe.width
	s.begin(b,center,width,plane)
	s.advance(Slice.W)
	var t := Time.get_ticks_msec()
	var vol := Volume.new(s)
	vol.run()
	check(vol.result!=null,tag+" "+vol.error)
	if not vol.result: return
	var g := vol.grid
	var k := s.index(Slice.MID)
	var v := vol.result.flow[k]
	var target := j.air_kg_s/(b.rho*PI*pod.inlet_radius*pod.inlet_radius) if intake else j.exit_ms
	var worst := 0.
	for layer in vol.sections: worst = maxf(worst,layer.limits[0].y)
	print(tag," T=",Time.get_ticks_msec()-t," ms h=",g.dx," blocked=",g.blocked," v0=",s.flow[k]," v=",v,
		" axis=",v.dot(pod.axis)," expected=",target," max=",worst," rho=",vol.result.density_at(k),
		" residual=",g.residual/g.reference," error=",g.flux_error*b.rho," kg/s")
	check(g.residual/g.reference<.0001,tag+" continuidade")
	check(original==b.snapshot(),tag+" posição e balança")
	check(vol.ports.size()==(2 if both else 1),tag+" número de bocas")
	var balance := 0.
	for port in vol.ports:
		print("  ",("bocal" if port.outlet else "admissão")," faces=",port.ids.size()," A=",port.projected_m2,
			" M=",port.measured_kg_s," alvo=",port.expected_kg_s," integral=",port.resolved)
		balance += port.measured_kg_s if port.outlet else -port.measured_kg_s
		check(port.resolved,tag+" abertura inteira")
		check(absf(port.measured_kg_s-port.expected_kg_s)<.000001,tag+" massa")
	var crossings := 0
	for path in vol.lines.paths:
		for i in range(1,path.size()):
			var a := Vector3(path[i-1].x,path[i-1].y,path[i-1].z)
			var c := Vector3(path[i].x,path[i].y,path[i].z)
			for item in s.field.pods:
				if item.crosses(a,c): crossings += 1
	check(crossings==0,tag+" linha atravessa a carenagem")
	if not intake: check(vol.lines.kinds.count(Slice.Field.WAKE)==9,tag+" nove linhas de saída")
	if not both:
		check(s.mask[k] and vol.result.mask[k],tag+" sonda livre")
		check(s.density_at(k)==vol.result.density_at(k),tag+" densidade prescrita")
		if not intake: check(absf(s.density_at(k)-pod.exit_rho)<.00001,tag+" gás quente")
		if not intake and tilt==0. and yaw==0.:
			check(absf(v.dot(pod.axis)/target-1.)<.1,tag+" escoamento no núcleo")
	else:
		check(not vol.result.mask[k],tag+" cápsula fechada")
		check(absf(balance-j.fuel_kg_s)<.000001,tag+" diferença das duas vazões é o combustível")


func _stopped() -> void:
	var b := Lab.new()
	b.set_drive(b.SINGLE_JET)
	b.speed = 0.
	b.ignition = false
	b.equilibrate()
	var probe := Probe.new()
	probe.place(b,-1)
	var s := Slice.new()
	s.begin(b,probe.point,probe.width,0)
	s.advance(Slice.W)
	var vol := Volume.new(s)
	vol.run()
	check(vol.result!=null and vol.grid.blocked>0,"carenagem com motor parado")
	check(vol.ports.is_empty() and vol.lines.kinds.is_empty(),"motor parado sem esteira")
	check(vol.max_speed==0. and vol.grid.iterations==0,"motor parado sem corrente espúria")
