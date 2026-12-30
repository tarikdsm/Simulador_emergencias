# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Eixos declarados no arquivo pelo modelador. Não há inversão de escala.
const UNITS := ["Metros","Centímetros","Milímetros","Polegadas","Pés"]
const METRES := [1.,.01,.001,.0254,.3048]
const AXES := ["+Y","−Y","+Z","−Z","+X","−X"]
const V := [Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD,Vector3.RIGHT,Vector3.LEFT]
var path := ""
var unit := 0
var up := 0
var front := 3


func _init(file := "") -> void:
	path = file
	if file.get_extension().to_lower()=="stl":
		# Convenção inicial para CAD. Sempre pedir uma confirmação visual
		# de unidade e sentido no painel, pois o STL não os especifica.
		unit = 2
		up = 2
		front = 0


func orient(vertical: bool, delta: int) -> void:
	if vertical:
		up = wrapi(up+delta,0,V.size())
		if absf(V[up].dot(V[front]))>.5: front = 0 if up>=2 else 3
	else:
		for i in V.size():
			front = wrapi(front+delta,0,V.size())
			if absf(V[up].dot(V[front]))<.5: break


func rotation() -> Basis:
	var nose: Vector3 = V[front]
	var top: Vector3 = V[up]
	return Basis(nose.cross(top),top,-nose).transposed()


func name_short() -> String:
	var file := path.get_file()
	if file.length()<=25: return file
	return file.left(17)+"…"+file.right(7)
