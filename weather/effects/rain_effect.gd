extends WeatherEffect
## Pluie proche : GPUParticles3D en coordonnées monde dont l'émetteur suit la caméra (décalé
## contre le vent et en avance sur le déplacement, pour que les gouttes arrivent autour du
## joueur). Gouttes étirées alignées sur leur vitesse (vent compris), arrêtées par les toits
## (effet « occlusion ») ; les éclaboussures sont un sous-émetteur (effet « splash »).
## Le nombre de gouttes suit l'intensité (amount_ratio) ; rien ne tourne sans pluie.

## Nombre maximal de gouttes (intensité 1).
const MAX_DROPS: int = 16000
const LIFETIME: float = 2.6
## Demi-côté de la zone d'émission (m).
const HALF_EXTENT: float = 17.0

var particles := GPUParticles3D.new()
var _process_mat := ParticleProcessMaterial.new()
var _draw_mat := ShaderMaterial.new()
var _last_cam_pos: Vector3 = Vector3.INF
var _cam_velocity: Vector3 = Vector3.ZERO
var _idle_time: float = 0.0


func id() -> StringName:
	return &"rain"


func setup() -> void:
	_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_process_mat.emission_box_extents = Vector3(HALF_EXTENT, 0.5, HALF_EXTENT)
	_process_mat.direction = Vector3.DOWN
	_process_mat.spread = 1.5
	_process_mat.gravity = Vector3.ZERO
	_process_mat.particle_flag_align_y = true
	_process_mat.scale_min = 0.75
	_process_mat.scale_max = 1.25
	_process_mat.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_process_mat.collision_use_scale = false

	_draw_mat.shader = preload("res://weather/shaders/rain_drop.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _draw_mat

	particles.name = "RainParticles"
	particles.amount = MAX_DROPS
	particles.lifetime = LIFETIME
	particles.local_coords = false
	particles.fixed_fps = 60
	particles.interpolate = true
	particles.collision_base_size = 0.02
	particles.process_material = _process_mat
	particles.draw_pass_1 = quad
	particles.visibility_aabb = AABB(Vector3(-45.0, -60.0, -45.0), Vector3(90.0, 80.0, 90.0))
	particles.layers = VFX_LAYER
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = false
	particles.visible = false
	add_child(particles)


func apply(state: WeatherPreset, delta: float) -> void:
	var intensity: float = state.rain_intensity
	weather.set_global(&"weather_rain", intensity)
	if intensity <= 0.001:
		particles.emitting = false
		# On laisse finir les gouttes en l'air, puis plus rien n'est traité.
		_idle_time += delta
		if _idle_time > LIFETIME:
			particles.visible = false
		return
	_idle_time = 0.0
	particles.visible = true
	particles.emitting = true
	# Plus de gouttes que linéaire : la bruine reste clairsemée, l'averse dense.
	particles.amount_ratio = clampf(pow(intensity, 1.4), 0.002, 1.0)

	var fall: Vector3 = Vector3(weather.wind.x, -state.rain_fall_speed, weather.wind.z)
	var speed: float = fall.length()
	_process_mat.direction = fall / speed
	_process_mat.initial_velocity_min = speed * 0.92
	_process_mat.initial_velocity_max = speed * 1.08
	_draw_mat.set_shader_parameter(&"drop_length", state.rain_drop_length)
	_draw_mat.set_shader_parameter(&"drop_width", state.rain_drop_width)
	_draw_mat.set_shader_parameter(&"opacity", state.rain_opacity)
	_follow_camera(state, delta)


func _follow_camera(state: WeatherPreset, delta: float) -> void:
	var cam: Camera3D = weather.camera()
	if cam == null:
		return
	var pos: Vector3 = cam.global_position
	if _last_cam_pos != Vector3.INF and delta > 0.0:
		# Téléportation (nouveau monde) : pas de vitesse aberrante.
		var v: Vector3 = (pos - _last_cam_pos) / delta
		_cam_velocity = _cam_velocity.lerp(v if v.length() < 30.0 else Vector3.ZERO, clampf(delta * 3.0, 0.0, 1.0))
	_last_cam_pos = pos
	# Hauteur d'émission : les gouttes atteignent la caméra vers le tiers de leur vie.
	var height: float = clampf(state.rain_fall_speed * LIFETIME * 0.4, 3.0, 16.0)
	var fall_time: float = height / state.rain_fall_speed
	var drift: Vector3 = Vector3(weather.wind.x, 0.0, weather.wind.z) * fall_time
	var lead: Vector3 = Vector3(_cam_velocity.x, 0.0, _cam_velocity.z) * fall_time
	particles.global_position = pos + Vector3.UP * height - drift + lead
