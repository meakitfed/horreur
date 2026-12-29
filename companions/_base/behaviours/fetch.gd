extends OrderBehaviour
## Rapporte la balle (groupe « companion_toy » : held(), take(compagnon), release(point)). Étage « ordre » : à qui
## l'a demandé ; étage « social » (play_fetch) : la balle vient d'être lancée et il a envie de jouer.
## params : range (m), moving (m/s : une balle au repos ne l'intéresse pas de lui-même).

const GROUP := &"companion_toy"

var _toy: Node3D
var _to: Node3D


func score() -> float:
	if def.tier == BehaviourDef.Tier.ORDER:
		return super()
	if active:
		return 1.0
	if mind.threats.level() > 1 or mind.hurt_time > 0.0:
		return 0.0
	var toy: Node3D = _find(true)
	var who: Node3D = _thrower(toy) if toy != null else null
	return urge() if who != null and mind.level_of(who).allows_petting else 0.0


func enter() -> void:
	var ordered: bool = def.tier == BehaviourDef.Tier.ORDER
	_toy = mind.toy if mind.carrying != &"" and is_instance_valid(mind.toy) else _find(not ordered)
	_to = speaker() if ordered else _thrower(_toy)


func tick(delta: float) -> bool:
	if not is_instance_valid(_toy) or not is_instance_valid(_to) or not _to.is_inside_tree():
		return _fail()
	if mind.carrying == &"":
		if bool(_toy.call(&"held")):
			return _fail()
		gaze = _toy.global_position
		if travel(_toy.global_position, &"run" if flat(_toy.global_position) > 2.5 else &"trot", 0.6, delta):
			if flat(_toy.global_position) > 1.3:
				return _fail()
			_toy.call(&"take", mind.companion)
			mind.toy = _toy
			mind.carrying = &"ball"
		return true
	if not is_instance_valid(mind.toy) or mind.toy != _toy:
		return _fail()
	gaze = _to.global_position + Vector3.UP
	if not travel(_to.global_position, &"trot", 1.4, delta):
		return true
	body.face(_to.global_position)
	mind.drop_toy()
	mind.fulfil()
	mind.pleased = mind.tuning.pleased_time
	return false


func exit() -> void:
	super()
	# Interrompu par un danger, il lâche tout.
	if mind.carrying != &"" and mind.threats.level() > 1:
		mind.drop_toy()


func _fail() -> bool:
	mind.drop_toy()
	return give_up() if def.tier == BehaviourDef.Tier.ORDER else false


func _find(only_moving: bool) -> Node3D:
	var best: Node3D = null
	for n: Node in mind.companion.get_tree().get_nodes_in_group(GROUP):
		var toy: Node3D = n as Node3D
		if toy == null or bool(toy.call(&"held")) or mind.distance_to(toy) > pf(&"range", 30.0):
			continue
		if only_moving and (not toy is RigidBody3D or (toy as RigidBody3D).linear_velocity.length() < pf(&"moving", 1.5)):
			continue
		if best == null or mind.distance_to(toy) < mind.distance_to(best):
			best = toy
	return best


## Celui qui l'a lancée ; à défaut, l'ami le plus proche.
func _thrower(toy: Node3D) -> Node3D:
	var peer: Variant = toy.get(&"thrower") if toy != null else null
	var who: Node3D = mind.player_of(int(peer)) if peer != null else null
	return who if who != null else friend(20.0)
