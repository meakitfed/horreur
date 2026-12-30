extends OrderBehaviour
## Tient une attitude demandée (assis, couché, debout, reste) jusqu'à la fin de l'ordre. Paramètres de la règle :
## pose ; keep (garde l'attitude au sol qu'il a déjà).

var _time: float = 0.0


func enter() -> void:
	_time = 0.0
	body.halt()
	if not (bool(rp(&"keep", false)) and mind.tuning.level(body.animator.get_pose()) > 0):
		body.pose(rp(&"pose", &"idle"))


func tick(delta: float) -> bool:
	_time += delta
	if _time > 1.0:
		mind.fulfil()
	var who: Node3D = speaker()
	if who == null:
		return false
	if mind.threats.level() == 0 and _time < 4.0:
		gaze = who.global_position + Vector3.UP * CompanionExpression.HEAD
	else:
		gaze = Vector3.INF
	if mind.distance_to(who) > mind.tuning.lost_distance:
		mind.companion.apply_care(mind.peer_of(who), &"abandoned")  # Laissé là : il s'en va, déçu.
		return false
	return true


func exit() -> void:
	# Interrompu par un autre ordre d'attitude, il enchaîne sans se relever.
	if mind.rule == null or mind.rule.behaviour != def.id:
		super()
