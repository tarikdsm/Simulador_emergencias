extends MultiMeshInstance3D
## Four aligned lights for each approach. The signal follows the pilot, even in orbit view.

const HEIGHT := .59
const AIM_Z := 343.
const ANGLES := [2.5, 2.833333, 3.166667, 3.5]
const Props = preload("res://world/props.gd")

var lens := ShaderMaterial.new()
var count := -1
var side := 0


static func indication(height: float, distance_z: float) -> int:
	var angle := rad_to_deg(atan2(height-HEIGHT,distance_z))
	var white := 0
	for aim in ANGLES:
		if angle >= aim: white += 1
	return white


func build(detail: Props) -> void:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_custom_data = true
	data.mesh = QuadMesh.new()
	data.instance_count = 8
	var i := 0
	for direction in [1,-1]:
		for j in 4:
			var base := Vector3((-28.-j*7.2)*direction,.46,AIM_Z*direction)
			detail.part(base,Vector3(1.8,.88,1.14),Color("bf4928"))
			detail.part(base + Vector3(0,.13,.58*direction),Vector3(1.67,.41,.09),Color("2b3031"))
			var p := base+Vector3(0,.13,.645*direction)
			data.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))
			data.set_instance_custom_data(i,Color(4-j,direction,0.,1.))
			i += 1
	lens.shader = preload("res://world/approach.gdshader")
	material_override = lens
	multimesh = data
	custom_aabb = AABB(Vector3(-64,-22,-370),Vector3(128,44,740))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func observe(eye: Vector3) -> void:
	var distance_z := absf(eye.z)-AIM_Z
	var direction := signi(int(eye.z))
	if distance_z < 12. or distance_z > 7000. or absf(eye.x) > maxf(12.,distance_z*.249):
		visible = false
		return
	visible = true
	var level := indication(eye.y,distance_z)
	if level != count or side != direction:
		lens.set_shader_parameter("signal_level",Vector2(level,direction))
		count = level
		side = direction
