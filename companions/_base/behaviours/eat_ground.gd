extends Behaviour
## Un aliment a été posé au sol : il vient le manger, si personne ne le gêne autour. Le bienfait va à celui qui
## l'a posé ; qui le lui reprend sous le nez perd sa confiance. params : bites (fois le geste « manger »).

var _food: Dictionary = {}
var _left: float = 0.0
var _bites: int = 0


func score() -> float:
	if mind.threats.level() > 1 or mind.hurt_time > 0.0:
		return 0.0
	if active:
		return 1.0
	if mind.ground_food.is_empty() or _best().is_empty():
		return 0.0
	return clampf(mind.needs.get_need(&"hunger") * 0.9 + mind.personality.get_trait(&"greedy") * 0.7 - 0.15, 0.0, 1.5)


func enter() -> void:
	_food = _best()
	_left = 0.0
	_bites = int(p(&"bites", 2))


func tick(delta: float) -> bool:
	if _food.is_empty():
		return false
	var point: Vector3 = _food.point
	gaze = point
	if not _there(_food):
		_stolen()
		return false
	if _left > 0.0:
		_left -= delta
		return true
	if _bites <= 0:
		_swallow()
		return false
	var trusting: bool = mind.bonds.level(int(_food.peer)).allows_petting
	if travel(point, &"trot" if trusting and flat(point) > 3.0 else &"walk", 0.55, delta):
		if flat(point) > 1.2:
			mind.ground_food.erase(_food)  # Hors d'atteinte.
			return false
		body.face(point)
		_bites -= 1
		_left = body.play(&"eat")
	return true


## Le plus proche, à portée, sans quelqu'un trop près pour lui.
func _best() -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = mind.tuning.food_range
	for i: int in range(mind.ground_food.size() - 1, -1, -1):
		var f: Dictionary = mind.ground_food[i]
		if not _there(f):
			mind.ground_food.remove_at(i)
			continue
		var d: float = flat(f.point as Vector3)
		if d < best_d and not _crowded(f.point as Vector3):
			best = f
			best_d = d
	return best


func _crowded(point: Vector3) -> bool:
	for q: PeopleSense.Person in mind.people.all():
		if q.node.global_position.distance_to(point) < mind.people.comfort(q) * 0.6:
			return true
	return false


func _there(f: Dictionary) -> bool:
	var s: SurvivalGame = mind.companion.survival
	return s == null or String(f.key).is_empty() or not s.items.ground(String(f.key)).is_empty()


func _swallow() -> void:
	mind.ground_food.erase(_food)
	var value: float = mind.tuning.meal_nutrition
	var raw: bool = false
	var s: SurvivalGame = mind.companion.survival
	if s != null and not String(_food.key).is_empty():
		var stack: ItemStack = s.items.ground(String(_food.key))[0] as ItemStack
		value = CompanionFoodComponent.value_of(stack)
		raw = CompanionFoodComponent.is_raw(stack)
		s.items.consume_ground(String(_food.key), 1)
	mind.feed(int(_food.peer), &"feed_ground", value, raw)


func _stolen() -> void:
	mind.ground_food.erase(_food)
	var thief: PeopleSense.Person = null
	for q: PeopleSense.Person in mind.people.all():
		if q.node.global_position.distance_to(_food.point as Vector3) < 3.0 and (thief == null or q.distance < thief.distance):
			thief = q
	if thief != null and flat(_food.point as Vector3) < 3.0:
		mind.companion.apply_care(thief.peer, &"food_stolen")
		body.speak(&"growl")
