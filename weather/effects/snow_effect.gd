extends WeatherEffect
## Neige légère / grésil : flocons GPUParticles3D en coordonnées monde autour de la caméra,
## chute lente avec turbulence, emportés par le vent, arrêtés par les toits (effet
## « occlusion »). Pluie + neige en même temps = grésil. Rien ne tourne sans neige.
## (Les flocons ne s'accumulent pas au sol.)

const MAX_FLAKES: int = 9000
const LIFETIME: float = 9.0
const HALF_EXTENT: float = 15.0

var particles := GPUParticles3D.new()
var _process_mat := ParticleProcessMaterial.new()
var _draw_mat := ShaderMaterial.new()
var _idle_time: float = 0.0


func id() -> StringName:
	return &"snow"


func setup() -> void:
	_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_process_mat.emission_box_extents = Vector3(HALF_EXTENT, 3.0, HALF_EXTENT)
	_process_mat.direction = Vector3.DOWN
	_process_mat.spread = 12.0
	_process_mat.gravity = Vector3.ZERO
	_process_mat.scale_min = 0.5
	_process_mat.scale_max = 1.5
	_process_mat.turbulence_enabled = true
	_process_mat.turbulence_noise_strength = 0.6
	_process_mat.turbulence_noise_scale = 4.0
	_process_mat.turbulence_noise_speed = Vector3(0.1, 0.0, 0.1)
	_process_mat.turbulence_influence_min = 0.05
	_process_mat.turbulence_influence_max = 0.15
	_process_mat.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT

	_draw_mat.shader = preload("res://weather/shaders/snow_flake.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _draw_mat

	particles.name = "SnowParticles"
	particles.amount = MAX_FLAKES
	particles.lifetime = LIFETIME
	particles.preprocess = 0.0
	particles.local_coords = false
	particles.collision_base_size = 0.01
	particles.process_material = _process_mat
	particles.draw_pass_1 = quad
	particles.visibility_aabb = AABB(Vector3(-40.0, -30.0, -40.0), Vector3(80.0, 50.0, 80.0))
	particles.layers = VFX_LAYER
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = false
	particles.visible = false
	add_child(particles)


func apply(state: WeatherPreset, delta: float) -> void:
	var intensity: float = state.snow_intensity
	weather.set_global(&"weather_snow", intensity)
	if intensity <= 0.001:
		particles.emitting = false
		_idle_time += delta
		if _idle_time > LIFETIME:
			particles.visible = false
		return
	_idle_time = 0.0
	particles.visible = true
	particles.emitting = true
	particles.amount_ratio = clampf(pow(intensity, 1.2), 0.002, 1.0)
	# Les flocons suivent presque le vent (peu d'inertie).
	var fall: Vector3 = Vector3(weather.wind.x * 0.8, -state.snow_fall_speed, weather.wind.z * 0.8)
	var speed: float = fall.length()
	_process_mat.direction = fall / speed
	_process_mat.initial_velocity_min = speed * 0.8
	_process_mat.initial_velocity_max = speed * 1.2
	_draw_mat.set_shader_parameter(&"flake_size", state.snow_flake_size)
	var cam: Camera3D = weather.camera()
	if cam != null:
		var height: float = clampf(state.snow_fall_speed * LIFETIME * 0.45, 2.0, 8.0)
		var fall_time: float = height / state.snow_fall_speed
		var drift: Vector3 = Vector3(weather.wind.x, 0.0, weather.wind.z) * 0.8 * fall_time
		particles.global_position = cam.global_position + Vector3.UP * height - drift
