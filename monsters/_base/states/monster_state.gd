class_name MonsterState
extends RefCounted
## Classe de base d'un état du cerveau de la créature. Un état ne parle qu'au Monster
## (déplacement, regard, sons) et décide lui-même de ses transitions.

var monster: Monster


func _init(owner_monster: Monster) -> void:
	monster = owner_monster


func enter() -> void:
	pass


func exit() -> void:
	pass


func physics_update(_delta: float) -> void:
	pass


## Bruit entendu (pas du joueur, ou alerte externe via Monster.alert_to()).
func on_noise(_world_position: Vector3, _loudness: float) -> void:
	pass


## Passe en traque ou en chasse si l'attention est au maximum. Renvoie true si l'état a changé.
## chase_within : en deçà de cette distance, la créature charge directement.
func check_detection(chase_within: float = -1.0) -> bool:
	if monster.perception.awareness < 1.0:
		return false
	var limit: float = monster.charge_distance if chase_within < 0.0 else chase_within
	if monster.distance_to_player() <= limit:
		monster.change_state(Monster.CHASE)
	else:
		monster.change_state(Monster.STALK)
	return true


## Réaction intermédiaire : le joueur est entrevu mais l'attention n'est pas encore pleine.
## La créature se fige et fixe le point où elle l'a vu. Renvoie true si elle est « intriguée ».
func glance_at_player() -> bool:
	var p: MonsterPerception = monster.perception
	if p.can_see_player and p.awareness > 0.2:
		monster.stop()
		monster.face(p.last_known_position)
		monster.locomotion.look_mode = MonsterLocomotion.Look.LOCK
		monster.locomotion.has_look_target = true
		monster.locomotion.look_target = p.get_player_eye()
		monster.locomotion.alert_target = 1.0
		return true
	return false
