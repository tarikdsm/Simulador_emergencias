# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Gravar a seção selecionada e, quando aplicável, todo o volume
## local. A tela pode ser fechada durante a escrita dos dados.
const Slice := preload("res://sim/flow_slice.gd")
const Probe := preload("res://sim/flow_probe.gd")
const LogBook := preload("res://play/tunnel_log.gd")
const Volume := preload("res://sim/flow_volume.gd")
const Compare := preload("res://sim/flow_compare.gd")
const Writer := preload("res://play/volume_export.gd")
var cut: Slice
var delta: Compare.Layer
var base_time := 0.
var volume: Volume
var depth := 0
var wind := Vector3.ZERO
var elapsed := 0.
var folder := ""
var filename := ""
var vtk := ""
var error := ""


## Manter a ordem das colunas do perfil. A medição de densidade local
## acompanha o turbojato e fica vazia onde o sensor entra em um sólido.
static func write_profile(file: FileAccess, probe: Probe, row: Dictionary) -> void:
	var header := PackedStringArray(["i","visivel","x_m","y_m","z_m","vx_ms","vy_ms","vz_ms","v_ms","q_local_pa"])
	var keys := PackedStringArray(row.keys())
	var suffix := LogBook.values(row,keys,PackedStringArray())
	var local := not probe.density.is_empty()
	header.append_array(keys)
	if local: header.append("rho_local_kg_m3")
	file.store_csv_line(header)
	for i in probe.COUNT:
		var p := probe.position(i)
		var v := probe.samples[i]
		var rho := probe.density_at(i)
		var line := PackedStringArray([str(i),str(probe.visible[i]),str(p.x),str(p.y),str(p.z)])
		for value in [v.x,v.y,v.z,v.length(),.5*rho*v.length_squared()]:
			line.append(str(value) if probe.visible[i] else "")
		line.append_array(suffix)
		if local: line.append(str(rho) if probe.visible[i] else "")
		file.store_csv_line(line)


func run() -> void:
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		error = "Não foi possível criar a pasta de ensaios."
		return
	var stem := ("diferenca-" if delta else "corte-")+Time.get_datetime_string_from_system().replace(":","-")+"-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var path := folder.path_join(stem+".csv")
	var target := folder.path_join(stem+".vti")
	var tmp := path+".tmp"
	if FileAccess.file_exists(tmp) or FileAccess.file_exists(path) or FileAccess.file_exists(target):
		error = "Este arquivo já existe. Tente de novo."
		return
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if not file:
		error = "Não foi possível abrir o arquivo do corte."
		return
	if delta: _write_pair(file)
	else: _write_cut(file)
	file.flush()
	var status := file.get_error()
	file.close()
	if status!=OK or FileAccess.file_exists(path) or DirAccess.rename_absolute(tmp,path)!=OK:
		DirAccess.remove_absolute(tmp)
		error = "Falha ao salvar o corte."
		return
	filename = path.get_file()
	if not volume or delta: return
	var writer := Writer.new()
	if not writer.save(volume,target):
		error = "CSV salvo. "+writer.error
		return
	vtk = writer.path.get_file()


func _write_cut(file: FileAccess) -> void:
	var header := PackedStringArray(["plano","i","j","visivel","x_m","y_m","z_m","vx_ms","vy_ms","vz_ms","v_ms",
		"q_local_pa","rho_kg_m3","vx_livre_ms","vy_livre_ms","vz_livre_ms","tempo_s"])
	var suffix := PackedStringArray([str(cut.rho),str(wind.x),str(wind.y),str(wind.z),str(elapsed)])
	var projected := volume!=null
	var local := not cut.density.is_empty()
	if projected:
		var g := volume.grid
		header.append_array(PackedStringArray(["nx","ny","nz","dx_m","dy_m","dz_m","iteracoes","desequilibrio_inicial",
			"desequilibrio_final","saldo_m3s","vazao_imposta_m3s","vx_inicial_ms","vy_inicial_ms","vz_inicial_ms"]))
		for v in [g.n.x,g.n.y,g.n.z,g.dx.x,g.dx.y,g.dx.z,g.iterations,g.initial/g.reference,g.residual/g.reference,g.flux_error]:
			suffix.append(str(v))
		suffix.append(str(volume.bore_measured_m3s) if not volume.aperture_faces.is_empty() else "")
	if local: header.append("rho_local_kg_m3")
	file.store_csv_line(header)
	var axes: String = Slice.LABEL_H[cut.plane]+Slice.LABEL_V[cut.plane].trim_prefix("−")
	for j in Slice.H:
		for i in Slice.W:
			var k := j*Slice.W+i
			var p := cut.position(i,j)
			var v := cut.flow[k]
			var row := PackedStringArray([axes,str(i),str(j),str(cut.mask[k]),str(p.x),str(p.y),str(p.z)])
			for value in [v.x,v.y,v.z,v.length(),cut.quantity(k,2)]:
				row.append(str(value) if cut.mask[k] else "")
			row.append_array(suffix)
			if projected:
				var old := volume.bases[depth].flow[k]
				for value in [old.x,old.y,old.z]:
					row.append(str(value) if volume.bases[depth].mask[k] else "")
			if local: row.append(str(cut.density_at(k)) if cut.mask[k] else "")
			file.store_csv_line(row)


## Na comparação, cada lado tem sua própria máscara e densidade.
## Um branco indica que não havia ar para medir naquela posição.
func _write_pair(file: FileAccess) -> void:
	var header := PackedStringArray(["plano","i","j","x_m","y_m","z_m","projetado","camada",
		"ar_base","ar_atual","vx_base_ms","vy_base_ms","vz_base_ms","v_base_ms","q_base_pa","rho_base_kg_m3",
		"vx_atual_ms","vy_atual_ms","vz_atual_ms","v_atual_ms","q_atual_pa","rho_atual_kg_m3",
		"delta_vx_ms","delta_vy_ms","delta_vz_ms","delta_v_ms","delta_q_pa",
		"vx_livre_base_ms","vy_livre_base_ms","vz_livre_base_ms","tempo_base_s",
		"vx_livre_atual_ms","vy_livre_atual_ms","vz_livre_atual_ms","tempo_atual_s"])
	file.store_csv_line(header)
	var prior := delta.prior
	var axes: String = Slice.LABEL_H[cut.plane]+Slice.LABEL_V[cut.plane].trim_prefix("−")
	var projected := str(int(volume!=null))
	var layer := str(depth+1)
	var air := prior.field._wind
	var suffix := PackedStringArray([str(air.x),str(air.y),str(air.z),str(base_time),
		str(wind.x),str(wind.y),str(wind.z),str(elapsed)])
	for j in Slice.H:
		for i in Slice.W:
			var k := j*Slice.W+i
			var p := cut.position(i,j)
			var row := PackedStringArray([axes,str(i),str(j),str(p.x),str(p.y),str(p.z),projected,layer,
				str(prior.mask[k]),str(cut.mask[k])])
			_append_reading(row,prior,k)
			_append_reading(row,cut,k)
			if delta.mask[k]==Compare.BOTH:
				var change := delta.flow[k]
				for v in [change.x,change.y,change.z,delta.quantity(k,0),delta.quantity(k,2)]:
					row.append(str(v))
			else:
				for n in 5: row.append("")
			row.append_array(suffix)
			file.store_csv_line(row)


static func _append_reading(row: PackedStringArray,s: Slice,k: int) -> void:
	if not s.mask[k]:
		for i in 6: row.append("")
		return
	var v := s.flow[k]
	for x in [v.x,v.y,v.z,v.length(),s.quantity(k,2),s.density_at(k)]: row.append(str(x))
