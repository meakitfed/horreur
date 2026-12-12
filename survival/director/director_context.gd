class_name DirectorContext
extends RefCounted
## Situation vue par le directeur à un instant (hôte) : jour, moment, joueurs vivants, où ils sont
## (maison, protection), distance au groupe, effets, météo. Rempli par Director.snapshot() depuis
## SurvivalGame ; les tests le remplissent à la main. Lu par les conditions et les actions.

var director: DirectorBase
var rng: RandomNumberGenerator
var day: int = 1
var sun_up: bool = false
## Joueurs vivants.
var players: Array[Node3D] = []
## Joueur -> pair réseau.
var peers: Dictionary[Node3D, int] = {}
## Joueur -> maison où il se trouve (absent : dehors).
var houses: Dictionary[Node3D, Node3D] = {}
## Joueur -> ShelterQuery.Level.
var levels: Dictionary[Node3D, int] = {}
## Joueur -> centre de la porte d'entrée de sa maison (si elle en a une).
var doors: Dictionary[Node3D, Vector3] = {}
## Joueur -> ids et tags de ses effets actifs.
var effects: Dictionary[Node3D, Array] = {}
## Preset météo en cours (null : pas de météo).
var weather: WeatherPreset


func is_night() -> bool:
	return not sun_up


func peer_of(p: Node3D) -> int:
	return peers.get(p, 0)


func house_of(p: Node3D) -> Node3D:
	var h: Variant = houses.get(p)
	return h as Node3D if is_instance_valid(h) else null


func level_of(p: Node3D) -> int:
	return levels.get(p, ShelterQuery.Level.DEHORS)


## Distance (m, à plat) au coéquipier vivant le plus proche ; INF si seul.
func group_distance(p: Node3D) -> float:
	var best: float = INF
	for o: Node3D in players:
		if o == p:
			continue
		var d := Vector2(o.global_position.x - p.global_position.x, o.global_position.z - p.global_position.z)
		best = minf(best, d.length())
	return best


## Le joueur porte-t-il un effet de cet id ou de ce tag ?
func has_effect(p: Node3D, id_or_tag: StringName) -> bool:
	var list: Array = effects.get(p, [])
	return list.has(id_or_tag)


## Nom du preset météo en cours (display_name, "" sans météo).
func weather_name() -> String:
	return weather.display_name if weather != null else ""


## Joueur vivant au hasard (null : aucun).
func any_player() -> Node3D:
	if players.is_empty():
		return null
	return players[rng.randi_range(0, players.size() - 1)] if rng != null else players[0]
