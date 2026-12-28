extends Node3D
## Particle trails advance in world space, including during aircraft rotation.
const View = preload("res://play/view.gd")
const Region = preload("res://world/region.gd")
const Flight = preload("res://sim/flight.gd")
const PLUME = preload("res://world/plume.gdshader")
var smoke: GPUParticles3D
var flames: GPUParticles3D
var dust: GPUParticles3D
var sparks: GPUParticles3D
var spray: GPUParticles3D
var firelight := OmniLight3D.new()
var rain := ColorRect.new()
var weather := ShaderMaterial.new()
var cooldown := 0.0
var elapsed := 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless": return
	smoke = _particles(0,220,3.1,4.6, Color(.145,.142,.136,.68),1.7)
	flames = _particles(1,86,.22,1.8,Color(1.,.47,.03,.96),2.6)
	dust = _particles(2,42,1.62,3.3,Color(.53,.43,.31,.56),6.7)
	sparks = _particles(3,65,.63,.52,Color(1.,.55,.11,.96),15.4)
	spray = _particles(2,86,1.25,3.5,Color(.83,.93,1.,.95),11.)
	for burst in [dust,sparks,spray]:
		burst.one_shot = true
		burst.explosiveness = .78
	firelight.light_color = Color("ff913e")
	firelight.omni_range = 4.5
	firelight.light_energy = 0.
	add_child(firelight)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	layer.add_child(rain)
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	weather.shader = preload("res://world/rain.gdshader")
	rain.material = weather
	rain.visible = false


func _particles(kind: int,count: int,life: float,diameter: float,tint: Color,force: float) -> GPUParticles3D:
	var emitter := GPUParticles3D.new()
	emitter.amount = count
	emitter.lifetime = life
	emitter.local_coords = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3.ONE*-245.,Vector3.ONE*490.)
	emitter.emitting = false
	emitter.fixed_fps = 60
	emitter.interpolate = true
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = .20 if kind < 2 else .46
	mat.gravity = Vector3(0.,1.07 if kind < 2 else -9.81,0.)
	mat.initial_velocity_min = force*.45
	mat.initial_velocity_max = force
	mat.spread = 45. if kind < 2 else 67.
	mat.direction = Vector3.UP
	mat.scale_min = .58
	mat.scale_max = 1.22
	mat.lifetime_randomness = .22
	emitter.process_material = mat
	var shape := QuadMesh.new()
	shape.size = Vector2.ONE*diameter
	var shader := ShaderMaterial.new()
	shader.shader = PLUME
	shader.set_shader_parameter("kind",kind)
	shader.set_shader_parameter("tint",tint)
	shape.material = shader
	emitter.draw_pass_1 = shape
	add_child(emitter)
	return emitter


func reset() -> void:
	if smoke == null: return
	for p in [smoke,flames,dust,sparks,spray]:
		p.restart()
		p.emitting = false
	rain.visible = false
	firelight.light_energy = 0.
	cooldown = 0.


func event(ev: Dictionary,f: Flight) -> void:
	if smoke == null or cooldown > 0.: return
	if ev.type not in [&"touchdown",&"detach",&"damage",&"crash"]: return
	if ev.kind == &"fire" or ev.severity<.045: return
	var particle := dust
	if ev.kind == &"water": particle = spray
	elif ev.kind not in [&"grass",&"dirt"] and ev.type != &"touchdown": particle = sparks
	if ev.type == &"touchdown" and ev.kind == &"paved" and ev.severity<.26: return
	particle.global_position = ev.position
	particle.amount_ratio = clampf(ev.severity*1.8,.16,1.)
	particle.process_material.direction = (Vector3.UP*12. + f.velocity*.15).normalized()
	particle.restart()
	particle.emitting = true
	cooldown = .09


func update(camera: View, f: Flight, env: Region,dt: float,flying: bool,front: bool) -> void:
	if smoke == null: return
	var live := 1.0 if flying else 0.0
	elapsed += dt*live
	cooldown = maxf(0.,cooldown-dt)
	for p in [smoke,flames,dust,sparks,spray]: p.speed_scale = live
	var storm := env.weather == 2 and not front
	rain.visible = storm
	if storm:
		weather.set_shader_parameter("clock",elapsed)
		weather.set_shader_parameter("glass",camera.cockpit)
		weather.set_shader_parameter("side_drift",clampf(f.wind.dot(camera.basis.x)*.038,-.34,.34))
		weather.set_shader_parameter("speed",minf(1.35,f.tas_kt*.01))
		weather.set_shader_parameter("strength",.86 if camera.cockpit else .78)
	var source := f.position+f.basis*Vector3(.0,.17,-1.34)
	var burning: bool = not front and f.fire > .01 and not f.detached[&"engine"] and not f.in_water
	var smoky: bool = not front and (burning or (f.damage[&"engine"]>.51 and not f.detached[&"engine"])) and not f.in_water
	flames.emitting = burning
	smoke.emitting = smoky
	if smoky:
		smoke.global_position = source
		smoke.amount_ratio = .22 + f.fire*.78
		smoke.process_material.gravity = Vector3.UP*1.6 + f.wind*.6
	if burning:
		flames.global_position = source-f.basis.z*.04
		flames.amount_ratio = .19 + .81*f.fire
		firelight.global_position = source + Vector3.UP*.54
		firelight.light_energy = f.fire*(3.8+.68*sin(47.*elapsed)+.91*cos(27.*elapsed))
	else: firelight.light_energy = 0.
