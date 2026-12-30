extends Camera3D

const Trainer = preload("res://aircraft/trainer.gd")
const Flight = preload("res://sim/flight.gd")
const Region = preload("res://world/region.gd")
const MAX_TURN := 2.0
const MAX_TILT := 1.34
const MAX_BANK := .70
const RETURN_DELAY := 1.35
const RETURN_RAMP := .18
const RETURN_RATE := deg_to_rad(240.)

var cockpit := false
var look := Vector2.ZERO
var shake := 0.
var _heading := 0.
var _elevation := 0.
var _bank := 0.
var _cut := true
var _eye := Transform3D.IDENTITY
var _last_target := Vector3.INF
var _last_input := 0.
var _last_arm := Vector3.ZERO
var _avoiding := false
var _crash_blend := 0.


func _ready() -> void:
	far = 23500.
	current = true


func reset(inside: bool) -> void:
	cockpit = inside
	shake = 0.
	_cut = true
	look = Vector2.ZERO
	_last_input = 0.
	_last_target = Vector3.INF
	_last_arm = Vector3.ZERO
	_avoiding = false
	_crash_blend = 0.
	fov = Trainer.FOV if cockpit else 52.
	near = .035 if cockpit else .17


func orbit(stick: Vector2, mouse_motion: Vector2, speed: float, dt: float) -> void:
	if stick.length_squared() < .00001 and mouse_motion == Vector2.ZERO:
		_last_input += dt
		if not cockpit and look != Vector2.ZERO and _last_input > RETURN_DELAY:
			# O azimute já está em [−π, π). Voltar pelo arco mais curto.
			var ramp := smoothstep(RETURN_DELAY, RETURN_DELAY + RETURN_RAMP, _last_input)
			var step := minf(RETURN_RATE * dt, look.length() * (1. - exp(-5.75 * dt)))
			look = look.move_toward(Vector2.ZERO, ramp * step)
		return
	_last_input = 0.
	var delta := (stick*dt*2.56 + mouse_motion*.003) * speed
	look.x = wrapf(look.x - delta.x,-PI,PI)
	look.y = clampf(look.y - delta.y,-1.0,1.23)
	if cockpit: look.x = clampf(look.x,-2.21,2.21)


func follow(f: Flight, a: Trainer, region: Region, dt: float) -> void:
	var t := f.time_s
	var body := a.global_transform
	var gait := f.gs_kt * .000093 if f.on_ground else 0.
	var turbulence := .0019 if region.weather == 2 else 0.
	var amp := minf(.055, shake*.035 + gait + turbulence)
	shake = move_toward(shake,0.,dt*1.52)
	if cockpit:
		_eye = a.eye()
		var turn := Basis(Vector3.UP,look.x) * Basis(Vector3.RIGHT, look.y)
		var wobble := Vector3(amp*.37*sin(t*66.),amp*sin(t*49.),0.)
		global_transform = body * Transform3D(turn * _eye.basis, _eye.origin + wobble)
	else:
		var cut := _cut or _last_target.distance_squared_to(body.origin) > 10000.
		_follow_attitude(body.basis,f,dt,cut)
		_crash_blend = move_toward(_crash_blend,float(f.crashed),1. if cut else dt*3.6)
		var spread := smoothstep(0.,1.,_crash_blend)
		var anchor := body.origin + Vector3.UP * lerpf(1.84,.72,spread)
		var radius := lerpf(15.1,20.2,spread)+clampf(f.tas_kt*.015,0,2.5)
		var arm := Basis(Vector3.UP,_heading + look.x) * Basis(Vector3.RIGHT,clampf(_elevation + look.y - .17,-1.46,.8))
		var camera_position := anchor + arm.z * radius
		camera_position.y = maxf(camera_position.y,region.ground(camera_position.x,camera_position.z)+1.32)
		position = _line_of_sight(region,anchor,camera_position,dt,cut)
		# A wall immediately behind the anchor can force a vertical view.
		var up := -Vector3(arm.z.x,0.,arm.z.z).normalized() if position.direction_to(anchor).abs().y>.9999 else Vector3.UP
		# Reconstruir a orientação unitária. Conservar a escala anterior
		# em cada look_at acumulava erro em voos longos e trocas de câmera.
		basis = Basis.looking_at(anchor-position,up)*Basis(Vector3.BACK,-_bank)
		position += basis.y * amp * 4.7 * sin(t*53.)
	_last_target = body.origin
	_cut = false


func _follow_attitude(body: Basis, f: Flight, dt: float, cut: bool) -> void:
	# Na vertical a proa horizontal é indeterminada. Reduzir o ganho
	# antes de atravessá-la evita reagir a uma troca de 180° nos ângulos.
	var horizontal := Vector2(body.z.x,body.z.z)
	var gain := smoothstep(.10,.45,horizontal.length())
	var track := atan2(body.z.x,body.z.z)
	if cut and gain<.01:
		var velocity := Vector2(f.velocity.x,f.velocity.z)
		track = atan2(-velocity.x,-velocity.y) if velocity.length()>1. else 0.
	var pitch := clampf(-asin(clampf(body.z.y,-1.,1.)),-.97,.97)
	var bank := atan2(-body.x.y,body.y.y)
	# As duas representações de dorso, +π e −π, devem pedir o mesmo
	# horizonte. Nas curvas usuais a inclinação da câmera fica inalterada.
	bank = gain*lerpf(bank,sin(bank),smoothstep(.61,1.5,absf(bank)))
	if f.crashed:
		track = track if cut else _heading
		pitch = -.12
		bank = 0.
	if cut:
		_heading = track
		_elevation = pitch*.68
		_bank = bank*.22
		return
	var turn := angle_difference(_heading,track)
	if absf(turn)>PI-.0001: turn = PI
	_heading += clampf(turn*(1.-exp(-7.1*gain*dt)),-MAX_TURN*dt,MAX_TURN*dt)
	_elevation += clampf((pitch*.68-_elevation)*(1.-exp(-4.6*dt)),-MAX_TILT*dt,MAX_TILT*dt)
	_bank += clampf((bank*.22-_bank)*(1.-exp(-5.1*dt)),-MAX_BANK*dt,MAX_BANK*dt)


## Slide the desired eye along an obstacle instead of jumping through it
## when a wing strikes the wall. The relative arm follows the moving plane.
func _line_of_sight(region: Region,anchor: Vector3,wish: Vector3,dt: float,cut: bool) -> Vector3:
	var hit := region.sweep(anchor,wish,.86)
	var blocked := not hit.is_empty()
	var eye := _slide(anchor,wish,hit) if blocked else wish
	if (blocked or _avoiding) and not cut and dt>0.:
		eye = (anchor+_last_arm).move_toward(eye,dt*49.)
	if blocked or _avoiding:
		eye.y = maxf(eye.y,region.ground(eye.x,eye.z)+1.32)
		# Never smooth through a second face or leave the lens inside a roof.
		var start := anchor
		for i in 3:
			hit = region.sweep(start,eye,.36)
			if hit.is_empty(): break
			eye = _slide(start,eye,hit)
			if i==0 and not cut and dt>0. and hit.t>.0001:
				# Travel inwards on the unobstructed side of a thin pole
				# before orbiting past it. An instantaneous slide can snap.
				var approach := (anchor+_last_arm).move_toward(eye,dt*49.)
				var clear := region.sweep(anchor,approach,.36).is_empty()
				if not clear:
					# A diagonal approach cuts the corner of a narrow post.
					# Retract toward the same side while lifting the eye.
					var raised := anchor+_last_arm*.58+Vector3.UP*5.2
					approach = (anchor+_last_arm).move_toward(raised,dt*49.)
					clear = region.sweep(anchor,approach,.36).is_empty()
				if clear:
					eye = approach
					eye.y = maxf(eye.y,region.ground(eye.x,eye.z)+1.32)
					break
			eye.y = maxf(eye.y,region.ground(eye.x,eye.z)+1.32)
			if hit.t<=.0001: start = hit.position+hit.normal*.4
	_avoiding = blocked or eye.distance_squared_to(wish)>.0001
	_last_arm = eye-anchor
	return eye


static func _slide(anchor: Vector3,eye: Vector3,hit: Dictionary) -> Vector3:
	var normal: Vector3 = hit.normal
	var surface: Vector3 = hit.position+normal*.64
	var gap := (surface-eye).dot(normal)
	eye += normal*maxf(0.,gap)
	# Keep the tail in frame against a perpendicular wall. Only a horizontal
	# normal can be raised safely along the face.
	var span := eye-anchor
	if absf(normal.y)<.1 and span.length_squared()<64.:
		eye.y = anchor.y+sqrt(maxf(0.,64.-span.x*span.x-span.z*span.z))
	return eye


## Optional black-box inspection. Stay in the local frame of the affected
## wing, including structural flex and the flight of a separated panel.
func inspect_left(f: Flight, a: Trainer, region: Region, hit: Vector3, elapsed: float, underside := false) -> void:
	var bent := hit + Flight.Structure.offset(f.flex.wing_l,hit)
	var wing: Transform3D = a.parts.wing_l.global_transform
	var center: Vector3 = wing * (bent-a.rest.wing_l.origin)
	var track := smoothstep(-.62,2.8,elapsed)
	var radius := 2.84 - .66*track
	var swing := -.91 - track*.82 + look.x
	var tilt := clampf(-.52 - .34*track + look.y,-1.49,1.46)
	if underside:
		radius = 2.26 - .27*track
		swing = -1.07 - track*.61 + look.x
		tilt = clampf(.59+.23*track+look.y,-1.49,1.46)
	var b := wing.basis.orthonormalized()
	var arm := b * Basis(Vector3.UP,swing) * Basis(Vector3.RIGHT,tilt)
	var eye_point := center + arm.z*radius
	eye_point.y = maxf(eye_point.y,region.ground(eye_point.x,eye_point.z)+.35)
	var target := center + arm.y*lerpf(.27,-.143,smoothstep(-.043,.068,elapsed))
	if underside: target = center - arm.y*lerpf(.038,.21,smoothstep(-.009,.024,elapsed))
	# A short, damped mechanical impulse only while crossing the sheet.
	if elapsed>=0. and elapsed<.27:
		eye_point += arm.y*(.044*exp(-elapsed*16.)*sin(elapsed*117.))
	near = .028
	fov = 43.
	look_at_from_position(eye_point,target,arm.y)


func showcase(aircraft: Trainer, t: float, wide: bool) -> void:
	# Slow tracking shot, with the aircraft framed to the right of the menu.
	fov = 43.0
	near = .17
	var b := aircraft.global_basis
	var a := aircraft.global_position
	var angle := .84 + .20*sin(t*.083)
	var offset := (b.x * -sin(angle) - b.z * cos(angle))
	var distance := 16.5 if wide else 14.65
	var eye := a + offset * distance + Vector3.UP * (2.9+.75*sin(t*.095))
	var towards := a-eye
	var right := towards.cross(Vector3.UP).normalized()
	look_at_from_position(eye, a - right*distance*(.292 if wide else .196) + Vector3.UP*.15)
