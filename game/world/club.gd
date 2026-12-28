extends RefCounted
## Aircraft, tie-downs and support equipment only. No simulated pilots on the apron.
const Props = preload("res://world/props.gd")
const Visitor = preload("res://art/plane/visitante.glb")
const Region = preload("res://world/region.gd")
const ORANGE := Color("d44f21")
const CREAM := Color("ede5c9")
const STEEL := Color("7d8486")
const DARK := Color("272c2f")
const TEAL := Color("224b58")
const LEMON := Color("f7b031")
const CHALK := Color("d1ceb7")

var equipment: Props
var site: Region


func build(parent: Node3D, region: Region, detail: Props) -> void:
	site = region
	equipment = detail
	for plane in [
		[Vector3(111,0,90),1.733,Color("992824")],
		[Vector3(111,0,120),1.51,Color("1d4a70")],
		[Vector3(111,0,180),1.32,LEMON],
		[Vector3(111,0,240),1.625,TEAL],
		[Vector3(132,0,330),1.18,Color("853f1f")]]:
		_visitor(parent,plane[0],plane[1],plane[2])
	_fuel()
	_gate()
	_parking()
	_cart(Vector3(139.,0.,163.),.76)
	_cart(Vector3(140.,0.,322.),-.42)
	_cart(Vector3(147.,0.,238.),.2)
	for z in [118,162,217,268]:
		_bin(Vector3(148.4,0,z),TEAL)
		_bin(Vector3(148.4,0,z+1.4),LEMON)
	for x in [96,132]:
		for z in [84,126,186,231,314]:
			_cone(Vector3(x,0,z))
	detail.place(Vector3.ZERO)


func _visitor(parent: Node3D,p: Vector3,heading: float,paint: Color) -> void:
	var model := Visitor.instantiate()
	var mesh: MeshInstance3D = model if model is MeshInstance3D else model.find_children("*","MeshInstance3D",true,false)[0]
	model.position = p
	model.rotation.y = heading
	parent.add_child(model)
	mesh.visibility_range_end = 2600.
	for index in mesh.mesh.get_surface_count():
		var mat := mesh.mesh.surface_get_material(index)
		if mat.resource_name == "Livery":
			var color := mat.duplicate()
			color.albedo_color = paint
			mesh.set_surface_override_material(index,color)
	var frame := Transform3D(Basis(Vector3.UP,heading),p)
	site.obstacles.add_box(frame * Vector3(0,1.,1.18),Vector3(.98,1.88,6.6),heading,&"aircraft")
	site.obstacles.add_box(frame * Vector3(0,.985,.059),Vector3(10.28,.21,1.42),heading,&"aircraft")
	site.obstacles.add_box(frame * Vector3(0,1.51,4.07),Vector3(3.45,.15,.92),heading,&"aircraft")
	site.obstacles.add_box(frame * Vector3(0,1.98,4.17),Vector3(.16,1.15,1.13),heading,&"aircraft")
	equipment.place(p,heading)
	for s in [-1,1]:
		var tip := Vector3(4.57*s,1.05,-.26)
		var bolt := Vector3(5.6*s,.03,.94)
		equipment.beam(tip,bolt,.018,.018,DARK)
		equipment.post(bolt.x,bolt.z,.105,.06,DARK)
		for dz in [-.21,.21]:
			equipment.part(Vector3(1.40*s,.055,.47+dz),Vector3(.29,.105,.129),LEMON)
	equipment.place(Vector3.ZERO)


func _gate() -> void:
	# Intentional gap in the airport fence where the dirt lane meets the terminal.
	for z in [344.9,355.1]:
		equipment.post(212,z,.17,2.75,CREAM)
		equipment.post(212,z,.17,.36,TEAL,1.9)
		equipment.post(212,z,.129,.14,LEMON,2.75)
	equipment.part(Vector3(212,1.15,342.1),Vector3(1.95,2.3,3.3),CHALK)
	equipment.part(Vector3(212,1.7,342.1),Vector3(2.01,.87,3.36),TEAL,Vector3.ZERO,Props.GLASS)
	equipment.part(Vector3(212,2.36,342.1),Vector3(2.89,.16,4.3),TEAL)
	site.obstacles.add_box(Vector3(212,1.2,342.1),Vector3(2.,2.45,3.4),0,&"gate")
	equipment.post(213.5,345.34,.15,1.21,ORANGE)
	for i in 9:
		equipment.part(Vector3(213.5,1.14+i*.50,345.39+i*.082),Vector3(.14,.515,.15),
				ORANGE if i%2==0 else CREAM,Vector3(.162,0,0))


func _parking() -> void:
	for x in [182.,202.]:
		for z in [314,324,334,366]:
			equipment.post(x,z,.105,4.1,STEEL)
			equipment.part(Vector3(x,4.13,z),Vector3(.55,.19,.55),CREAM)
			site.obstacles.add_box(Vector3(x,2.,z),Vector3(.21,4.1,.21),0.,&"pole")


func _cart(p: Vector3,a: float) -> void:
	equipment.place(p,a)
	equipment.part(Vector3(0,.5,0),Vector3(1.21,.23,2.58),DARK)
	equipment.part(Vector3(0,.91,0),Vector3(1.22,.7,2.42),LEMON)
	equipment.part(Vector3(0,1.29,0),Vector3(1.255,.081,2.45),CREAM)
	equipment.part(Vector3(0,1.14,0),Vector3(1.236,.09,2.44),ORANGE)
	for s in [-1,1]:
		equipment.part(Vector3(.615*s,.32,.15),Vector3(.63,.162,.63),DARK,Vector3(0,0,PI/2),Props.COLUMN)
		equipment.part(Vector3(.703*s,.32,.15),Vector3(.32,.056,.32),STEEL,Vector3(0,0,PI/2),Props.COLUMN)
		equipment.beam(Vector3(.6*s,.49,1.17),Vector3(0,.24,2.48),.07,.07,DARK)
		for i in 6:
			equipment.part(Vector3(.627*s,.856,-.88+.125*i),Vector3(.034,.325,.062),DARK)
	equipment.place(Vector3.ZERO)
	site.obstacles.add_box(p+Vector3.UP*.7,Vector3(1.33,1.3,2.61),a,&"cart")


func _bin(p: Vector3,paint: Color) -> void:
	equipment.part(p+Vector3.UP*.551,Vector3(.89,1.06,.91),paint)
	equipment.part(p+Vector3.UP*1.11,Vector3(.96,.089,.97),DARK)
	equipment.part(p+Vector3.UP*.52,Vector3(.896,.17,.916),CREAM)


func _cone(p: Vector3) -> void:
	equipment.part(p+Vector3.UP*.04,Vector3(.46,.08,.46),DARK)
	equipment.part(p+Vector3.UP*.38,Vector3(.365,.64,.365),ORANGE,Vector3.ZERO,Props.CONE)
	equipment.post(p.x,p.z,.116,.104,CREAM,.314)


func _fuel() -> void:
	for x in [137.,143.]:
		equipment.post(x,381,.54,.411,STEEL,5.84)
		equipment.post(x,381,.315,.28,DARK,6.25)
		for i in 16:
			equipment.part(Vector3(x, .32+i*.364,378.45),Vector3(.6,.047,.069),STEEL)
		for s in [-1,1]:
			equipment.post(x+s*.31,378.45,.034,6.42,STEEL)
			equipment.part(Vector3(x,1.,381+3.42*s),Vector3(4.9,.33,.22),ORANGE)
			for dx in [-2,0,2]: equipment.post(x+dx,381+3.42*s,.064,.94,CREAM)
	for z in [378,381,384]: equipment.post(130,z,.151,1.15,LEMON)
	equipment.part(Vector3(131,1.17,381),Vector3(1.15,2.31,2.36),CREAM)
	equipment.part(Vector3(131,.61,381),Vector3(1.18,1.21,2.38),ORANGE)
	equipment.part(Vector3(130.41,1.708,381),Vector3(.06,.638,1.95),DARK)
	site.obstacles.add_box(Vector3(131,1.17,381),Vector3(1.15,2.31,2.36),0,&"fuel")
