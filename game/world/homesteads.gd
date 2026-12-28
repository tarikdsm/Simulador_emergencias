extends RefCounted

const Props = preload("res://world/props.gd")
const Region = preload("res://world/region.gd")
const LIME := Color("dbd2af")
const GLASS := Color("283934")
const TIMBER := Color("684530")
const BLACK := Color("2a2823")
const ROOFS := [Color("a45232"),Color("904328"),Color("af5833"),Color("775646"),Color("8d4a31")]
const WALLS := [Color("dad1ad"),Color("c4b796"),Color("c08b46"),Color("b9c6bd"),Color("d7c499"),Color("dad1b7")]
const SHUTTERS := [Color("275954"),Color("673729"),Color("244561"),Color("396148")]
var env: Region
var main := Props.new()
var near := Props.new()
var rng := RandomNumberGenerator.new()


func build(parent: Node3D, region: Region) -> void:
	env = region
	rng.seed = 507328
	var farms := FileAccess.get_file_as_bytes("res://art/terrain/farms.bin").to_float32_array()
	for i in range(0,farms.size(),4):
		var p := Vector3(farms[i],0,farms[i+1])
		var yaw := farms[i+2]
		var t := farms[i+3]
		p.y = _level(p)
		if p.y < -14.0: continue
		_house(p,yaw,t)
		if t > .58:
			var p2 := p+Basis(Vector3.UP,yaw)*Vector3(21.8,0,-4)
			p2.y = _level(p2)
			if absf(p2.y - p.y) < 4.5 and p2.y > -13.:
				_barn(p2,yaw)
		if t > .77:
			_paddock(p,yaw)
		if i % 84 == 80:
			main.flush(parent,5400.)
			near.flush(parent,1220.)
	main.flush(parent,5400.)
	near.flush(parent,1220.)


func _level(p: Vector3) -> float:
	var y := env.ground(p.x,p.z)
	for offset in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		y = maxf(y,env.ground(p.x+offset.x*5,p.z+offset.z*5))
	return y+.18


func _house(p: Vector3, yaw: float, t: float) -> void:
	main.place(p,yaw)
	near.place(p,yaw)
	var wall: Color = WALLS[rng.randi_range(0,WALLS.size()-1)]
	var door: Color = SHUTTERS[rng.randi_range(0,3)]
	var roof: Color = ROOFS[rng.randi_range(0,4)]
	var depth := rng.randf_range(8.,12.)
	var w := 10.+t*4.5
	var z := depth*.5
	var x := w*.5
	main.part(Vector3(0,-1.3,0),Vector3(w+.24,2.77,depth+.24),Color("756353"))
	main.part(Vector3(0,1.71,0),Vector3(w,3.42,depth),wall)
	main.roof(w,depth,3.42,.66,2.18,roof)
	main.part(Vector3(0,1.16,z+.04),Vector3(1.32,2.33,.12),door)
	near.part(Vector3(0,1.12,z+.11),Vector3(.92,1.93,.09),door.darkened(.17))
	near.part(Vector3(.42,1.21,z+.224),Vector3(.12,.09,.14),LIME)
	near.part(Vector3(0,5.65,0),Vector3(.32,.27,depth+1.42),roof.darkened(.18))
	near.part(Vector3(0,.31,0),Vector3(w+.11,.46,depth+.095),door)
	for side in [-1.,1.]:
		for back in [-1.,1.]:
			var c := Vector3((x-1.72)*side,1.84,(z+.07)*back)
			near.part(c, Vector3(1.66,1.66,.14),door)
			near.part(c+Vector3(0,0,.091*back),Vector3(1.34,1.36,.081),GLASS)
			near.part(c+Vector3(0,0,.149*back),Vector3(.071,1.43,.02),LIME)
			near.part(c+Vector3(0,-.077,.149*back),Vector3(1.4,.087,.03),LIME)
			near.part(c+Vector3(0,-.848,.11*back),Vector3(1.82,.134,.32),LIME)
			near.part(Vector3((x+.041)*side,1.84,back*2.39),Vector3(.16,1.56,1.52),door)
			near.part(Vector3((x+.13)*side,1.86,back*2.39),Vector3(.06,1.26,1.22),GLASS)
	if t > .22:
		main.part(Vector3(0,2.94,z+1.29),Vector3(w+.36,.18,2.96),roof,Vector3(.18,0,0),Props.ROOF)
		main.part(Vector3(0,-.46,z+1.19),Vector3(w+.17,1.12,2.47),Color("967957"))
		for k in range(5):
			near.part(Vector3((w-.61)*(k-2)*.25,1.43,z+2.23),Vector3(.145,2.64,.145),door)
	if t < .57:
		main.part(Vector3(-1.78,4.8,-2.41),Vector3(.86,2.29,.76),wall)
		near.part(Vector3(-1.78,5.97,-2.41),Vector3(.95,.26,.95),BLACK)
	if t > .72:
		near.part(Vector3(1.95,5.23,-.3),Vector3(3.07,.15,5.7),Color("243b4a"),
				Vector3(0,0,-atan(2.18/x)),Props.GLASS)
	env.obstacles.add_box(p+Vector3.UP*1.22,Vector3(w,6.42,depth),yaw,&"house")


func _barn(p: Vector3, yaw: float) -> void:
	main.place(p,yaw)
	near.place(p,yaw)
	var red := Color("86402b")
	main.part(Vector3(0,1.12,0),Vector3(13,7.94,19),red,Vector3.ZERO,Props.WALL)
	main.roof(13,19,5.08,.55,2.73,Color("706c62"))
	env.obstacles.add_box(p+Vector3.UP*2.,Vector3(13,8.3,19),yaw,&"barn")
	for side in [-1.,1.]:
		main.part(Vector3(.0,2.26,9.65*side),Vector3(6.8,4.67,.38),TIMBER.darkened(.41))
		for t in [-1.,1.]:
			near.part(Vector3(t*3.4,2.28,9.92*side),Vector3(.24,4.76,.18),LIME)
			near.beam(Vector3(t*3.2,.13,9.94*side),Vector3(-t*3.2,4.6,9.94*side),.14,.14,LIME)
		near.part(Vector3(0,4.7,9.93*side),Vector3(7.1,.25,.18),LIME)
	for j in range(2):
		var dz := -5.8 + j * 5.6
		main.post(10.1,dz,2.4,11.3,Color("85877d"),-2.4)
		main.part(Vector3(10.1,9.86,dz),Vector3(5.34,2.08,5.34),Color("6e6c61"), Vector3.ZERO, Props.CONE)
		for k in range(7):
			near.post(10.1,dz,2.448,.13,Color("69695e"),k*1.36)
		env.obstacles.add_box(main.anchor * Vector3(10.1,4.,dz), Vector3(4.8,12.0,4.8),yaw,&"silo")


func _paddock(p: Vector3, yaw: float) -> void:
	near.place(Vector3.ZERO)
	var basis := Basis(Vector3.UP,yaw)
	var first := p+basis*Vector3(-17.,0,15.)
	var prev := first
	for i in range(1, 37):
		var next := first + basis*(Vector3(i*4.,0.,0.) if i <= 12 else (
				Vector3(48.,0.,4.*(i-12)) if i <= 18 else (
				Vector3(48.-4.*(i-18),0.,24.) if i <= 30 else Vector3(0,0,24.-4.*(i-30)))))
		prev.y = env.ground(prev.x,prev.z)
		next.y = env.ground(next.x,next.z)
		near.part(next + Vector3.UP * .74, Vector3(.164,1.56,.164), TIMBER)
		for ht in [.56,1.21]:
			near.beam(prev+Vector3.UP*ht,next+Vector3.UP*ht,.09,.14,Color("b8ae92"))
		prev = next
	for i in range(6):
		var c := first + basis * Vector3(rng.randf_range(6,41),0,rng.randf_range(5,20))
		c.y = env.ground(c.x,c.z)
		near.place(c, rng.randf_range(-PI,PI))
		var color := Color("a79574") if i%3 else Color("68442d")
		near.part(Vector3(0,.85,0),Vector3(.74,.68,1.87),color)
		near.part(Vector3(0,.94,1.18),Vector3(.45,.54,.64),color,Vector3(.39,0,0))
		for s in [-.23,.23]:
			for z in [-.67,.67]:
				near.part(Vector3(s,.38,z),Vector3(.154,.76,.15),color.darkened(.22))
