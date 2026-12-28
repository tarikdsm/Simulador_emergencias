extends SceneTree
## Terrain continuity, airport grading, landing lights and physical obstacles.
const Sortie := preload("res://play/sortie.gd")
const Region := preload("res://world/region.gd")
const Approach := preload("res://world/approach.gd")
const Scenery := preload("res://world/scenery.gd")
const DT := 1./120.
var region := Region.new()
var checks := 0
var failures := 0


func check(ok: bool,why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<10: printerr("FAIL ",why)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var s := Sortie.new(region)
	for i in Region.SIDE:
		var y := i*Region.SIDE
		check(region.heights[y]==region.heights[y+Region.SIDE-1],"east to west")
		check(region.heights[i]==region.heights[i+Region.SIDE*(Region.SIDE-1)],"north to south")
	for i in range(-600,601,25):
		for x in [-15.,0.,15.]:
			check(region.ground(x,i)==0. and region.surface(x,i)==&"paved","runway slope")
	for d in [435.,837.,2750.,5080.]:
		for j in 5:
			var y: float = Approach.HEIGHT + d*tan(deg_to_rad(3.+float(j-2)/3.))
			check(Approach.indication(y,d)==j,"light "+str(j))
	for side in [-1.,1.]:
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			var a: Vector3 = side*axis
			s.begin(0)
			s.f.reset(a*(region.HALF-.16)+Vector3.UP*2760.,92.,rad_to_deg(atan2(a.x,-a.z)))
			var v := s.f.velocity
			s.step(DT,{})
			check(s.f.position.dot(a)<-region.HALF+.8,"horizontal translation")
			check(absf(s.f.position.y-2760.)<.02,"aircraft altitude")
			check(s.f.velocity.distance_to(v)<.25,"continuous speed")
			var before: Vector3 = s.f.position+a*region.HALF*2.
			check(absf(region.ground(before.x,before.z)-region.ground(s.f.position.x,s.f.position.z))<.025,"same surface")
	var decor := Scenery.new()
	root.add_child(decor)
	decor.build(region)
	for x in [-89.,212.]:
		var barrier := region.sweep(Vector3(x-2,1,32),Vector3(x+2,1,32),.12)
		check(barrier.get("kind")==&"fence","fence")
	check(region.sweep(Vector3(210,1,350),Vector3(214,1,350),.1).is_empty(),"open gate")
	check(region.sweep(Vector3(107,1,90),Vector3(115,1,90),.1).get("kind")==&"aircraft","parked aircraft")
	check(region.sweep(Vector3(115,1,150),Vector3(55,1,150),.12).is_empty(),"taxi from stand")
	for z in [1410.,-1410.]:
		decor.approach.observe(Vector3(0,56.51,z))
		check(decor.approach.visible and decor.approach.count==2,"PAPI approach")
		decor.approach.observe(Vector3(715,56.51,z))
		check(not decor.approach.visible,"PAPI outside sector")
	print("WORLD checks=",checks," failures=",failures)
	quit(1 if failures else 0)
