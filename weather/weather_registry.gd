class_name WeatherRegistry
extends RefCounted
## Presets et effets de la météo.
##
## Ajouter un type de météo : créer `weather/presets/<nom>.tres` (WeatherPreset : seules les
## valeurs qui diffèrent de la nuit claire sont nécessaires) et ajouter une ligne dans PRESETS.
## On peut aussi le régler en jeu (F1), le sauvegarder (weather/presets/user/), puis le déplacer
## dans weather/presets/ et l'ajouter ici.
##
## Ajouter un effet : créer `weather/effects/<nom>_effect.gd` (`extends WeatherEffect`, surcharger
## id(), setup(), apply(state, delta)), et ajouter une ligne dans EFFECTS. S'il lui faut une
## variable réglable, ajouter une ligne `@export_range` dans WeatherPreset (HUD et interpolation
## sont automatiques). S'il publie un paramètre shader global, le déclarer dans project.godot
## ([shader_globals]) et le documenter dans weather_controller.gd.

## Le premier est le preset par défaut (nuit claire : rendu de base du jeu).
const PRESETS: Array[WeatherPreset] = [
	preload("res://weather/presets/clear_night.tres"),
	preload("res://weather/presets/thick_mist.tres"),
	preload("res://weather/presets/drizzle.tres"),
	preload("res://weather/presets/rain.tres"),
	preload("res://weather/presets/downpour.tres"),
	preload("res://weather/presets/thunderstorm.tres"),
	preload("res://weather/presets/light_snow.tres"),
	preload("res://weather/presets/sleet.tres"),
]

## Ordre d'exécution à chaque image : un effet voit ce que les précédents ont publié
## (vent et flash avant le ciel, le brouillard et les précipitations ; pluie avant éclaboussures).
const EFFECTS: Array[GDScript] = [
	preload("res://weather/effects/wind_effect.gd"),
	preload("res://weather/effects/lightning_effect.gd"),
	preload("res://weather/effects/sky_effect.gd"),
	preload("res://weather/effects/fog_effect.gd"),
	preload("res://weather/effects/occlusion_effect.gd"),
	preload("res://weather/effects/rain_effect.gd"),
	preload("res://weather/effects/splash_effect.gd"),
	preload("res://weather/effects/rain_curtain_effect.gd"),
	preload("res://weather/effects/snow_effect.gd"),
	preload("res://weather/effects/wetness_effect.gd"),
	preload("res://weather/effects/rain_audio_effect.gd"),
]
