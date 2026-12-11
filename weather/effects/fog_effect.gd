extends WeatherEffect
## Brouillard de profondeur et brouillard volumétrique selon le preset ; le flash d'un éclair
## éclaire brièvement la brume.

const FLASH_FOG_BOOST: float = 10.0


func id() -> StringName:
	return &"fog"


func apply(state: WeatherPreset, _delta: float) -> void:
	var env: Environment = weather.environment
	if env == null:
		return
	var f: float = weather.flash
	env.fog_density = state.fog_density
	env.fog_light_color = state.fog_light_color.lerp(Color(0.6, 0.66, 0.8), clampf(f * 0.6, 0.0, 1.0))
	env.fog_sky_affect = state.fog_sky_affect
	env.fog_depth_end = state.fog_depth_end
	env.volumetric_fog_density = state.volumetric_density
	env.volumetric_fog_albedo = state.volumetric_albedo
	env.volumetric_fog_emission = state.volumetric_emission
	env.volumetric_fog_emission_energy = state.volumetric_emission_energy * (1.0 + f * FLASH_FOG_BOOST)
	env.volumetric_fog_anisotropy = state.volumetric_anisotropy
	env.volumetric_fog_length = state.volumetric_length
	env.volumetric_fog_ambient_inject = state.volumetric_ambient_inject
