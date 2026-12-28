extends MultiMeshInstance3D
## A scheduled bird strike is part of the flight scenario. The visual flock is
## deterministic from the session clock. It never applies a second impact.

const Sortie := preload("res://play/sortie.gd")
const INK := Color("201f21")
const WARM := Color("857466")
const LIGHT := Color("cbc7b8")
const COUNT := 13
const IMPACT := Vector3(-4.68,.92,-.39)
var _mesh := SurfaceTool.new()
var _mat := ShaderMaterial.new()


func _ready() -> void:
	visible = false
	if DisplayServer.get_name()=="headless": return
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_profile()
	var mesh := _mesh.commit()
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_custom_data = true
	group.mesh = mesh
	group.instance_count = COUNT
	for i in COUNT:
		group.set_instance_custom_data(i,Color(i*.57,2.41+.56*sin(i*1.62),.37+.18*sin(i),0.))
	multimesh = group
	_mat.shader = preload("res://world/flock.gdshader")
	material_override = _mat
	custom_aabb = AABB(Vector3(-220,-130,-220),Vector3(440,260,440))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _tri(a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		_mesh.set_normal(normal)
		_mesh.set_color(color.srgb_to_linear())
		_mesh.add_vertex(p)


func _profile() -> void:
	# Body, light neck, bill, tail, elliptical wrist and eight separate primaries.
	for half in [-1.,1.]:
		var s: float = half
		var breast := Vector3(0,-.113,-.102)
		var back := Vector3(0,.083,.14)
		var flank := Vector3(.083*s,.0,.007)
		var neck := Vector3(0,.065,-.308)
		var tail := Vector3(0.,0.,.341)
		var eye := Vector3(.061*s,.126,-.37)
		_tri(neck,flank,breast,WARM)
		_tri(back,flank,neck,INK)
		_tri(tail,breast,flank,WARM)
		_tri(tail,flank,back,INK)
		_tri(neck,eye,Vector3(0,.053,-.447),LIGHT)
		_tri(neck,Vector3(0,.177,-.355),eye,LIGHT)
		_tri(eye,Vector3(0,.177,-.355),Vector3(0,.065,-.435),LIGHT)
		_tri(eye,Vector3(0,.053,-.447),Vector3(0,.056,-.55),Color("cf9227"))
		_tri(back,Vector3(.161*s,-.029,.52),Vector3(0,0,.544),INK)
		var wrist := Vector3(.611*s,.091,-.176)
		var elbow := Vector3(.385*s,.047,.222)
		_tri(neck,wrist,flank,LIGHT)
		_tri(back,flank,elbow,INK)
		_tri(flank,wrist,elbow,WARM)
		_tri(elbow,wrist,Vector3(.935*s,.089,.09),INK)
		for j in 8:
			var k := float(j)/7.
			var length := s*(.767+.261*sin(.73+2.347*k))
			var e := Vector3(length,.087+.045*k,-.153+.539*k)
			_tri(wrist,e,e+Vector3(-.058*s,-.019,.093),INK)
			_tri(wrist,elbow,e,WARM if k < .27 else INK)


static func remaining(s: Sortie) -> float:
	if s.mission==8: return s.scheduled-s.elapsed
	if s.mission==0 and s.custom_failure>=0 and s.FAULTS[s.custom_failure]==&"bird" and not s.planned_fired:
		return s.scheduled-s.air_time if s.flown and not s.f.on_ground else INF
	if s.mission==Sortie.CASE:
		for event in s.cases.active.events:
			if event[1]=="bird" and event[0]>s.elapsed-1.26: return event[0]-s.elapsed
	if not s.events.is_empty() and s.events[-1].what==s.NAMES[&"bird"]: return s.events[-1].t-s.elapsed
	return INF


func sync(s: Sortie, front: bool) -> void:
	var time := INF if front else remaining(s)
	visible = multimesh!=null and time<4.1 and time> -1.25 and not s.f.crashed
	if not visible: return
	var body := s.f.basis
	var flock_motion := body * Vector3(13.1,.3,3.96)
	var aim := body * IMPACT
	position = s.f.position + (s.f.velocity-flock_motion)*time + aim
	_mat.set_shader_parameter("clock",s.elapsed)
	var facing := Basis.looking_at(flock_motion.normalized(),Vector3.UP)
	for i in COUNT:
		var wing := -1. if i%2 else 1.
		var shift := Vector3.ZERO
		if i>0:
			shift = Vector3((i*.5+1.)*wing*3.56, 1.7+cos(i*2.12)*2.7+i*.42,-i*2.28+3.5*sin(i*.76))
		var bank := sin(i*.67+time*2.)*.21
		var scale_bird := .95+.15*sin(i*1.37)
		if i==0 and time<0.: scale_bird = 0.00001
		var orientation := facing.rotated(flock_motion.normalized(),bank).scaled(Vector3.ONE*scale_bird)
		multimesh.set_instance_transform(i,Transform3D(orientation,body*shift))
