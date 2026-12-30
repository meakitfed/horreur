class_name CareWatch
extends RefCounted
## Hôte : les attentions sans la touche E. Un joueur accroupi et immobile près de lui le met en confiance ;
## un aliment lâché à portée de son odorat lui est proposé, au bénéfice de celui qui l'a lâché.

var _care: CompanionCare
var _scan_in: float = 0.0
## Pair -> secondes passées accroupi, immobile, près de lui.
var _crouched: Dictionary[int, float] = {}


func _init(care: CompanionCare) -> void:
	_care = care


func tick(delta: float) -> void:
	_scan_in -= delta
	if _scan_in > 0.0:
		return
	var step: float = _care.tuning.scan_interval - _scan_in
	_scan_in = _care.tuning.scan_interval
	if _care.companion.is_dead() or _care.companion.is_downed():
		return
	_watch_crouched(step)
	_smell_food()


func _watch_crouched(step: float) -> void:
	var t: CompanionCareTuning = _care.tuning
	for p: Node3D in _care.companion.mind.players():
		var peer: int = _care.companion.mind.peer_of(p)
		if not _is_still(p):
			_crouched.erase(peer)
			continue
		var time: float = _crouched.get(peer, 0.0) + step
		if time >= t.crouch_interval:
			time -= t.crouch_interval
			_care.companion.apply_care(peer, &"crouch_near")
		_crouched[peer] = time


func _is_still(p: Node3D) -> bool:
	var t: CompanionCareTuning = _care.tuning
	if not p.has_method(&"is_crouching") or not bool(p.call(&"is_crouching")):
		return false
	var body: CharacterBody3D = p as CharacterBody3D
	return (body == null or body.velocity.length() < t.crouch_speed) and p.global_position.distance_to(_care.companion.global_position) < t.crouch_range


func _smell_food() -> void:
	var items: SurvivalItems = _care.game.items
	var here: Vector3 = _care.companion.global_position
	for key: String in items.dropped:
		var found: Array = items.ground(key)
		var at: Vector3 = found[1]
		if CompanionFoodComponent.value_of(found[0] as ItemStack) <= 0.0 or absf(at.y - here.y) > _care.tuning.food_height:
			continue
		if at.distance_to(here) <= _care.companion.def.tuning.food_range:
			_care.companion.offer_ground_food(key, at, items.dropped_by.get(key, 0))
