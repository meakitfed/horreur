class_name Behaviour
extends RefCounted
## Un comportement. Une instance par compagnon ; réglages dans son BehaviourDef (params en .tres).
## Ordre des appels : score() à chaque décision ; enter(), tick() à chaque image physique, exit().
## Il agit par `body` et choisit où regarder par `gaze` ; l'humeur vient de CompanionExpression, sauf si
## params donne tail, ears ou tension.
## Paramètres communs lus par urge() : base, traits {id: poids}, needs {id: poids}, near_player (m),
## near_leader (m), calm (s), energy_min, energy_max, sheltered, max_threat (degré de menace toléré).

## Un chemin qui ne va pas jusqu'à la cible est redemandé après ce temps (s).
const RETRY := 3.0

var def: BehaviourDef
var mind: CompanionMind
var body: CompanionBody
## En cours (tenu par CompanionBrain).
var active: bool = false
## Point regardé (INF : laisser CompanionExpression choisir).
var gaze := Vector3.INF

var _whine_in: float = 0.0
## Dernière cible demandée par travel(), et temps (s) depuis.
var _goal := Vector3.INF
var _goal_age: float = 0.0


## Appelé par le cerveau juste avant enter().
func reset() -> void:
	gaze = Vector3.INF
	_goal = Vector3.INF
	_whine_in = mind.rng.randf_range(0.5, 1.5)


func setup(p_def: BehaviourDef, p_mind: CompanionMind) -> void:
	def = p_def
	mind = p_mind
	body = mind.companion.body


## Envie de le faire ; 0 : impossible, ou à arrêter s'il est en cours.
func score() -> float:
	return 0.0


func enter() -> void:
	pass


## Faux : fini.
func tick(_delta: float) -> bool:
	return false


func exit() -> void:
	pass


func p(key: StringName, default: Variant) -> Variant:
	return def.params.get(key, default)


func pf(key: StringName, default: float) -> float:
	return float(def.params.get(key, default))


# --------------------------------------------------------------------------- aides communes

## Score tiré des paramètres communs ; 0 si une condition manque.
func urge() -> float:
	if mind.threats.level() > int(p(&"max_threat", 1)):
		return 0.0
	var player_range: float = pf(&"near_player", 0.0)
	if player_range > 0.0 and friend(player_range) == null:
		return 0.0
	if mind.calm < pf(&"calm", 0.0) or mind.needs.get_need(&"energy") > pf(&"energy_max", 1.0) \
			or mind.needs.get_need(&"energy") < pf(&"energy_min", 0.0):
		return 0.0
	if bool(p(&"sheltered", false)) and not mind.sheltered():
		return 0.0
	var leader_range: float = pf(&"near_leader", 0.0)
	if leader_range > 0.0 and mind.leader() != null and not mind.near_leader(leader_range):
		return 0.0
	var out: float = pf(&"base", 1.0)
	var traits: Dictionary = p(&"traits", {})
	for id: StringName in traits:
		out *= 1.0 + (mind.personality.get_trait(id) - 0.5) * float(traits[id])
	var needs: Dictionary = p(&"needs", {})
	for id: StringName in needs:
		out *= maxf(1.0 + (mind.needs.get_need(id) - 0.5) * float(needs[id]), 0.0)
	return maxf(out, 0.0)


## Joueur le plus proche qui a le droit de le toucher.
func friend(range_max: float) -> Node3D:
	var best: PeopleSense.Person = null
	for q: PeopleSense.Person in mind.people.all():
		if q.distance < range_max and mind.bonds.level(q.peer).allows_petting and (best == null or q.distance < best.distance):
			best = q
	return best.node if best != null else null


## Distance horizontale à un point.
func flat(point: Vector3) -> float:
	var d: Vector3 = point - mind.position()
	return Vector2(d.x, d.z).length()


static func flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	return d.normalized() if d.length() > 0.05 else Vector3.ZERO


## Allure pour couvrir cette distance.
func pace_for(distance: float) -> StringName:
	if distance > 9.0:
		return &"run"
	return &"trot" if distance > 3.0 else &"walk"


## Va vers un point (ramené au sol praticable) ; vrai une fois à stop mètres, ou au bout du chemin. Gémit devant
## une porte fermée. À appeler à chaque image : seul le changement de cible coûte.
func travel(point: Vector3, pace: StringName, stop: float, delta: float) -> bool:
	if flat(point) <= stop and absf(point.y - mind.position().y) < CompanionMover.REACH_HEIGHT:
		body.halt()
		return true
	_goal_age += delta
	var same: bool = _goal.is_finite() and _goal.distance_to(point) < mind.tuning.repath_distance
	if same and body.arrived() and _goal_age < RETRY:
		return true  # Le chemin s'arrête là ; réessayé plus tard (une porte a pu s'ouvrir).
	if not same or _goal_age >= RETRY:
		_goal = point
		_goal_age = 0.0
	body.go_to(point, pace, stop)
	if body.blocked_by_door():
		whine(delta, 3.0, 6.0)
	return false


func whine(delta: float, every_min: float, every_max: float) -> void:
	_whine_in -= delta
	if _whine_in <= 0.0:
		_whine_in = mind.rng.randf_range(every_min, every_max)
		if mind.silent <= 0.0:
			body.speak(&"whine")


## Point praticable à l'opposé d'un danger, le plus dégagé parmi quelques directions.
func away_from(danger: Vector3, distance: float) -> Vector3:
	var here: Vector3 = mind.position()
	var dir: Vector3 = flat_dir(danger, here)
	if dir == Vector3.ZERO:
		dir = mind.companion.global_basis.z
	var best: Vector3 = here
	var best_d: float = -INF
	for degrees: float in ([0.0, 40.0, -40.0, 80.0, -80.0, 130.0, -130.0] as Array[float]):
		var at: Vector3 = body.closest_point(here + dir.rotated(Vector3.UP, deg_to_rad(degrees)) * distance)
		var d: float = at.distance_to(danger) - absf(degrees) * 0.01
		if d > best_d:
			best_d = d
			best = at
	return best


## Attente partagée par les gestes : durée tirée entre les bornes du paramètre (Vector2).
func span(key: StringName, default: Vector2) -> float:
	var v: Vector2 = p(key, default)
	return mind.rng.randf_range(v.x, v.y)
