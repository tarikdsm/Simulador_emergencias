extends Camera3D

const Trainer = preload("res://aircraft/trainer.gd")
const Flight = preload("res://sim/flight.gd")
const Region = preload("res://world/region.gd")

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
	fov = Trainer.FOV if cockpit else 52.
	near = .035 if cockpit else .17


func orbit(stick: Vector2, mouse_motion: Vector2, speed: float, dt: float) -> void:
	if stick.length_squared() < .00001 and mouse_motion == Vector2.ZERO:
		_last_input += dt
		if _last_input > 1.35 and not cockpit:
			look.x = lerp_angle(look.x,0.,1.-exp(-5.75*dt))
			look.y = lerpf(look.y,0.,1.-exp(-5.75*dt))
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
		var track := atan2(body.basis.z.x,body.basis.z.z)
		var pitch := clampf(-asin(clampf(body.basis.z.y,-1.,1.)),-.97,.97)
		var bank := atan2(-body.basis.x.y, body.basis.y.y)
		if f.crashed:
			track = _heading if not _cut else track
			pitch = -.12
			bank = 0.
		var cut := _cut or _last_target.distance_squared_to(body.origin) > 10000.
		_heading = lerp_angle(_heading,track,1.0 if cut else 1.-exp(-7.1*dt))
		_elevation = lerpf(_elevation,pitch*.68,1.0 if cut else 1.-exp(-4.6*dt))
		_bank = lerp_angle(_bank,bank*.22,1.0 if cut else 1.-exp(-5.1*dt))
		var anchor := body.origin + Vector3.UP * (1.84 if not f.crashed else .72)
		var radius := (15.1 if not f.crashed else 20.2)+clampf(f.tas_kt*.015,0,2.5)
		var arm := Basis(Vector3.UP,_heading + look.x) * Basis(Vector3.RIGHT,clampf(_elevation + look.y - .17,-1.46,.8))
		var camera_position := anchor + arm.z * radius
		camera_position.y = maxf(camera_position.y,region.ground(camera_position.x,camera_position.z)+1.32)
		var obstruction := region.sweep(anchor,camera_position,.4)
		if not obstruction.is_empty() and obstruction.t>.21:
			camera_position = anchor.lerp(camera_position, maxf(.29,obstruction.t-.023))
		position = camera_position
		look_at(anchor,Vector3.UP)
		rotate_object_local(Vector3.BACK, -_bank)
		position += basis.y * amp * 4.7 * sin(t*53.)
	_last_target = body.origin
	_cut = false


## Optional black-box inspection. Stay in the local frame of the affected
## wing, including structural flex and the flight of a separated panel.
func inspect_left(f: Flight, a: Trainer, region: Region, hit: Vector3, elapsed: float) -> void:
	var bent := hit + Flight.Structure.offset(f.flex.wing_l,hit)
	var wing: Transform3D = a.parts.wing_l.global_transform
	var center: Vector3 = wing * (bent-a.rest.wing_l.origin)
	var track := smoothstep(-.62,2.8,elapsed)
	var radius := 2.84 - .66*track
	var swing := -.91 - track*.82 + look.x
	var tilt := clampf(-.52 - .34*track + look.y,-1.49,1.46)
	var b := wing.basis.orthonormalized()
	var arm := b * Basis(Vector3.UP,swing) * Basis(Vector3.RIGHT,tilt)
	var eye_point := center + arm.z*radius
	eye_point.y = maxf(eye_point.y,region.ground(eye_point.x,eye_point.z)+.35)
	var target := center + arm.y*lerpf(.27,-.143,smoothstep(-.043,.068,elapsed))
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
