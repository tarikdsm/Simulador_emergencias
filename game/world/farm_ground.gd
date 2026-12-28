# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Os pisos compartilham os triângulos de 16 m e a diagonal de Region.bed().
## A máscara do capim só aloca quadrículas ocupadas, com um byte por metro quadrado.

const Region := preload("res://world/region.gd")
const SOIL := 0
const DRIVE := 1
const ROWS := 2
const PATIO := 3
const FOOT := 4
const PEN := 5
const GRID := 16.
const PAGE := 64
const MAP_WIDTH := 1024
const OFFSET := 128
const MAX_PAGE := 255
const SURFACE := preload("res://world/farm_ground.gdshader")

class Tile:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var tints := PackedColorArray()
	var indices := PackedInt32Array()

var region: Region
var pages: Dictionary[Vector2i,Image] = {}
var tiles: Dictionary[Vector2i,Tile] = {}
var vertex_count := 0
var triangle_count := 0
var active := true


func _init(env: Region, use_geometry := true) -> void:
	region = env
	active = use_geometry


func plot(centre: Vector3, yaw: float, width: float, depth: float, kind: int, tint: Color) -> void:
	if not active:
		return
	var a := Vector2(width,0.).rotated(-yaw)
	var b := Vector2(-a.y,a.x) * (depth/width)
	var p := Vector2(centre.x,centre.z)-(a+b)*.5
	var poly := PackedVector2Array([p,p+a,p+a+b,p+b])
	_apply(poly,Transform2D(a,b,p).affine_inverse(),kind,tint)


func track(path: PackedVector3Array, width: float, tint: Color, kind := DRIVE) -> void:
	if not active or path.size()<2:
		return
	var last_left := Vector2.ZERO
	var last_right := Vector2.ZERO
	for i in path.size():
		var prev := path[maxi(0,i-1)]
		var next := path[mini(i+1,path.size()-1)]
		var tangent := Vector2(next.x-prev.x,next.z-prev.z).normalized()
		var crossing := Vector2(tangent.y,-tangent.x)
		var point := Vector2(path[i].x,path[i].z)
		var half := width * (.72 if i==path.size()-1 else .5)
		var left := point-crossing*half
		var right := point+crossing*half
		if i>0:
			# Piecewise affine UVs retain the exact width on both sides of a bend.
			var factor := float(path.size()-1)
			var f := Transform2D(last_right-last_left,(right-last_right)*factor,last_left)
			var g := Transform2D(right-left,(left-last_left)*factor,last_left)
			var offset := Vector2(0.,float(i-1)/factor)
			if absf(f.determinant())>.001 and absf(g.determinant())>.001:
				_apply(PackedVector2Array([last_left,last_right,right]),f.affine_inverse().translated(offset),kind,tint)
				_apply(PackedVector2Array([last_left,right,left]),g.affine_inverse().translated(offset),kind,tint)
		last_left = left
		last_right = right


func _paint(poly: PackedVector2Array, lo: Vector2, hi: Vector2) -> void:
	# Rasterização por linha, com um intervalo por polígono convexo.
	for z in range(floori(lo.y),ceili(hi.y)):
		var low := INF
		var high := -INF
		var a := poly[-1]
		var y := z+.5
		for b in poly:
			if (a.y>y)!=(b.y>y):
				var x := a.x+(b.x-a.x)*(y-a.y)/(b.y-a.y)
				low = minf(low,x)
				high = maxf(high,x)
			a=b
		if low>=high:
			continue
		var left := floori(low)
		var right := ceili(high)
		while left<right:
			var key := Vector2i(left>>6,z>>6)
			var end := mini((key.x+1)*PAGE,right)
			if not pages.has(key):
				pages[key] = Image.create(PAGE,PAGE,false,Image.FORMAT_R8)
			pages[key].fill_rect(Rect2i(left&63,z&63,end-left,1),Color.WHITE)
			left=end


func _apply(poly: PackedVector2Array, mapping: Transform2D, kind: int, tint: Color) -> void:
	var lo := poly[0]
	var hi := lo
	for v in poly:
		lo = lo.min(v)
		hi = hi.max(v)
	_paint(poly,lo,hi)
	var cell := Vector2i((lo / 432.).floor())
	if not tiles.has(cell):
		tiles[cell]=Tile.new()
	var result := tiles[cell]
	tint = tint.srgb_to_linear()
	tint.a = kind / 255.
	# Cortar exatamente em X, Z e na diagonal elimina buracos em lombadas.
	for z in range(floori(lo.y/GRID),ceili(hi.y/GRID)):
		for x in range(floori(lo.x/GRID),ceili(hi.x/GRID)):
			var corner := Vector2(x*GRID,z*GRID)
			var a := corner + Vector2(GRID,0.)
			var b := corner + Vector2(0.,GRID)
			for opposite in [corner,corner+Vector2(GRID,GRID)]:
				for part in Geometry2D.intersect_polygons(poly,PackedVector2Array([a,b,opposite])):
					_append(result,part,mapping,tint)


func _append(target: Tile, poly: PackedVector2Array, frame: Transform2D, tint: Color) -> void:
	if poly.size()<3:
		return
	var start := target.positions.size()
	for p in poly:
		target.positions.append(Vector3(p.x,region.bed(p.x,p.y),p.y))
		target.uv.append(frame*p)
		target.tints.append(tint)
	var a := target.positions[start]
	var b := target.positions[start+1]
	var n := (target.positions[start+2]-a).cross(b-a).normalized()
	if n.y<0.:
		n = -n
	if n.y<.0001:
		n = Vector3.UP
	for i in poly.size():
		target.normals.append(n)
	for i in range(start+2,start+poly.size()):
		if (target.positions[i-1]-a).cross(target.positions[i]-a).length_squared()<.0000001:
			continue
		target.indices.append(start)
		target.indices.append(i-1)
		target.indices.append(i)
		triangle_count += 1
	vertex_count += poly.size()


func atlas() -> Image:
	var height := (ceili(pages.size()/16.)+2)*PAGE
	var sheet := Image.create(MAP_WIDTH,height,false,Image.FORMAT_R8)
	var index := 0
	for cell in pages:
		var tile := cell + Vector2i(OFFSET,OFFSET)
		if tile.x < 0 or tile.x>MAX_PAGE or tile.y < 0 or tile.y>MAX_PAGE:
			continue
		var col := index%16
		var row := index>>4
		var key := Vector2i(tile.x*2+(tile.y&1)*512,tile.y>>1)
		sheet.set_pixelv(key,Color((col+1)/255.,0.,0.))
		sheet.set_pixelv(key+Vector2i.RIGHT,Color(row/255.,0.,0.))
		sheet.blit_rect(pages[cell],Rect2i(0,0,PAGE,PAGE),Vector2i(col,row+2)*PAGE)
		index += 1
	return sheet


func finish(parent: Node3D) -> Texture2D:
	if not active:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	mat.render_priority = -115
	mat.set_shader_parameter(&"gravel",preload("res://art/terrain/grass_path_2.jpg"))
	for group in tiles.values():
		var data: Tile = group
		if data.indices.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=data.positions
		arrays[Mesh.ARRAY_NORMAL]=data.normals
		arrays[Mesh.ARRAY_TEX_UV]=data.uv
		arrays[Mesh.ARRAY_COLOR]=data.tints
		arrays[Mesh.ARRAY_INDEX]=data.indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node := MeshInstance3D.new()
		node.mesh=mesh
		node.material_override=mat
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=1590.
		parent.add_child(node)
	return ImageTexture.create_from_image(atlas())
