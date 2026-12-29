extends OrderBehaviour
## Vient vers celui qui l'appelle, ou va voir un joueur nommé (params who = &"named"), puis attend un peu.
## params : stop (m), wait (s).

var _wait: float = 0.0
var _who: Node3D


func enter() -> void:
	_wait = pf(&"wait", 4.0)
	_who = _named() if p(&"who", &"speaker") == &"named" else speaker()


func tick(delta: float) -> bool:
	if not is_instance_valid(_who) or not _who.is_inside_tree():
		return give_up()
	var at: Vector3 = _who.global_position
	gaze = at + Vector3.UP * CompanionExpression.HEAD
	# Un inconnu l'attire, mais pas jusqu'à portée de main.
	var stop: float = maxf(pf(&"stop", 1.3), mind.level_of(_who).personal_space * 0.7)
	if not travel(at, pace_for(flat(at)), stop, delta):
		return true
	body.face(at)
	mind.fulfil()
	_wait -= delta
	return _wait > 0.0


## Joueur dont le nom ressemble au mot entendu.
func _named() -> Node3D:
	var peers: Array[int] = []
	var names := PackedStringArray()
	var known: Dictionary = mind.player_names()
	for peer: int in known:
		peers.append(peer)
		names.append(String(known[peer]))
	var i: int = FuzzyName.best(mind.order.target_word, names)
	return mind.player_of(peers[i]) if i >= 0 else null
