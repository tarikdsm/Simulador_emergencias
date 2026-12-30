# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Linha sustentadora de Prandtl para uma asa trapezoidal de dois lados.
## A deriva usa a metade positiva com reflexão na raiz. A geometria é
## imutável depois de prepare(). Todas as posições pertencem ao corpo.
const N := 32
const HALF := N/2
const CHANNELS := ["aileron","elevator","rudder","flaps"]
const LABELS := [["Asa E","Asa D"],["Cauda E","Cauda D"],["Deriva","Deriva"]]
var kind := 0
var root := Vector3.ZERO
var span := 0.
var chords := Vector2.ZERO
var sweep := 0.
var dihedral := 0.
var alpha0 := Vector2.ZERO
var lift_slope := 0.
var cl_max := 0.
var cd0 := 0.
var cm0 := 0.
var area := 0.
var mean_chord := 0.
var aspect := 0.
var controls: Array[Dictionary] = []
var _r := PackedFloat64Array()
var _chord := PackedFloat64Array()
var _weight := PackedFloat64Array()
var _coeff := PackedFloat64Array()
var _zero := PackedFloat64Array()
var _bounds := PackedVector3Array()
var _axes := PackedVector3Array()


## Parcelas da integração, da raiz à ponta de E e depois de D.
## Pertencem à balança que as pediu. A matriz é compartilhada com a polar.
class Stations:
	var arms := PackedVector3Array()
	var forces := PackedVector3Array()
	var moments := PackedVector3Array()

	func _init() -> void:
		arms.resize(N)
		forces.resize(N)
		moments.resize(N)


func prepare() -> bool:
	# Γ = 2 b V Σ Aₙ sen(nθ). Discretização por colocação, pontos
	# internos em θ de 0 a π. A matriz só depende da planta e do perfil.
	var b := span*2. if kind==2 else span
	area = .5*span*(chords.x+chords.y)
	mean_chord = 2.*(chords.x*chords.x+chords.x*chords.y+chords.y*chords.y)/(3.*(chords.x+chords.y))
	aspect = b*b/(area*(2. if kind==2 else 1.))
	var op := PackedFloat64Array()
	var lift := PackedFloat64Array()
	op.resize(2*N*N)
	lift.resize(N*N)
	for i in N:
		var theta := (i+1)*PI/(N+1.)
		var along := -cos(theta)
		var chord := lerpf(chords.x,chords.y,absf(along))
		_r.append(along)
		_chord.append(chord)
		_zero.append(lerpf(alpha0.x,alpha0.y,absf(along)))
		_weight.append(.5*b*chord*sin(theta)*PI/(N+1.))
		for j in N:
			var sn := sin((j+1)*theta)
			lift[i*N+j] = (4.*b/chord)*sn
			op[2*i*N+j] = lift[i*N+j]/lift_slope+(j+1)*sn/sin(theta)
		op[2*i*N+N+i] = 1.
	if not _inverse(op): return false
	_coeff.resize(N*N)
	for i in N:
		for j in N:
			var sum_ := 0.
			for k in N: sum_ += lift[i*N+k]*op[2*k*N+N+j]
			_coeff[i*N+j] = sum_
	for side in [-1.,1.]:
		var axis := Vector3.UP if kind==2 else Vector3.RIGHT.rotated(Vector3.BACK,side*dihedral)
		var rise := 0. if kind==2 else tan(dihedral)
		var reach := Vector3(0.,1.,tan(sweep)) if kind==2 else Vector3(side,rise,tan(sweep))
		_axes.append(axis)
		_bounds.append(reach*(b*.5))
	return true


static func _inverse(op: PackedFloat64Array) -> bool:
	# Gauss–Jordan com pivoteamento parcial sobre [B | I].
	const STRIDE := N*2
	for j in N:
		var pivot := j*STRIDE
		for row in range(j+1,N):
			if absf(op[row*STRIDE+j])>absf(op[pivot+j]): pivot = row*STRIDE
		var dest := j*STRIDE
		if absf(op[pivot+j])<1.e-10: return false
		if pivot!=dest:
			for k in range(j,STRIDE):
				var tmp := op[dest+k]
				op[dest+k] = op[pivot+k]
				op[pivot+k] = tmp
		var divisor := op[dest+j]
		for k in range(j,STRIDE): op[dest+k] /= divisor
		for row in N:
			if row==j: continue
			var start := row*STRIDE
			var factor := op[start+j]
			for k in range(j,STRIDE): op[start+k] -= factor*op[dest+k]
	return true


## Área acumulada relativa de uma semiasa trapezoidal, da raiz até r.
func _fraction(r: float) -> float:
	return r*(2.*chords.x+(chords.y-chords.x)*r)/(chords.x+chords.y)


## Cada estação representa uma fração da área segundo os mesmos pesos
## usados nas forças. Intersectar uma vez na montagem mantém a resposta
## contínua ao mover a borda da faixa, mesmo entre duas estações.
func add_control(band: Dictionary) -> void:
	var first := _fraction(band.first)
	var last := _fraction(band.last)
	var total := 0.
	for i in range(HALF,N): total += _weight[i]
	var overlap := PackedFloat64Array()
	var previous := 0.
	var sum_ := 0.
	for i in range(HALF,N):
		sum_ += _weight[i]
		var end := sum_/total
		var covered := maxf(0.,minf(end,last)-maxf(previous,first))
		overlap.append(covered/(end-previous))
		previous = end
	band.coverage = overlap
	controls.append(band)


func _angles(wind: Vector3, wash: float, commands: Vector4, inputs: PackedFloat64Array,
		camber: PackedFloat64Array, attack: PackedFloat64Array) -> void:
	camber.resize(N)
	camber.fill(0.)
	for i in 2:
		var cross := Vector3.BACK.cross(_axes[i])
		var normal := wind.dot(cross)
		attack.append(atan2(normal,wind.z)-wash if absf(normal)+absf(wind.z)>.000001 else 0.)
	for spec in controls:
		var cmd := commands[spec.channel]
		if cmd==0.: continue
		var coverage: PackedFloat64Array = spec.coverage
		for side in 2:
			var limits: Vector2 = spec.limits[side]
			var rotation := minf(cmd,limits.y) if spec.channel==3 else absf(cmd)*(limits.x if cmd<0. else limits.y)
			var shift: float = rotation*spec.gain[side]
			if shift==0.: continue
			for j in HALF:
				var id := HALF+j if side else HALF-1-j
				camber[id] += shift*coverage[j]
	for i in N:
		inputs.append(attack[i/HALF]-_zero[i]+camber[i])


func loads(wind: Vector3, wash: float, commands: Vector4, output: Array[Dictionary],
		stations: Stations = null) -> float:
	# Cargas referidas a q = 1 Pa. A direção inclui o ângulo do vento,
	# a redução da pressão projetada depende do cosseno da derrapagem.
	var rhs := PackedFloat64Array()
	var camber := PackedFloat64Array()
	var attack := PackedFloat64Array()
	_angles(wind,wash,commands,rhs,camber,attack)
	var total := 0.
	for side in range(1 if kind==2 else 0,2):
		var force := Vector3.ZERO
		var moment := Vector3.ZERO
		var integrated := 0.
		var axis := _axes[side]
		var local := wind.slide(axis)
		var pressure := local.length_squared()
		var drag_axis := local.normalized()
		var lift_axis := drag_axis.cross(axis)
		for i in range(side*HALF,(side+1)*HALF):
			var linear := 0.
			for j in N: linear += _coeff[i*N+j]*rhs[j]
			var induced := rhs[i]-linear/lift_slope
			var ratio := absf(linear)/cl_max
			var cl := linear
			if ratio>.8: cl = signf(linear)*cl_max*(1.-.2*exp(-5.*(ratio-.8)))
			var section := attack[side]+camber[i]
			var separated := maxf(smoothstep(1.,1.78,ratio),smoothstep(.25,.58,absf(attack[side])))
			var drag := cd0+.006*cl*cl+.37*camber[i]*camber[i]+cl*induced
			# Fora do regime linear, transição de jogo para a placa separada.
			var cd := lerpf(maxf(0.,drag),cd0+1.54*sin(section)*sin(section),separated)
			cl = lerpf(cl,.78*sin(2.*section),separated)
			var cm := (cm0-.24*camber[i])*(1.-separated)
			var weight := pressure*_weight[i]
			var part := (lift_axis*cl+drag_axis*cd)*weight
			var arm := root+_bounds[side]*absf(_r[i])
			var torque := arm.cross(part)+axis*(cm*weight*_chord[i])
			force += part
			moment += torque
			if stations:
				var id := i if side else HALF-1-i
				stations.arms[id] = arm
				stations.forces[id] = part
				stations.moments[id] = torque
			integrated += weight*cl
		var centroid := (chords.x+2.*chords.y)/(3.*(chords.x+chords.y))
		var arm := root+_bounds[side]*centroid
		var tip := root+_bounds[side]
		total += integrated
		output.append({"arm":arm,"force":force,"moment":moment,"label":LABELS[kind][side],
			"id":[&"foil",&"stabilizer",&"fin"][kind],"normal_load":integrated,
			"a":root if side else tip,"b":tip if side else root,"core":.23*mean_chord})
	return total
