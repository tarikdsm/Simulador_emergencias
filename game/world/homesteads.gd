# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## As propriedades são montadas uma vez, antes da floresta. A física recebe os
## mesmos volumes com ou sem GPU e independe dos alcances das malhas de detalhe.

const Region := preload("res://world/region.gd")
const Kit := preload("res://world/farm_kit.gd")
const Plot := preload("res://world/farm_plot.gd")
const House := preload("res://world/farm_house.gd")
const Ground := preload("res://world/farm_ground.gd")
const Yard := preload("res://world/farm_yard.gd")
const SOURCE := "res://art/terrain/farms.bin"
const DIRT := [Color("865737"), Color("a36843"), Color("a58760"),
		Color("755340"), Color("83704c"), Color("924e33"), Color("80654b")]
var kit: Kit
var floor_map: Ground
var plots: Array[Plot] = []
var totals := {
	"sites":0, "legacy":0, "annexes":0, "roads":0, "moved":0, "parts":0,
	"barns":0, "silos":0, "tanks":0, "corrals":0, "poles":0, "gardens":0,
	"fence_spans":0, "trees":0, "patios":0, "lines":0,
}


func build(parent: Node3D, region: Region, forest = null, inspect := false) -> Texture2D:
	var render := inspect or DisplayServer.get_name() != "headless"
	var farms := FileAccess.get_file_as_bytes(SOURCE).to_vector4_array()
	var trees := _existing_trunks(farms)
	kit = Kit.new(render)
	floor_map = Ground.new(region,render)
	for i in farms.size():
		var plot := Plot.new(region,farms[i],i,trees.get(i,Vector2.INF))
		plots.append(plot)
		totals.sites+=1
		totals.legacy+=int(plot.guarded)
		totals.roads+=int(plot.connected)
		totals.moved+=int(plot.centre.x!=plot.seed_point.x or plot.centre.z!=plot.seed_point.z)
		var house := House.new()
		house.build(kit,plot)
		totals.annexes+=int(house.annex)
		_yard(plot)
		Yard.new(kit,floor_map,plot,totals).populate(forest,house.annex,farms)
	totals.parts=kit.count
	kit.finish(parent)
	return floor_map.finish(parent)


func _existing_trunks(farms: PackedVector4Array) -> Dictionary[int,Vector2]:
	# A floresta-base tem algumas árvores avulsas dentro das clareiras.
	# A procura só guarda células próximas às implantações, antes de Forest.build.
	var cells := {}
	for i in farms.size():
		var x := farms[i].x
		var z := farms[i].y
		for u in range(floori((x-14.)/32.),floori((x+14.)/32.)+1):
			for v in range(floori((z-14.)/32.),floori((z+14.)/32.)+1):
				var key := Vector2i(u,v)
				if not cells.has(key):
					cells[key]=[]
				cells[key].append(i)
	var result: Dictionary[int,Vector2] = {}
	var trees := FileAccess.get_file_as_bytes("res://art/terrain/trees.bin").to_vector4_array()
	for tree in trees:
		var key := Vector2i(floori(tree.x/32.),floori(tree.y/32.))
		if not cells.has(key):
			continue
		for id in cells[key]:
			var p := Vector2(tree.x,tree.y)
			var q := Vector2(farms[id].x,farms[id].y)
			if p.distance_squared_to(q)<196.:
				result[id]=p
	return result


func _yard(site: Plot) -> void:
	var index := (site.order + int(site.size * 16.)) % DIRT.size()
	var soil: Color = DIRT[index].darkened(.11)
	var yard := site.world(0.,site.depth*.5+site.porch+3.2)
	floor_map.plot(site.centre,site.yaw,site.width+8.,site.depth+7.,Ground.SOIL,soil.darkened(.09))
	floor_map.plot(yard,site.yaw,site.width+12.,13.8,Ground.SOIL,soil)
	if site.connected:
		if site.guarded and site.drive.size()>1:
			floor_map.plot(site.drive[0],site.yaw,13.4,15.,Ground.SOIL,soil)
		floor_map.track(site.drive,4.42,soil.lightened(.015))
