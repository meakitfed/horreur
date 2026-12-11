extends WeatherEffect
## Humidité des surfaces : l'humidité et les flaques réelles rejoignent lentement les valeurs
## du preset (le sol se mouille vite sous l'averse, sèche lentement après) et sont publiées dans
## les globaux weather_wetness et weather_puddles, lus par les matériaux
## (res://weather/shaders/weather_surface.gdshaderinc ; sol : procgen/terrain/terrain.gdshader).

## Humidité et flaques réelles (0..1).
var wetness: float = 0.0
var puddles: float = 0.0


func id() -> StringName:
	return &"wetness"


func setup() -> void:
	snap(weather.state)


func snap(state: WeatherPreset) -> void:
	wetness = state.wetness
	puddles = state.puddles
	_publish()


func apply(state: WeatherPreset, delta: float) -> void:
	var rain: float = maxf(state.rain_intensity, state.snow_intensity * 0.3)
	# Montée : d'autant plus rapide qu'il pleut fort. Descente : séchage lent.
	var wet_up: float = (0.15 + rain) / weather.wetting_time
	var dry: float = 1.0 / weather.drying_time
	wetness = _approach(wetness, state.wetness, wet_up * delta, dry * delta)
	puddles = _approach(puddles, state.puddles, wet_up * 0.5 * delta, dry * 0.7 * delta)
	_publish()


func _approach(value: float, goal: float, up: float, down: float) -> float:
	return minf(value + up, goal) if value < goal else maxf(value - down, goal)


func _publish() -> void:
	weather.set_global(&"weather_wetness", wetness)
	weather.set_global(&"weather_puddles", puddles)
