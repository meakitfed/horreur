class_name SunExposure
extends Node
## Soleil mortel (nœud « Sun » de SurvivalGame ; hôte seulement). Quand le soleil est levé
## (DayCycle.is_sun_up) : chaque joueur vivant perd des PV selon sa protection
## (SurvivalShelter.is_protected) : DEHORS tuning.sun_dps_outside + effet d'éblouissement
## (tuning.sun_glare_effect), SOUS_TOIT tuning.sun_dps_roofed, ABRI rien.
## Les niveaux sont recalculés toutes les tuning.shelter_check_seconds (levels, lus par la fatigue).

const NODE_NAME := &"Sun"

var game: SurvivalGame
## Niveau de protection de chaque joueur (pair -> ShelterQuery.Level), hôte.
var levels: Dictionary[int, int] = {}
## Tests : remplace la requête d'abri (callable(joueur: Node3D) -> ShelterQuery.Level).
var level_provider: Callable

var _check_left: float = 0.0
var _glared: Dictionary[int, bool] = {}


func _init() -> void:
	name = NODE_NAME


## Protection d'un joueur, recalculée maintenant.
func level_of(player: Node3D) -> ShelterQuery.Level:
	if level_provider.is_valid():
		return level_provider.call(player) as ShelterQuery.Level
	if game != null and game.shelter != null:
		return game.shelter.is_protected(player)
	return ShelterQuery.Level.DEHORS


## Dégâts par seconde du soleil levé à ce niveau de protection.
func dps_for(level: ShelterQuery.Level) -> float:
	match level:
		ShelterQuery.Level.DEHORS:
			return game.tuning.sun_dps_outside
		ShelterQuery.Level.SOUS_TOIT:
			return game.tuning.sun_dps_roofed
	return 0.0


## Dernier niveau connu d'un pair (DEHORS par défaut).
func level_of_peer(peer: int) -> ShelterQuery.Level:
	return levels.get(peer, ShelterQuery.Level.DEHORS) as ShelterQuery.Level


func _physics_process(dt: float) -> void:
	if game == null or not NetPeers.is_host(self):
		return
	_check_left -= dt
	var refresh: bool = _check_left <= 0.0
	if refresh:
		_check_left = game.tuning.shelter_check_seconds
	var sun: bool = game.cycle != null and game.cycle.is_sun_up()
	for stats: SurvivorStats in game.all_stats():
		var peer: int = stats.owner_peer()
		var alive: bool = game.run == null or not game.run.is_dead(peer)
		if refresh:
			levels[peer] = level_of(stats.player())
		var level: ShelterQuery.Level = level_of_peer(peer)
		if sun and alive:
			stats.add_health(-dps_for(level) * dt)
		_set_glare(stats, peer, sun and alive and level == ShelterQuery.Level.DEHORS)


func _set_glare(stats: SurvivorStats, peer: int, on: bool) -> void:
	if _glared.get(peer, false) == on:
		return
	_glared[peer] = on
	if on:
		stats.apply_effect(game.tuning.sun_glare_effect)
	else:
		stats.remove_effect(game.tuning.sun_glare_effect)
