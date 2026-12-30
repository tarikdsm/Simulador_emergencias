# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Registro opcional, em tempo de simulação. O gravador somente lê a
## bancada. Cada arquivo recebe uma amostra inicial e até 120 s a 120 Hz.
const Tunnel := preload("res://sim/tunnel.gd")
const Scan := preload("res://sim/tunnel_scan.gd")
const HZ := 120
const LIMIT := 120*HZ
var active := false
var path := ""
var tick := 0
var segment := 0
var _file: FileAccess
var _keys := PackedStringArray()
var _last_s := 0.


static func values(row: Dictionary,keys: PackedStringArray,head: PackedStringArray) -> PackedStringArray:
	for name_ in keys:
		if row.q_pa<.01 and name_ in ["cl","cd","cm"]: head.append("")
		else: head.append(String.num(row[name_],10))
	return head


## A gravação distingue o estado instantâneo das medições em equilíbrio.
## Receber uma curva de base apenas se os dois eixos forem comparáveis.
static func write_scan(file: FileAccess, scan: Scan, base: Dictionary, previous: Scan) -> void:
	var keys := PackedStringArray(scan.current.keys())
	var header := PackedStringArray(["amostra"])
	header.append_array(keys)
	file.store_csv_line(header)
	if not base.is_empty():
		file.store_csv_line(values(base,keys,PackedStringArray(["base"])))
	file.store_csv_line(values(scan.current,keys,PackedStringArray(["atual"])))
	for point in scan.samples:
		file.store_csv_line(values(point,keys,PackedStringArray(["varredura"])))
	if previous:
		for point in previous.samples:
			file.store_csv_line(values(point,keys,PackedStringArray(["varredura_base"])))


func start(b: Tunnel, folder := "user://ensaios") -> bool:
	if active or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK: return false
	var stamp := "serie-"+Time.get_datetime_string_from_system().replace(":","-")
	path = folder.path_join(stamp+".csv")
	var serial := 0
	while FileAccess.file_exists(path):
		serial += 1
		path = folder.path_join(stamp+"-%02d.csv" % serial)
	_file = FileAccess.open(path,FileAccess.WRITE)
	if not _file: return false
	tick = 0
	segment = 0
	active = true
	var row := b.snapshot()
	_keys = PackedStringArray(row.keys())
	var labels := PackedStringArray(["tick","series_s","segment"])
	labels.append_array(_keys)
	_file.store_csv_line(labels)
	return _write(row)


func record(b: Tunnel) -> bool:
	if not active: return false
	tick += 1
	if b.elapsed<=_last_s: segment += 1
	if not _write(b.snapshot()): return false
	return stop() if tick>=LIMIT else true


func _write(row: Dictionary) -> bool:
	_last_s = row.elapsed_s
	var head := PackedStringArray([str(tick),String.num(tick/float(HZ),9),str(segment)])
	_file.store_csv_line(values(row,_keys,head))
	if tick%HZ==0: _file.flush()
	if _file.get_error()==OK: return true
	stop()
	return false


func stop() -> bool:
	if not active: return false
	_file.flush()
	var status := _file.get_error()
	_file.close()
	_file = null
	active = false
	return status==OK
