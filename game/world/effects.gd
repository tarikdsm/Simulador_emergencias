extends Node3D
## Particle trails advance in world space, including during aircraft rotation.
const View = preload("res://play/view.gd")
const Region = preload("res://world/region.gd")
const Flight = preload("res://sim/flight.gd")
const Warmup = preload("res://world/weather_warmup.gd")
const PLUME = preload("res://world/plume.gdshader")
var smoke: GPUParticles3D
var flames: GPUParticles3D
var dust: GPUParticles3D
var sparks: GPUParticles3D
var spray: GPUParticles3D
var firelight: OmniLight3D
var rain: MultiMeshInstance3D
var _drops := ShaderMaterial.new()
var _beads := ShaderMaterial.new()
var _wet_window: MeshInstance3D
var cooldown := 0.0
var elapsed := 0.0


func bind_windows(glazing: MeshInstance3D) -> void:
	if DisplayServer.get_name() == "headless": return
	# A película de água acompanha o vidro, inclusive se a cabine for danificada.
	# Não altera o acabamento, as transparências ou as superfícies da aeronave.
	if is_instance_valid(_wet_window):
		_wet_window.free()
	_wet_window = MeshInstance3D.new()
	_wet_window.mesh = glazing.mesh
	_beads.shader = preload("res://world/weather_glass.gdshader")
	_beads.render_priority = 90
	_wet_window.material_override = _beads
	_wet_window.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wet_window.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_wet_window.visible = false
	glazing.add_child(_wet_window)
	Warmup.once(_wet_window, _beads)


func _ready() -> void:
	if DisplayServer.get_name() == "headless": return
	firelight = OmniLight3D.new()
	_prepare_rain()
	smoke = _particles(0,355,2.8,4.79, Color(.158,.15,.147,.47),2.14)
	smoke.process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smoke.process_material.inherit_velocity_ratio = .32
	flames = _particles(1,111,.344,1.32,Color(1.,.47,.03,.96),5.7)
	flames.local_coords = true
	flames.process_material.spread = 24.
	flames.process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	flames.process_material.emission_box_extents = Vector3(.36,.125,.32)
	flames.process_material.gravity = Vector3(0,3.7,0)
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


func _prepare_rain() -> void:
	_drops.shader = preload("res://world/rain.gdshader")
	_drops.render_priority = -20
	var particle := QuadMesh.new()
	particle.material = _drops
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.mesh = particle
	field.instance_count = 23552
	# As posições e velocidades vêm de INSTANCE_ID no vertex shader.
	field.custom_aabb = AABB(Vector3.ONE * -18., Vector3.ONE * 36.)
	rain = MultiMeshInstance3D.new()
	rain.multimesh = field
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	rain.visible = false
	add_child(rain)
	Warmup.once(rain, _drops)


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
	if is_instance_valid(_wet_window): _wet_window.visible = false
	firelight.light_energy = 0.
	cooldown = 0.


func event(ev: Dictionary,f: Flight) -> void:
	if smoke == null or cooldown > 0.: return
	if ev.type not in [&"touchdown",&"detach",&"damage",&"crash"]: return
	if ev.kind in [&"fire",&"meteor",&"hail"] or ev.severity<.045: return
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


func update(camera: View, f: Flight, env: Region,dt: float,flying: bool,front: bool,local_rain := 0.) -> void:
	if smoke == null: return
	var live := 1.0 if flying else 0.0
	elapsed += dt*live
	cooldown = maxf(0.,cooldown-dt)
	for p in [smoke,flames,dust,sparks,spray]: p.speed_scale = live
	var storm := env.weather == 2 and not front
	var wet := 1. if storm else (0. if front else local_rain)
	rain.visible = storm
	if is_instance_valid(_wet_window):
		_wet_window.visible = wet>.003 and camera.cockpit
		if _wet_window.visible:
			_beads.set_shader_parameter(&"clock",env.clock)
			_beads.set_shader_parameter(&"speed",clampf(f.tas_kt/102.,0.,1.))
			_beads.set_shader_parameter(&"intensity",wet)
	if storm:
		rain.global_position = camera.global_position
		_drops.set_shader_parameter(&"clock", env.clock)
		_drops.set_shader_parameter(&"cockpit", camera.cockpit)
		_drops.set_shader_parameter(&"airflow", f.wind - f.velocity)
		_drops.set_shader_parameter(&"drift", env.wind_offset + Vector3(5.7, 0., 2.6))
	combustion(f,dt,front)


func combustion(f: Flight,dt: float,front: bool) -> void:
	var source := f.position+f.basis*Vector3(.02,.373,-1.67)
	var active := Flight.EngineBay.active_fraction(f)
	var burning := not front and active>0.
	var smoky: bool = not front and not f.detached.engine and not f.in_water and (f.fire>0. or f.damage.engine>.51)
	if flames.emitting and not burning:
		flames.restart(true)
	flames.emitting = burning
	smoke.emitting = smoky
	if smoky:
		# Distribute new smoke over the swept exhaust path, even at low FPS.
		var span := clampf(f.velocity.length() * dt * .64,.275,2.15)
		smoke.global_transform = Transform3D(f.basis,source+f.basis.z*span)
		smoke.process_material.emission_box_extents = Vector3(.34,.23,span)
		smoke.process_material.direction = f.basis.transposed() * Vector3.UP
		smoke.amount_ratio = (.22 + f.fire*.78) if burning or f.damage.engine>.51 else f.fire
		smoke.process_material.gravity = Vector3.UP*1.6 + f.wind*.6
	if burning:
		flames.global_transform = Transform3D(f.basis,source-f.basis.z*.04)
		var local_up := f.basis.transposed()*Vector3.UP
		flames.process_material.direction = (local_up + Vector3.BACK*clampf(f.tas_kt*.026,0.,2.)).normalized()
		flames.process_material.gravity = local_up*5.75
		flames.amount_ratio = .19 + .81*active
		firelight.global_position = source + Vector3.UP*.54
		firelight.light_energy = active*(3.8+.68*sin(47.*elapsed)+.91*cos(27.*elapsed))
	else: firelight.light_energy = 0.
