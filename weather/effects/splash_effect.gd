extends WeatherEffect
## Éclaboussures : sous-émetteur de la pluie (effet « rain »), une éclaboussure là où une goutte
## touche le champ de hauteur (sol, toit, plancher sous un trou du toit).

const MAX_SPLASHES: int = 3000

var particles := GPUParticles3D.new()
var _draw_mat := ShaderMaterial.new()
var _rain: GPUParticles3D


func id() -> StringName:
	return &"splash"


func setup() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 0.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.lifetime_randomness = 0.3

	_draw_mat.shader = preload("res://weather/shaders/rain_splash.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _draw_mat

	particles.name = "SplashParticles"
	particles.amount = MAX_SPLASHES
	particles.lifetime = 0.32
	particles.local_coords = false
	particles.process_material = pm
	particles.draw_pass_1 = quad
	particles.visibility_aabb = AABB(Vector3(-40.0, -40.0, -40.0), Vector3(80.0, 80.0, 80.0))
	particles.layers = VFX_LAYER
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visible = false
	add_child(particles)

	var rain: WeatherEffect = weather.effect(&"rain")
	if rain != null:
		_rain = rain.get(&"particles")
		var rain_pm: ParticleProcessMaterial = _rain.process_material
		rain_pm.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
		rain_pm.sub_emitter_amount_at_collision = 1
		_rain.sub_emitter = _rain.get_path_to(particles)


func apply(state: WeatherPreset, _delta: float) -> void:
	var on: bool = _rain != null and _rain.visible and state.splash_intensity > 0.001
	particles.visible = on
	# Un sous-émetteur n'émet que sur ordre de son parent ; emitting doit rester vrai.
	particles.emitting = on
	if on:
		# Éclaboussures moins visibles sous la bruine.
		_draw_mat.set_shader_parameter(&"opacity", state.splash_intensity * (0.35 + 0.65 * state.rain_intensity))
		particles.global_position = _rain.global_position
