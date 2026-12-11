extends WeatherEffect
## Vent : direction et force moyennes du preset, plus des rafales lentes (bruit déterministe).
## Publie `weather.wind` (m/s) et les globaux weather_wind_dir / weather_wind_strength ;
## règle le volume et la hauteur du son de vent existant.

var _noise := FastNoiseLite.new()
var _time: float = 0.0


func id() -> StringName:
	return &"wind"


func setup() -> void:
	_noise.seed = weather.rng.randi()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.08


func apply(state: WeatherPreset, delta: float) -> void:
	_time += delta
	# Rafales : bruit lent dans [0, 1], plus marqué vers le haut (coups de vent brefs).
	var gust: float = clampf(_noise.get_noise_1d(_time) * 0.5 + 0.5, 0.0, 1.0)
	gust = gust * gust
	var veer: float = _noise.get_noise_1d(_time * 0.6 + 500.0) * 0.35 * state.wind_gustiness
	var speed: float = state.wind_speed * (1.0 - 0.5 * state.wind_gustiness + 1.2 * state.wind_gustiness * gust)
	var angle: float = deg_to_rad(state.wind_direction_deg) + veer
	var dir := Vector2(cos(angle), sin(angle))
	weather.wind = Vector3(dir.x, 0.0, dir.y) * speed
	weather.set_global(&"weather_wind_dir", dir)
	weather.set_global(&"weather_wind_strength", speed)
	var player: AudioStreamPlayer = weather.wind_audio
	if player != null:
		# Rafales : +4 dB au plus fort, légèrement plus aigu.
		var gust_db: float = (gust - 0.3) * 6.0 * state.wind_gustiness
		player.volume_db = state.wind_volume_db + gust_db
		player.pitch_scale = 1.0 + (gust - 0.3) * 0.12 * state.wind_gustiness
