class_name SetWeatherAction
extends EventAction
## Intempérie : passe la météo à `preset` en `transition` s (l'hôte la diffuse déjà aux clients),
## puis revient à la météo d'avant après `duration` s (0 : reste).

@export var preset: WeatherPreset
@export var transition: float = 20.0
@export var duration: float = 180.0


func run(ctx: DirectorContext, _who: Node3D) -> void:
	if preset != null:
		ctx.director.set_weather(preset, transition, duration)
