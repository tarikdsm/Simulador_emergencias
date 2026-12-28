extends RefCounted
## Ambiente de bancada determinístico. Sem dependência da cena ou da GPU.

var level := 0.0
var kind: StringName = &"paved"
var air := Vector3.ZERO
var obstacles


func ground(_x: float, _z: float) -> float:
	return level


func surface(_x: float, _z: float) -> StringName:
	return kind


func wind(_position: Vector3) -> Vector3:
	return air


func may_hit(a: Vector3, b: Vector3, radius: float) -> bool:
	return obstacles != null and obstacles.may_hit(a, b, radius)


func sweep(a: Vector3, b: Vector3, radius: float) -> Dictionary:
	if obstacles != null:
		return obstacles.sweep(a, b, radius)
	return {}
