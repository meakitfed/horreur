class_name SurvivalFatigue
extends Node
## Fatigue (nœud « Fatigue » de SurvivalGame ; hôte seulement).
## - monte en courant (tuning.fatigue_sprint_per_min) et la nuit (tuning.fatigue_night_per_min),
##   × stat fatigue_rate, × tuning.starving_fatigue_mul en famine ;
## - baisse au repos (immobile ou accroupi) dans l'abri (niveau ABRI) le jour (tuning.rest_per_min) ;
## - au maximum : effet tuning.exhaustion_effect, retiré sous exhaustion_recover_fraction du maximum.

const NODE_NAME := &"Fatigue"

var game: SurvivalGame
var _exhausted: Dictionary[int, bool] = {}


func _init() -> void:
	name = NODE_NAME


## Le joueur se repose-t-il (accroupi ou presque immobile) ?
func is_resting(player: Node3D) -> bool:
	var body: CharacterBody3D = player as CharacterBody3D
	if body == null:
		return false
	if body.has_method(&"is_crouching") and bool(body.call(&"is_crouching")):
		return true
	return Vector2(body.velocity.x, body.velocity.z).length() <= game.tuning.rest_max_speed


## Variation de fatigue par seconde pour ce joueur maintenant.
func rate_of(stats: SurvivorStats) -> float:
	var t: SurvivalTuning = game.tuning
	var cycle: DayCycle = game.cycle
	var gain: float = 0.0
	if stats.is_sprinting():
		gain += t.fatigue_sprint_per_min
	if cycle != null and cycle.is_night():
		gain += t.fatigue_night_per_min
	gain *= stats.stat(Stat.FATIGUE_RATE)
	if stats.is_starving():
		gain *= t.starving_fatigue_mul
	var rest: float = 0.0
	var peer: int = stats.owner_peer()
	if cycle != null and cycle.is_sun_up() and game.sun != null \
			and game.sun.level_of_peer(peer) == ShelterQuery.Level.ABRI and is_resting(stats.player()):
		rest = t.rest_per_min
	return (gain - rest) / 60.0


func _physics_process(dt: float) -> void:
	if game == null or not NetPeers.is_host(self):
		return
	var t: SurvivalTuning = game.tuning
	for stats: SurvivorStats in game.all_stats():
		var peer: int = stats.owner_peer()
		if game.run != null and game.run.is_dead(peer):
			continue
		stats.add_fatigue(rate_of(stats) * dt)
		var was: bool = _exhausted.get(peer, false)
		if not was and stats.fatigue >= t.max_fatigue:
			_exhausted[peer] = true
			stats.apply_effect(t.exhaustion_effect)
		elif was and stats.fatigue <= t.max_fatigue * t.exhaustion_recover_fraction:
			_exhausted[peer] = false
			stats.remove_effect(t.exhaustion_effect)
