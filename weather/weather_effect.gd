class_name WeatherEffect
extends Node3D
## Base d'un effet météo (pluie, brouillard, éclairs, son...). Un script par effet, enregistré
## dans WeatherRegistry.EFFECTS ; le WeatherController l'instancie comme enfant et l'appelle
## à chaque image, dans l'ordre de la liste.
##
## Un effet :
## - lit l'état interpolé `state` (un WeatherPreset) et les sorties partagées du contrôleur
##   (`weather.wind`, `weather.flash`, `weather.camera()`...) ;
## - publie ce que d'autres systèmes doivent voir avec `weather.set_global(...)` (paramètres
##   shader globaux déclarés dans project.godot) ;
## - ne coûte rien quand il est inactif (nœuds cachés, particules arrêtées, sons en pause).

## Calque de rendu des visuels météo (gouttes, rideaux...) : exclu du champ de hauteur de
## collision des particules, pour que la pluie ne se cogne pas contre elle-même.
const VFX_LAYER: int = 1 << 19

var weather: WeatherController


## Identifiant unique de l'effet (sert à WeatherController.effect()).
func id() -> StringName:
	return &""


## Appelé une fois, quand `weather` est renseigné et que l'effet est dans l'arbre.
func setup() -> void:
	pass


## Appelé à chaque image avec l'état courant.
func apply(_state: WeatherPreset, _delta: float) -> void:
	pass


## Saute directement à l'état stable de `state` (changement de preset immédiat, sans transition) :
## à surcharger par les effets qui évoluent lentement (humidité du sol...).
func snap(_state: WeatherPreset) -> void:
	pass
