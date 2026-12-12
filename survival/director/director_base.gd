class_name DirectorBase
extends Node
## Ce que les actions des événements peuvent demander au directeur (implémenté par Director).
## Classe à part, sans dépendance vers le registre : les .tres d'événements (préchargés par
## SurvivalRegistry) en dépendent sans créer de référence circulaire.


## Monstre procédural à `distance` m de `who` (graine -1 : aléatoire). Rend l'id ou -1.
func spawn_proc(_who: Node3D, _distance: float, _seed_value: int = -1) -> int:
	return -1


## Monstre de base près de `who`, créé chez tous. Rend son nom ("" : impossible).
func spawn_def(_def: MonsterDef, _who: Node3D, _distance: float) -> String:
	return ""


## Intempérie : preset en `transition` s ; retour à la météo d'avant après `duration` s (0 : reste).
func set_weather(_preset: WeatherPreset, _transition: float, _duration: float) -> void:
	pass


## Son positionné joué chez tous.
func play_sound(_stream: AudioStream, _pos: Vector3, _repeats: int, _interval: float, _volume_db: float, _pitch: float) -> void:
	pass


## Effet (id du registre) sur un joueur (hôte).
func apply_effect(_who: Node3D, _effect_id: StringName, _stacks: int) -> void:
	pass
