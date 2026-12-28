# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Compara o lote em modo físico e com geração das malhas, sem exigir uma GPU.

const Region := preload("res://world/region.gd")
const Farms := preload("res://world/homesteads.gd")
const Plot := preload("res://world/farm_plot.gd")
const MAINTAINED := {
	92: [Vector3(-136.2278442,-1.8156960,1199.696045),Vector3(12.43667793,6.42,10.76019001),1.4850843],
	93: [Vector3(-1.3752536,-.98185515,1185.481567),Vector3(12.05543518,6.42,10.72488022),1.4912528],
	94: [Vector3(104.2515488,-.81825018,1371.909058),Vector3(10.9761982,6.42,8.1404543),1.4876146],
	107: [Vector3(2243.887939,150.6374207,1181.77661),Vector3(10.7224369,6.42,11.1238136),1.9933056],
}

class Orchard:
	var records := PackedVector4Array()

	func add_farm_tree(x: float,z: float,h: float,kind: float) -> void:
		records.append(Vector4(x,z,h,kind))


var checks := 0
var faults := 0
var env := Region.new()
var map := Farms.new()
var orchard := Orchard.new()
var parent := Node3D.new()


func _init() -> void:
	_run.call_deferred()


func _check(pass_test: bool, message: String) -> void:
	checks+=1
	if not pass_test:
		faults+=1
		if faults<25:
			printerr("FAIL ",message)


func _boxes(region: Region) -> Array:
	var seen := {}
	for cell in region.obstacles._cells.values():
		for obj in cell.obstacles:
			seen[obj]=true
	return seen.keys()


func _clipped(mask: Image,p: Vector3) -> bool:
	var x := floori(p.x)
	var z := floori(p.z)
	var u := (x>>6)+128
	var v := (z>>6)+128
	var off := 2*u+512*(v&1)
	var col := roundi(mask.get_pixel(off,v>>1).r*255.)-1
	var row := roundi(mask.get_pixel(off+1,v>>1).r*255.)
	return col>=0 and mask.get_pixel(col*64+(x&63),(row+2)*64+(z&63)).r>.5


func _grades() -> void:
	var surface := map.floor_map.atlas()
	var highest := 0.
	var moved := PackedInt32Array()
	var remote := PackedInt32Array()
	var forms := {}
	for site in map.plots:
		var p := site.centre
		forms[site.form]=true
		_check(_clipped(surface,p),"Capim no piso %d" % site.order)
		_check(p.is_finite() and site.frame.is_finite(),"Implantação não finita")
		var flat_shift := Vector2(p.x-site.seed_point.x,p.z-site.seed_point.z).length()
		_check(flat_shift<=25.01,"Fora do terreno de origem %d" % site.order)
		if flat_shift>.01:
			moved.append(site.order)
		var low := INF
		var high := -INF
		for i in 11:
			for j in 11:
				var x := (.1*i-.5)*(site.width+.28)
				var z := -site.depth*.5-.14+(.1*j)*(site.depth+site.porch+.28)
				var spot := site.world(x,z)
				high=maxf(high,spot.y)
				low=minf(low,spot.y)
		highest=maxf(highest,p.y-low)
		_check(p.y>high+.176,"Piso abaixo do terreno %d" % site.order)
		_check(site.ground_span.x-.37<low-.32,"Alicerce exposto %d" % site.order)
		if site.connected:
			_check(site.drive.size()>=2 and site.road.distance_to(site.drive[-1])<.08,
					"Acesso desconectado %d" % site.order)
			_check(Plot._lane_distance(site.drive[-1])<.08,"Acesso fora da estrada %d" % site.order)
		else:
			remote.append(site.order)
	print("SITE ",map.totals," mask bytes ",surface.get_data_size()," batches ",parent.get_child_count())
	print("STEEP ",moved," REMOTE ",remote," max plinth ",highest)
	_check(forms.size()==Plot.Form.size(),"Variações de planta")
	_check(surface.get_data_size()<=4*1024*1024,"Máscara acima de 4 MiB")
	_check(map.plots.size()==187,"Número de sedes")
	_check(map.totals.roads>=160,"Poucos acessos")


func _ground_surfaces() -> void:
	var maximum := 0.
	var degenerate := 0
	for area in map.floor_map.tiles.values():
		var pos: PackedVector3Array=area.positions
		var index: PackedInt32Array=area.indices
		for i in range(0,index.size(),3):
			var a := pos[index[i]]
			var b := pos[index[i+1]]
			var c := pos[index[i+2]]
			var mid := (a+b+c)/3.
			var error := absf(mid.y-env.bed(mid.x,mid.z))
			maximum=maxf(maximum,error)
			if (b-a).cross(c-a).length_squared()<.0000001:
				degenerate+=1
	print("GROUND ",map.floor_map.triangle_count," triangles max error ",maximum," m, slivers ",degenerate)
	_check(maximum<.01,"Piso atravessa quebra de declive")
	_check(degenerate==0,"Pisos degenerados")


func _obstacles() -> void:
	var baseline := _boxes(env)
	var physical := Region.new()
	var copy := Orchard.new()
	Farms.new().build(parent,physical,copy)
	var replay := _boxes(physical)
	_check(baseline.size()==replay.size(),"Número de colisores depende da GPU")
	_check(orchard.records==copy.records,"Árvores dependem da GPU")
	var protected_count := 0
	var touched := {}
	for i in mini(baseline.size(),replay.size()):
		var a = baseline[i]
		var b = replay[i]
		_check(a.center==b.center and a.yaw==b.yaw and a.half==b.half and a.kind==b.kind,"Registros divergentes")
		if Plot.protected(a.center):
			protected_count+=1
		if not touched.has(a.kind):
			var high: Vector3=a.center+Vector3.UP*(a.half.y+.33)
			var hit := env.sweep(high,a.center,.043)
			if not hit.is_empty() and hit.kind==a.kind:
				touched[a.kind]=true
	_check(protected_count==4,"Aproximação ganhou obstáculos")
	for row in MAINTAINED.values():
		var exact := false
		for box in baseline:
			if box.kind==&"house" and box.center.distance_to(row[0])<.0005:
				exact=box.half.distance_to(row[1]*.5)<.00001 and absf(box.yaw-row[2])<.000001
				break
		_check(exact,"Colisor original da aproximação mudou %s" % row[0])
	for kind in [&"house",&"barn",&"tank",&"silo",&"fence",&"pole"]:
		_check(touched.has(kind),"Contato "+str(kind))
	for tree in orchard.records:
		var root_point := Vector3(tree.x,env.ground(tree.x,tree.y),tree.y)
		_check(not Plot.protected(root_point),"Árvore no corredor")
		var hit := env.sweep(root_point,root_point+Vector3.UP*tree.z,.174)
		_check(hit.is_empty(),"Árvore sobre "+str(hit.get("kind",""))+" "+str(root_point))
	var forest := FileAccess.get_file_as_bytes("res://art/terrain/trees.bin").to_vector4_array()
	var conflicts := 0
	for tree in forest:
		var root_point := Vector3(tree.x,env.ground(tree.x,tree.y),tree.y)
		var head := root_point+Vector3.UP*tree.z
		if env.may_hit(root_point,head,.12):
			var hit := env.sweep(root_point,head,.12)
			if hit.get("kind",&"") in [&"house",&"barn",&"tank",&"silo"]:
				print("FOREST ",root_point, " ",hit.kind)
				conflicts+=1
	_check(conflicts==0,"Árvore original dentro da construção")
	print("CONTACT ",touched.keys()," entries ",baseline.size())


func _run() -> void:
	root.add_child(parent)
	map.build(parent,env,orchard,true)
	_grades()
	_ground_surfaces()
	_obstacles()
	print("FAZENDA | %d verificações | %d erros" % [checks,faults])
	quit(1 if faults>0 else 0)
