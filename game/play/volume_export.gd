# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Imagem VTK das amostras congeladas. Nenhum acesso à cena ou à
## balança viva. Uma instância por tarefa, após o fim da projeção.
const Volume := preload("res://sim/flow_volume.gd")
const Slice := preload("res://sim/flow_slice.gd")
const LAYER := Slice.W*Slice.H
const COUNT := LAYER*Volume.DEPTH
const DIMS := [Vector3i(Volume.DEPTH,Slice.H,Slice.W),Vector3i(Slice.W,Slice.H,Volume.DEPTH),
	Vector3i(Slice.W,Volume.DEPTH,Slice.H)]
var error := ""
var path := ""
static var _lock := Mutex.new()


class Fields:
	var velocity := PackedFloat32Array()
	var initial := PackedFloat32Array()
	var speed := PackedFloat32Array()
	var pressure := PackedFloat32Array()
	var density := PackedFloat32Array()
	var air := PackedByteArray()
	var original_air := PackedByteArray()

	func _init() -> void:
		velocity.resize(3*COUNT)
		initial.resize(3*COUNT)
		speed.resize(COUNT)
		pressure.resize(COUNT)
		air.resize(COUNT)
		original_air.resize(COUNT)


## Não substituir um arquivo existente. Usar o mesmo nome do corte
## quando livre e publicar o .vti somente depois de fechar o arquivo.
func save(volume: Volume, destination: String) -> bool:
	path = ""
	error = "Escolha um arquivo .vti para o volume."
	if destination.get_extension().to_lower()!="vti" or destination.get_file().get_basename().is_empty(): return false
	error = "O volume ainda não está completo."
	if not _complete(volume): return false
	var fields := Fields.new()
	error = "Há uma velocidade ou densidade inválida no volume."
	if not _collect(volume,fields): return false
	var folder := ProjectSettings.globalize_path(destination.get_base_dir())
	error = "Não foi possível criar a pasta do volume."
	if DirAccess.make_dir_recursive_absolute(folder)!=OK: return false
	_lock.lock()
	var candidate := _available(destination)
	var part := candidate+".tmp"
	var file := FileAccess.open(part,FileAccess.WRITE) if not candidate.is_empty() else null
	_lock.unlock()
	error = "Não foi possível criar o arquivo do volume."
	if not file: return false
	var ok := _write(file,volume,fields)
	file.flush()
	ok = ok and file.get_error()==OK and file.get_position()==file.get_length()
	file.close()
	error = "Não foi possível concluir a gravação do volume."
	_lock.lock()
	var tmp := ProjectSettings.globalize_path(part)
	var final := ProjectSettings.globalize_path(candidate)
	if ok and not FileAccess.file_exists(final) and DirAccess.rename_absolute(tmp,final)==OK:
		path = candidate
		error = ""
	else:
		DirAccess.remove_absolute(tmp)
	_lock.unlock()
	return not path.is_empty()


static func _available(destination: String) -> String:
	for i in 1000:
		var name := destination if i==0 else destination.get_basename()+("-%02d.vti" % i)
		if FileAccess.file_exists(name) or FileAccess.file_exists(name+".tmp"): continue
		if DirAccess.dir_exists_absolute(name) or DirAccess.dir_exists_absolute(name+".tmp"): continue
		return name
	return ""


static func _complete(v: Volume) -> bool:
	if not v or not v.result or not v.source or not v.grid or not v.error.is_empty(): return false
	if v.sections.size()!=Volume.DEPTH or v.bases.size()!=Volume.DEPTH: return false
	if v.sections[Volume.MIDDLE]!=v.result or v.bases[Volume.MIDDLE]!=v.source: return false
	var src := v.source
	if src.plane<0 or src.plane>=DIMS.size() or v.grid.n!=DIMS[src.plane]: return false
	if not src.center.is_finite() or not v.origin.is_finite() or not v.grid.dx.is_finite(): return false
	if v.grid.dx[v.grid.dx.min_axis_index()]<=0.: return false
	if not is_finite(src.rho) or src.rho<0. or not is_finite(src.step) or src.step<=0.: return false
	var normal: Vector3 = Slice.NORMAL[src.plane]
	if not v.grid.dx.is_equal_approx(v.spacing()): return false
	if not v.origin.is_equal_approx(src.center-Vector3(v.grid.n-Vector3i.ONE)*v.grid.dx*.5): return false
	for layer in Volume.DEPTH:
		var center := src.center+normal*(layer-Volume.MIDDLE)*v.grid.dx
		for s: Slice in [v.sections[layer],v.bases[layer]]:
			if not s or s.progress!=Slice.W or s.plane!=src.plane or s.rho!=src.rho or s.step!=src.step: return false
			if not s.center.is_equal_approx(center) or s.flow.size()!=LAYER or s.mask.size()!=LAYER: return false
			if not s.density.is_empty() and s.density.size()!=LAYER: return false
	return v.result.samples>0


static func _collect(v: Volume, data: Fields) -> bool:
	# Ordem VTK com X variando mais rapidamente. A primeira linha da
	# imagem fica no maior Y no perfil e na frente, e no menor Z na planta.
	var n := v.grid.n
	var plane := v.source.plane
	var stride_z := n.x*n.y
	var stride_i := stride_z if plane==0 else 1
	var stride_j := stride_z if plane==2 else -n.x
	var stride_d: int = [1,stride_z,n.x][plane]
	var first := 0 if plane==2 else n.x*(n.y-1)
	var half_rho := .5*v.source.rho
	# O PT-SDV sem turbojato mantém os seis campos originais. Nas
	# instalações a jato a densidade já foi amostrada junto à velocidade.
	var local := not v.source.field.pods.is_empty() or not v.source.density.is_empty()
	var density := data.density
	if local: density.resize(COUNT)
	var current := data.velocity
	var previous := data.initial
	var speed := data.speed
	var pressure := data.pressure
	var air := data.air
	var original := data.original_air
	for depth in Volume.DEPTH:
		var layer := v.sections[depth]
		var base := v.bases[depth]
		var mask := layer.mask
		var raw := base.mask
		var flow := layer.flow
		var before := base.flow
		var points := 0
		var old_points := 0
		for j in Slice.H:
			var at := first+depth*stride_d+j*stride_j
			for k in range(j*Slice.W,(j+1)*Slice.W):
				if mask[k]>raw[k] or raw[k]>1: return false
				var a := 3*at
				if raw[k]:
					var old := before[k]
					if not old.is_finite(): return false
					original[at] = 1
					previous[a] = old.x
					previous[a+1] = old.y
					previous[a+2] = old.z
					old_points += 1
				if mask[k]:
					var u := flow[k]
					if local:
						var rho := layer.density_at(k)
						if not is_finite(rho) or rho<=0.: return false
						density[at] = rho
						half_rho = .5*rho
					var q := half_rho*u.length_squared()
					if not is_finite(q) or q>3.40282346e38: return false
					air[at] = 1
					current[a] = u.x
					current[a+1] = u.y
					current[a+2] = u.z
					speed[at] = u.length()
					pressure[at] = q
					points += 1
				at += stride_i
		if points!=layer.samples or old_points!=base.samples: return false
	return true


static func _xyz(value: Vector3) -> String:
	return "%.16f %.16f %.16f" % [value.x,value.y,value.z]


static func _array(file: FileAccess, label: String, kind: String, count: int, bytes: PackedByteArray) -> bool:
	# Base64 inclui o cabeçalho UInt32 com o número de bytes úteis.
	var block := PackedByteArray()
	block.resize(4)
	block.encode_u32(0,bytes.size())
	block.append_array(bytes)
	return file.store_string('    <DataArray type="%s" Name="%s" NumberOfComponents="%d" format="binary">' % [kind,label,count]) \
		and file.store_string(Marshalls.raw_to_base64(block)) and file.store_line("</DataArray>")


static func _write(file: FileAccess, v: Volume, data: Fields) -> bool:
	var last := v.grid.n-Vector3i.ONE
	var extent := "0 %d 0 %d 0 %d" % [last.x,last.y,last.z]
	var header := '<?xml version="1.0"?>\n<VTKFile type="ImageData" version="1.0" byte_order="LittleEndian" header_type="UInt32">\n'
	header += ' <ImageData WholeExtent="%s" Origin="%s" Spacing="%s">\n' % [extent,_xyz(v.origin),_xyz(v.grid.dx)]
	header += '  <FieldData><DataArray type="Float64" Name="rho_kg_m3" NumberOfTuples="1" format="ascii">%.16f</DataArray></FieldData>\n' % v.source.rho
	header += '  <Piece Extent="%s">\n   <PointData Scalars="rapidez_ms" Vectors="velocidade_ms">' % extent
	return file.store_line(header) \
		and _array(file,"velocidade_ms","Float32",3,data.velocity.to_byte_array()) \
		and _array(file,"velocidade_inicial_ms","Float32",3,data.initial.to_byte_array()) \
		and _array(file,"rapidez_ms","Float32",1,data.speed.to_byte_array()) \
		and _array(file,"q_local_pa","Float32",1,data.pressure.to_byte_array()) \
		and _array(file,"ar","UInt8",1,data.air) \
		and _array(file,"ar_inicial","UInt8",1,data.original_air) \
		and (data.density.is_empty() or _array(file,"rho_local_kg_m3","Float32",1,data.density.to_byte_array())) \
		and file.store_line("   </PointData>\n   <CellData/>\n  </Piece>\n </ImageData>\n</VTKFile>")
