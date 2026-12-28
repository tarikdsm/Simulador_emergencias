extends Node3D
## Fixed, collidable landmarks and near-ground detail in Serra do Vento.

const Props = preload("res://world/props.gd")
const Region = preload("res://world/region.gd")
const FARMS = preload("res://world/homesteads.gd")
const Meadow = preload("res://world/meadow.gd")
const BONE := Color("cfc7af")
const POST := Color("79796f")
const TEAL := Color("24535a")
const RUBBER := Color("22282a")
const METAL := Color("676e6c")
const WHITE := Color("e1dfcb")
const ORANGE := Color("d45122")
const GLASS := Color("29434b")
const YELLOW := Color("e5ad32")

var env: Region
var props := Props.new()
var detail := Props.new()
var windsock := Node3D.new()
var blinkers: Array[MeshInstance3D] = []
var grass
var clock := 0.0
var approach := preload("res://world/approach.gd").new()


func build(region: Region, heights: Texture2D = null, forest = null) -> void:
	env = region
	_markers()
	_airfield()
	preload("res://world/club.gd").new().build(self, region, detail)
	_beacon()
	_bridge()
	props.flush(self, 7100.)
	detail.flush(self, 1300.)
	var farm_sites := FARMS.new().build(self, region, forest)
	if DisplayServer.get_name() != "headless":
		grass = Meadow.new()
		add_child(grass)
		grass.build(region,heights,farm_sites)


func update_view(eye: Vector3, quality: int) -> void:
	if grass: grass.update_view(eye,quality)
	clock = env.clock
	var w := env.wind(windsock.position)
	windsock.rotation = Vector3(0, atan2(w.x,w.z) + 0.12 * sin(clock*2.1), lerpf(1.28,.12,clampf(w.length() / 6.0,0,1)))
	windsock.rotation.x = windsock.rotation.z + .036*sin(clock*4.)
	windsock.rotation.z = 0.0
	for beacon in blinkers:
		beacon.visible = fmod(clock, 1.7) < .52


func _markers() -> void:
	# Runway and taxi lights sit beyond the paved shoulders.
	for side in [-1.0,1.0]:
		for i in range(-600,601,50):
			if absi(i) == 500 and side > 0: continue
			var p := Vector3(side*16.45,.16,i)
			detail.part(p,Vector3(.2,.32,.2),POST)
			detail.part(p+Vector3.UP*.22,Vector3(.24,.16,.27), Color("ffeba2") if i < -300 else WHITE, Vector3.ZERO,Props.LIGHT)
		for i in range(-12,13,3):
			detail.part(Vector3(i,.16,side*604.),Vector3(.28,.18,.28),Color("4df38f"),Vector3.ZERO,Props.LIGHT)
		for i in range(-475,485,50):
			if side > 0 and i>40 and i<411: continue
			detail.part(Vector3(57+side*6.35,.19,i),Vector3(.18,.25,.18),Color("2384bf"),Vector3.ZERO,Props.LIGHT)
		for i in range(7):
			var p := Vector3(0,.28,side*(616+i*14))
			detail.part(p,Vector3(5.6,.09,.09),METAL)
			for j in [-2,0,2]:
				detail.part(p+Vector3(j,.06,0),Vector3(.34,.14,.17),Color("fff0bc"),Vector3.ZERO,Props.LIGHT)
		for sign_x in [-1,1]:
			for point in [Vector3(-3650,115.,1570),Vector3(2120,168.,-260)]:
				var r := 440. if point.x < 0 else 385.
				for j in range(-4,5):
					var offset := Vector3(15.2*sign_x,.25,r*j*.25)
					if side > 0: props.part(point+offset, Vector3(.82,.55,2.3),WHITE)
		_sign(Vector3(24,.66,side*516.), "36" if side > 0 else "18", "A" if side>0 else "B")
	add_child(approach)
	approach.build(detail)


func _sign(p: Vector3, number: String, letter: String) -> void:
	var yaw := 0.0 if p.z > 0. else PI
	detail.place(p,yaw)
	detail.part(Vector3.ZERO,Vector3(3.8,1.,.22), RUBBER)
	detail.part(Vector3(-.65,0,0),Vector3(2.35,.92,.26),Color("b32117"))
	_label(p+Basis(Vector3.UP,yaw)*Vector3(-.65,0,.15), number, .62, yaw)
	_label(p+Basis(Vector3.UP,yaw)*Vector3(1.18,0,.15), letter, .62, yaw, YELLOW)
	for sign_x in [-1,1]: detail.post(1.22*sign_x,0,.055,.38,METAL,-.66)
	detail.place(Vector3.ZERO)


func _label(p: Vector3, text: String, height: float, yaw: float, color := WHITE) -> void:
	var label := Label3D.new()
	label.font = preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
	label.text = text
	label.font_size = 96
	label.pixel_size = height / 74.
	label.outline_size = 0
	label.modulate = color
	label.position = p
	label.rotation.y = yaw
	label.double_sided = false
	label.visibility_range_end = 670.
	add_child(label)


func _airfield() -> void:
	for number in 4:
		_hangar(Vector3(168,0,102+51*number),number)
	var center := Vector3(169,0,332)
	props.place(center,-PI/2)
	detail.place(center,-PI/2)
	props.part(Vector3(0,2.3,0),Vector3(43,4.6,19),BONE)
	props.part(Vector3(0,4.51,1),Vector3(45,.43,25),TEAL)
	props.part(Vector3(0,.42,1),Vector3(43.4,.85,20),TEAL)
	props.part(Vector3(0,2.48,9.55),Vector3(40,2.51,.14),GLASS,Vector3.ZERO,Props.GLASS)
	props.part(Vector3(0,4.19,12.6),Vector3(45,1.22,.84),TEAL)
	props.part(Vector3(0,3.59,12.65),Vector3(45,.09,.89),ORANGE)
	_label(center+Vector3(-13.05,4.19,0),"AEROCLUBE   •   SERRA DO VENTO",.79,-PI/2)
	# Landside entrance, colonnade, louvres and rain gutters.
	for i in range(-4,5):
		var x := float(i)*4.61
		detail.part(Vector3(x,2.32,-9.571),Vector3(3.73,2.04,.164),TEAL)
		detail.part(Vector3(x,2.32,-9.674),Vector3(3.51,1.88,.084),GLASS,Vector3.ZERO,Props.GLASS)
		detail.part(Vector3(x,1.16,-9.748),Vector3(3.98,.21,.47),WHITE)
		detail.part(Vector3(x,3.756,-9.9),Vector3(4.22,.131,1.19),POST)
		for j in [-1,0,1]:
			detail.part(Vector3(x+j*.887,2.3,-9.754),Vector3(.055,1.98,.056),BONE)
		if absi(i)==2:
			detail.part(Vector3(x,1.53,-9.908),Vector3(3.42,3.06,.211),TEAL)
			for sign_x in [-1,1]:
				detail.part(Vector3(x+.828*sign_x,1.79,-10.023),Vector3(1.541,2.396,.053),GLASS,Vector3.ZERO,Props.GLASS)
				detail.post(x+.128*sign_x,-10.11,.034,.724,METAL,1.1)
	for side in [-1.,1.]:
		for i in 4:
			var z := -6.64 + i*4.39
			detail.part(Vector3(21.573*side,2.45,z),Vector3(.171,2.012,3.55),TEAL)
			detail.part(Vector3(21.683*side,2.45,z),Vector3(.075,1.83,3.36),GLASS,Vector3.ZERO,Props.GLASS)
			detail.part(Vector3(21.72*side,2.45,z),Vector3(.054,1.84,.063),BONE)
			detail.part(Vector3(21.91*side,3.7,z),Vector3(1.12,.13,3.89),TEAL)
		for z in [-9.63,9.63]:
			detail.post(21.37*side,z,.073,4.42,METAL)
		detail.part(Vector3(side*20.7,4.98,0),Vector3(.27,.51,19.),TEAL)
	# Roof ventilation equipment grouped away from the lookout.
	for x in [11.5,14.1,16.7]:
		detail.part(Vector3(x,5.21,-4.17),Vector3(1.91,.94,2.71),WHITE)
		detail.post(x,-4.17,.723,.08,RUBBER,5.68)
		for j in range(-3,4):
			detail.part(Vector3(x+j*.169,5.78,-4.17),Vector3(.021,.021,1.22),METAL)
	detail.part(Vector3(0,3.654,-10.818),Vector3(15.,1.019,.294),TEAL)
	_label(center+Vector3(11.021,3.65,.0),"AEROCLUBE   •   ENTRADA",.682,PI/2)
	for i in range(-20,21,4):
		detail.part(Vector3(i,2.1,11.8),Vector3(.24,4.2,.24),WHITE)
		detail.part(Vector3(i,2.1,9.72),Vector3(.1,4.2,.11),METAL)
		detail.part(Vector3(i-1.87,.25,12.73),Vector3(1.9,.5,.31),POST)
		detail.part(Vector3(i-1.87,.57,12.73),Vector3(1.85,.17,.57),Color("835036"))
	env.obstacles.add_box(center+Vector3(0,2.3,0),Vector3(20.,4.7,43.),0.,&"terminal")
	# Lookout and radio room with a projecting glazed deck.
	for h in range(2):
		props.part(Vector3(-14,6.1+3*h,-.5),Vector3(8,3.25,8),WHITE)
		props.part(Vector3(-14,6.9+3*h,-.5),Vector3(8.1,.74,8.13),GLASS)
	props.part(Vector3(-14,10.95,-.5),Vector3(11.2,.48,11.2),TEAL)
	props.part(Vector3(-14,12.58,-.5),Vector3(9.8,2.8,9.8),GLASS,Vector3.ZERO,Props.GLASS)
	props.part(Vector3(-14,14.12,-.5),Vector3(11.3,.45,11.4),TEAL)
	props.part(Vector3(-14,14.3,-.5),Vector3(11.2,.13,11.4),BONE)
	for ix in range(-4,5,2):
		for side in [-1.0,1.0]:
			detail.part(Vector3(-14+ix,12.59,-.5+4.94*side),Vector3(.1,3,.11),POST)
			detail.part(Vector3(-14+side*4.94,12.59,-.5+ix),Vector3(.1,3,.11),POST)
	detail.post(-14,-.5,.054,5.1,WHITE,14.21)
	detail.post(-16,-1.7,.05,2.51,POST,14.21)
	props.place(Vector3.ZERO)
	detail.place(Vector3.ZERO)
	env.obstacles.add_box(center+Vector3(0,7,-14),Vector3(11,14.4,11),0.,&"tower")
	_blink(center+Vector3(.5,19.48,-14))
	# Fuel station, service vans and two long lines of perimeter fence.
	for dx in [0, 6]:
		props.post(137+dx,381,2.28,5.92,BONE)
		props.post(137+dx,381,2.31,.41,ORANGE,4.58)
		props.post(137+dx,381,2.31,.16,TEAL,3.92)
		detail.post(137+dx,381,.16,.56,METAL,5.9)
		env.obstacles.add_box(Vector3(137+dx,3,381),Vector3(4.52,6,4.52),0,&"tank")
	for i in range(5):
		_van(Vector3(142.,0.,271.+i*6.51),-.47,[ORANGE,WHITE,TEAL,METAL,BONE][i])
	for i in [0,2,3,4,7,8,9]:
		_van(Vector3(188.,0.,310.+i*3.12),PI*.5,[WHITE,ORANGE,TEAL,RUBBER,METAL,BONE][i%6])
	for i in range(4):
		_lamp(Vector3(148,0,69+i*86))
	for x in [-89,212]:
		for z in range(-665,661,5):
			if x > 0 and z in [345,350]: continue
			detail.part(Vector3(x,1,z),Vector3(.11,2.05,.11),POST)
			for y in [.55,1.12,1.86]:
				detail.part(Vector3(x,y,z+2.5),Vector3(.03,.026,5.),METAL)
		if x < 0:
			env.obstacles.add_box(Vector3(x,1,0),Vector3(.15,2.05,1330),0,&"fence")
		else:
			env.obstacles.add_box(Vector3(x,1,-160),Vector3(.15,2.05,1010),0,&"fence")
			env.obstacles.add_box(Vector3(x,1,510),Vector3(.15,2.05,310),0,&"fence")


func _hangar(p: Vector3, number: int) -> void:
	props.place(p,-PI/2)
	detail.place(p,-PI/2)
	var stripe := TEAL if number != 2 else Color("7e3f25")
	var paint := [Color("aeb4ad"), Color("c9bfa4"),Color("b1aaa1"),Color("98a9a6")]
	props.part(Vector3(0,4.5,0),Vector3(37,9.,33.),paint[number],Vector3.ZERO,Props.WALL)
	props.part(Vector3(0,1.15,0),Vector3(37.22,2.3,33.24),stripe)
	props.part(Vector3(0,7.67,0),Vector3(37.3,.93,33.33),GLASS,Vector3.ZERO,Props.GLASS)
	props.roof(37,33,9.,.81,3.24,Color("68716e") if number != 1 else Color("975637"))
	props.part(Vector3(0,3.5,16.67),Vector3(30.4,7.,.41), RUBBER)
	for i in range(6):
		var dx := -12.5 + 5 * i
		detail.part(Vector3(dx,3.44,16.91),Vector3(4.94,6.74,.18),stripe,Vector3.ZERO,Props.WALL)
		detail.part(Vector3(dx,4.95,17.02),Vector3(4.35,.88,.052),GLASS,Vector3.ZERO,Props.GLASS)
		detail.part(Vector3(dx,1.16,17.02),Vector3(4.93,.24,.058),BONE)
		for k in range(-3,4):
			detail.part(Vector3(dx+.646*k,4.95,17.06),Vector3(.059,1.,.066),METAL)
	for k in range(-3,4):
		for s in [-1,1]:
			detail.part(Vector3(18.56*s,4.48,k*4.8),Vector3(.21,9.0,.24),METAL)
			detail.part(Vector3(18.9*s,8.94,k*4.8),Vector3(.28,.33,.28),BONE)
			# Side-window mullions and upper rain pipe.
			detail.part(Vector3(18.677*s,7.63,k*4.8),Vector3(.08,1.28,.072),POST)
			detail.part(Vector3(18.94*s,8.79,k*4.8),Vector3(.184,.203,4.8),METAL)
			if absi(k)==3: detail.post(18.995*s,k*4.8,.092,8.75,METAL)
	for k in range(-3,4):
		detail.part(Vector3(k*5,7.669,-16.743),Vector3(.239,1.22,.261),POST)
	detail.part(Vector3(11.14,1.91,-16.648),Vector3(5.3,3.82,.299),stripe,Vector3.ZERO,Props.WALL)
	detail.part(Vector3(11.14,3.99,-17.197),Vector3(5.91,.16,1.47),METAL)
	for k in 7:
		detail.part(Vector3(-14.+k*.816,4.729,-16.65),Vector3(.31,2.,.29),POST)
	_label(p+Vector3(-17.1,8.39,0.), "HANGAR   0%d" % (number+1),1.0,-PI/2)
	env.obstacles.add_box(p+Vector3.UP*5.18,Vector3(33.7,10.36,37.4),0,&"hangar")


func _lamp(p: Vector3) -> void:
	detail.part(p+Vector3.UP*5, Vector3(.15,10.,.15), POST)
	detail.part(p+Vector3(-.61,10.,0),Vector3(1.37,.14,.12),POST)
	detail.part(p+Vector3(-1.24,9.92,0),Vector3(.64,.18,.48), RUBBER)
	detail.part(p+Vector3(-1.24,9.82,0),Vector3(.55,.04,.39), WHITE,Vector3.ZERO,Props.LIGHT)
	env.obstacles.add_box(p+Vector3.UP*5.,Vector3(.18,10,.18),0.,&"pole")


func _van(p: Vector3, yaw: float, paint: Color) -> void:
	detail.place(p,yaw)
	detail.part(Vector3(0,.78,0),Vector3(1.95,.92,4.68),paint)
	detail.part(Vector3(0,1.54,-.45),Vector3(1.85,.79,3.57), GLASS,Vector3.ZERO,Props.GLASS)
	detail.part(Vector3(0,1.61,-1.24),Vector3(1.94,1.02,2.18),paint)
	detail.part(Vector3(0,2.,-.45),Vector3(1.93,.15,3.67),paint)
	detail.part(Vector3(0,.61,2.38),Vector3(1.94,.29,.18),RUBBER)
	for side in [-1,1]:
		for dz in [-1.45,1.44]:
			detail.part(Vector3(.947*side,.379,dz),Vector3(.74,.216,.74),RUBBER,Vector3(0,0,PI/2),Props.COLUMN)
			detail.part(Vector3(1.065*side,.379,dz),Vector3(.37,.051,.37),POST,Vector3(0,0,PI/2),Props.COLUMN)
		detail.part(Vector3(.68*side,.95,2.35),Vector3(.43,.27,.09),WHITE)
	env.obstacles.add_box(p+Vector3.UP,Vector3(1.93,2.,4.7),yaw,&"van")
	detail.place(Vector3.ZERO)


func _blink(p: Vector3) -> void:
	var beacon := MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.height = .53
	orb.radius = .265
	orb.rings = 6
	orb.radial_segments = 12
	beacon.mesh = orb
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(3.5,.04,.011)
	beacon.material_override = mat
	beacon.position = p
	blinkers.append(beacon)
	add_child(beacon)


func _beacon() -> void:
	var p := Vector3(41,0,348)
	for i in range(6):
		detail.post(p.x,p.z,.066,1.05,ORANGE if i%2 == 0 else WHITE, i*1.05)
	detail.post(p.x,p.z,.45,.36,METAL)
	add_child(windsock)
	windsock.position = p+Vector3.UP*6.24
	env.obstacles.add_box(p+Vector3.UP*3.12,Vector3(.15,6.24,.15),0,&"pole")
	for i in range(5):
		var tube := CylinderMesh.new()
		tube.height = .626
		tube.radial_segments = 14
		tube.rings = 1
		tube.cap_top = false
		tube.cap_bottom = false
		tube.top_radius = .463-(i+1)*.056
		tube.bottom_radius = .463-i*.056
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ORANGE if i%2==0 else WHITE
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var part := MeshInstance3D.new()
		part.mesh = tube
		part.material_override = mat
		part.rotation.x = PI*.5
		part.position.z = .313 + i*.626
		windsock.add_child(part)
	var loc := Vector3(2530,0.,-2050)
	loc.y = env.ground(loc.x,loc.z)
	for i in range(14):
		var color := ORANGE if i%2==0 else WHITE
		var base := loc + Vector3.UP * i * 4.
		for side in [-1,1]:
			props.part(base+Vector3(.95*side,2.,0), Vector3(.16,4.,.16),color)
			props.beam(base+Vector3(.95*side,0,0),base+Vector3(-.95*side,4.,0),.12,.12,color)
		props.part(base+Vector3.UP*4.,Vector3(2.1,.1,1.2),color)
	_blink(loc+Vector3.UP*56.3)
	env.obstacles.add_box(loc+Vector3.UP*28,Vector3(2.,56.,1.4),0.,&"mast")


func _bridge() -> void:
	# Span the main meander where the southern farm road meets the river.
	var start := -1150.0
	for i in 8:
		var z := 1270.+186.*sin(start/653.)-80.*sin(start/390.)
		start = -1460.+360.*sin(z/855.)+220.*sin(z/337.+1.)+70.*sin(z/152.)
	for i in range(-10,11):
		var x := start + 12.*i
		var z := 1270.+186.*sin(x/653.)-80.*sin(x/390.)
		var yaw := -atan(186./653.*cos(x/653.) - 80./390.*cos(x/390.))
		var floor_y := env.ground(x,z)
		if floor_y > -10.35: continue
		props.place(Vector3(x,-10.,z),yaw)
		props.part(Vector3.ZERO, Vector3(13.42,.84,8.),POST)
		for s in [-1,1]:
			props.part(Vector3(0,1.23,3.82*s), Vector3(13.27,.34,.22), BONE)
			props.post(0,2.6*s,.56,10.,POST,-10.21)
			for j in range(-1,2):
				props.part(Vector3(j*4.,.85,3.8*s), Vector3(.14,1.,.13),POST)
		env.obstacles.add_box(Vector3(x,-10.,z),Vector3(13.42,1.4,8.),yaw,&"bridge")
	props.place(Vector3.ZERO)
