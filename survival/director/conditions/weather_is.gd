class_name WeatherIsCondition
extends EventCondition
## La météo en cours est (ou va vers) l'un de ces presets.

@export var presets: Array[WeatherPreset] = []


func test(ctx: DirectorContext, _who: Node3D) -> bool:
	var current: String = ctx.weather_name()
	for p: WeatherPreset in presets:
		if p != null and p.display_name == current:
			return true
	return false
