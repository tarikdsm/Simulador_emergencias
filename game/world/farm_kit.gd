# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Primitivas reutilizadas por todas as sedes. Um lote por célula, forma e alcance.

enum Finish { LIME, CLAY, STONE, WOOD, ZINC, PATIO, BRICK, SOLAR, MATT, METAL, GLASS, LEAF }
enum Shape { BOX, CYLINDER, HIP, DOME, END, CAP }
enum Reach { SITE, YARD, CLOSE }
const CELL := [1088.,564.,312.]
const RANGE := [5110.,1420.,430.]
const SURFACE := preload("res://world/farm_surface.gdshader")
const SHEET := preload("res://art/farm/surfaces.png")


class Batch:
	var data := PackedFloat32Array()

	func push(t: Transform3D, tint: Color, style: int) -> void:
		var x := t.basis.x
		var y := t.basis.y
		var z := t.basis.z
		var c := tint.srgb_to_linear()
		data.append_array(PackedFloat32Array([
			x.x, y.x, z.x, t.origin.x,
			x.y, y.y, z.y, t.origin.y,
			x.z, y.z, z.z, t.origin.z,
			c.r, c.g, c.b, float(style)
		]))


var anchor := Transform3D.IDENTITY
var material: ShaderMaterial
var count := 0
var groups: Dictionary[Vector3i,Batch] = {}
var keys: Array[Vector3i] = []
var active := true


func _init(render := true) -> void:
	active = render


func place(p: Vector3, yaw := .0) -> void:
	anchor = Transform3D(Basis(Vector3.UP,yaw),p)
	keys.clear()
	for i in 3:
		keys.append(Vector3i(floori(p.x/CELL[i]),floori(p.z/CELL[i]),i*8))


func part(p: Vector3, size: Vector3, color: Color, style := Finish.MATT,
		reach := Reach.YARD, rot := Vector3.ZERO, shape := Shape.BOX) -> void:
	if not active:
		return
	var basis := Basis.IDENTITY if rot == Vector3.ZERO else Basis.from_euler(rot)
	var key := keys[reach] + Vector3i(0,0,shape)
	if not groups.has(key):
		groups[key] = Batch.new()
	groups[key].push(anchor * Transform3D(basis.scaled_local(size),p),color,style)
	count += 1


func post(pos: Vector3, radius: float, height: float, tint: Color, style := Finish.MATT,
		reach := Reach.YARD, shape := Shape.CYLINDER) -> void:
	part(pos+Vector3.UP*(height*.5), Vector3(radius*2.,height,radius*2.),tint,style,reach,Vector3.ZERO,shape)


func beam(a: Vector3, b: Vector3, width: float, height: float, tint: Color,
		style := Finish.MATT, reach := Reach.YARD) -> void:
	if not active:
		return
	var delta := b-a
	if delta.length_squared()<.000001:
		return
	var up := Vector3.FORWARD if absf(delta.normalized().y)>.999 else Vector3.UP
	part((a+b)*.5,Vector3(width,height,delta.length()),tint,style,reach,Basis.looking_at(delta,up).get_euler())


static func _hip(gable: bool) -> Mesh:
	var a := Vector3(-.5,0.,-.5)
	var b := Vector3(.5,0.,-.5)
	var c := Vector3(.5,0.,.5)
	var d := Vector3(-.5,0.,.5)
	var span := .5 if gable else .196
	var left := Vector3(-span,1.,0.)
	var right := Vector3(span,1.,0.)
	var sides := [[a,b,right,left],[b,c,right],[c,d,left,right],[d,a,left],[d,c,b,a]]
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for face in sides:
		var base := positions.size()
		var normal: Vector3 = (face[2]-face[0]).cross(face[1]-face[0]).normalized()
		for p in face:
			positions.append(p)
			normals.append(normal)
		indices.append_array([base,base+1,base+2])
		if face.size()==4:
			indices.append_array([base,base+2,base+3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


static func _primitive(shape: int) -> Mesh:
	match shape:
		Shape.CYLINDER, Shape.CAP:
			var drum := CylinderMesh.new()
			drum.height = 1.
			drum.bottom_radius = .5
			drum.top_radius = .005 if shape==Shape.CAP else .5
			drum.radial_segments = 12
			drum.rings = 0
			return drum
		Shape.HIP, Shape.END:
			return _hip(shape==Shape.END)
		Shape.DOME:
			var sphere := SphereMesh.new()
			sphere.radius=.5
			sphere.height=1.
			sphere.radial_segments=8
			sphere.rings=4
			return sphere
	return BoxMesh.new()


func finish(parent: Node3D) -> void:
	if not active:
		return
	material = ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter(&"finish_map", SHEET)
	material.set_shader_parameter(&"patina", preload("res://art/terrain/grass_path_2.jpg"))
	material.set_shader_parameter(&"shoots", preload("res://art/forest/undergrowth.png"))
	var primitives: Array[Mesh] = []
	for shape in Shape.size():
		primitives.append(_primitive(shape))
	for key in groups:
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = true
		instances.mesh = primitives[key.z%8]
		instances.instance_count = groups[key].data.size()>>4
		instances.buffer = groups[key].data
		var node := MultiMeshInstance3D.new()
		node.multimesh = instances
		node.material_override = material
		node.visibility_range_end = RANGE[key.z>>3]
		parent.add_child(node)
