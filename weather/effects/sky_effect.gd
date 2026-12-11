extends WeatherEffect
## Ciel et lumière : énergie de la lune, du ciel et de la lumière ambiante selon le preset
## (ciel couvert = plus sombre) ; le flash d'un éclair illumine le ciel et l'ambiance.

## Multiplicateurs du ciel et de l'ambiance au plus fort d'un flash.
const FLASH_SKY_BOOST: float = 14.0
const FLASH_AMBIENT_BOOST: float = 6.0


func id() -> StringName:
	return &"sky"


func apply(state: WeatherPreset, _delta: float) -> void:
	var f: float = weather.flash
	if weather.moon != null:
		weather.moon.light_energy = state.moon_energy
		weather.moon.light_volumetric_fog_energy = state.moon_fog_energy
	var env: Environment = weather.environment
	if env == null:
		return
	env.ambient_light_energy = state.ambient_energy * (1.0 + f * FLASH_AMBIENT_BOOST)
	if env.sky != null and env.sky.sky_material != null:
		# PanoramaSkyMaterial, ProceduralSkyMaterial et PhysicalSkyMaterial ont tous energy_multiplier.
		env.sky.sky_material.set(&"energy_multiplier", state.sky_energy * (1.0 + f * FLASH_SKY_BOOST))
