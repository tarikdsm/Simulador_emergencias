# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Comparação cinemática nos eixos do mundo. Só lê os dois instantes.
## Ordenar pelo relógio da gravação mesmo quando o jogador volta no tempo.
var mark := -1
var reference := Vector3.ZERO
var first := 0
var last := 0
var speed_a := 0.
var speed_b := 0.
var angle_a := 0.
var angle_b := 0.
var horizontal := 0.
var by_speed := 0.
var by_slope := 0.


static func horizontal_speed(v: Vector3) -> float:
	# O mesmo cálculo em precisão dupla para a leitura e o balanço de forças.
	return sqrt(v.x*v.x+v.z*v.z)


func pin(at: int, velocity: Vector3) -> void:
	mark = at
	reference = velocity


func measure(at: int, velocity: Vector3) -> void:
	first = mini(at,mark)
	last = maxi(at,mark)
	var a := reference if at>=mark else velocity
	var b := velocity if at>=mark else reference
	var ha := horizontal_speed(a)
	var hb := horizontal_speed(b)
	# Usar o mesmo módulo horizontal em h e no cosseno. Assim a soma
	# fecha até para uma trajetória quase vertical ou rumo invertido.
	speed_a = sqrt(ha*ha+a.y*a.y)
	speed_b = sqrt(hb*hb+b.y*b.y)
	angle_a = atan2(a.y,ha) if speed_a>0. else 0.
	angle_b = atan2(b.y,hb) if speed_b>0. else 0.
	var ca := ha/speed_a if speed_a>0. else 0.
	var cb := hb/speed_b if speed_b>0. else 0.
	# Em repouso a direção é indefinida. Atribuir a variação inteira
	# à rapidez no caso de saída ou chegada com velocidade nula.
	if speed_a==0.: ca = cb
	if speed_b==0.: cb = ca
	horizontal = hb-ha
	by_speed = .5*(ca+cb)*(speed_b-speed_a)
	by_slope = .5*(speed_a+speed_b)*(cb-ca)
