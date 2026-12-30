extends Behaviour
## Il a senti quelque chose : il s'arrête et tout son corps pointe la menace. Une fois par degré ; ensuite il reprend
## sa vie, l'oreille tendue (la voix vient de ThreatSense). params : hold (Vector2, s).

var _left: float = 0.0
var _level: int = 0


func score() -> float:
	var level: int = mind.threats.level()
	if active:
		return 0.0 if level == 0 or (mind.order_in_danger and mind.holds_order()) else (1.0 if level < 3 else 0.4)  # Danger immédiat : place à l'action.
	if level <= mind.threats.acknowledged or (mind.order != null and (level < 2 or mind.holds_order())):
		return 0.0
	return 0.4 + level * 0.15


func enter() -> void:
	_level = mind.threats.level()
	_left = span(&"hold", Vector2(2.0, 4.0)) * (1.0 + _level * 0.5)
	mind.threats.acknowledged = _level
	body.halt()
	body.pose(&"alert")


func tick(delta: float) -> bool:
	var t: Threat = mind.threats.worst()
	if t == null:
		return false
	gaze = MonsterTargets.center_of(t.node)
	body.face(t.node.global_position)
	if t.level > _level:
		_level = t.level
		mind.threats.acknowledged = _level
		_left = span(&"hold", Vector2(2.0, 4.0))
	_left -= delta
	return _left > 0.0


func exit() -> void:
	body.pose(&"")
