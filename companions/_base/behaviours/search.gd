extends OrderBehaviour
## Cherche : mène à l'objet utile le plus proche encore présent (butin des maisons, objets lâchés), et aboie
## doucement devant. « Cherche le monstre » : il pointe la menace. params : range (m), words
## {mot -> étiquettes d'objet}, noise (m, aboiement), wait (s).

var _point := Vector3.INF
var _exact := Vector3.INF
var _wait: float = 0.0
var _arrived: bool = false
var _sniffed: bool = false


func enter() -> void:
	_wait = pf(&"wait", 8.0)
	_arrived = false
	_sniffed = false
	_exact = _find(StringName(mind.order.target_word))
	_point = body.closest_point(_exact) if _exact.is_finite() else Vector3.INF


func tick(delta: float) -> bool:
	if not _sniffed:
		_sniffed = true
		_wait += body.play(&"sniff")
		return true
	if body.animator.get_gesture() == &"sniff" and not _arrived:
		return true
	if not _point.is_finite():
		return give_up()
	gaze = _exact
	if not _arrived:
		if not travel(_point, &"trot", 0.8, delta):
			return true
		_arrived = true
		if flat(_exact) > 3.0:
			return give_up()  # Il le sent, mais n'y arrive pas.
		body.face(_exact)
		body.pose(&"sit")
		body.speak(&"bark", pf(&"noise", 7.0))
		mind.fulfil()
	_wait -= delta
	return _wait > 0.0


func _find(word: StringName) -> Vector3:
	if word == &"monster":
		var t: Threat = mind.threats.worst()
		return mind.position() + flat_dir(mind.position(), t.node.global_position) * 1.5 if t != null else Vector3.INF
	var s: SurvivalGame = mind.companion.survival
	if s == null or s.items == null:
		return Vector3.INF
	var words: Dictionary = p(&"words", {})
	var tags: Array = words.get(word, [])
	if tags.is_empty() and not (word.is_empty() or word == &"item"):
		return Vector3.INF
	var best := Vector3.INF
	var best_d: float = pf(&"range", 35.0)
	for key: String in s.items.dropped:
		var found: Array = s.items.ground(key)
		var at: Vector3 = found[1]
		if at.distance_to(mind.position()) < best_d and _suits(found[0] as ItemStack, tags):
			best = at
			best_d = at.distance_to(mind.position())
	for h: ProceduralHouse in s.items.loot.houses():
		if h.global_position.distance_to(mind.position()) > best_d + 25.0:
			continue
		for spot: LootSpot in LootPlacer.spots_of(h):
			var at: Vector3 = h.to_global(spot.position)
			var d: float = at.distance_to(mind.position())
			if d >= best_d:
				continue
			var found: Array = s.items.loot.available(LootPlacer.key_of(h, spot))
			if not found.is_empty() and _suits(found[0] as ItemStack, tags):
				best = at
				best_d = d
	return best


func _suits(stack: ItemStack, tags: Array) -> bool:
	var item: ItemDef = stack.def() if stack != null else null
	if item == null:
		return false
	for tag: StringName in tags:
		if item.has_tag(tag):
			return true
	return tags.is_empty()
