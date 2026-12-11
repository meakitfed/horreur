extends MonsterState
## ENQUÊTER : un bruit, une silhouette entrevue. Avance prudemment vers le point, tête tendue vers lui.

var target: Vector3 = Vector3.ZERO


func enter() -> void:
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.0
	loco.crouch_target = 0.3
	loco.alert_target = 0.8
	loco.jaw_target = 0.2
	loco.tremble = 0.45
	loco.look_mode = MonsterLocomotion.Look.WANDER
	loco.has_look_target = true
	loco.look_target = target + Vector3.UP * 1.0
	monster.audio.click_rate = 0.35
	monster.clear_face()
	monster.move_to(target, monster.investigate_speed)


func physics_update(_delta: float) -> void:
	if check_detection():
		return
	if monster.perception.can_see_player:
		monster.locomotion.look_target = monster.perception.get_player_eye()
		target = monster.perception.last_known_position
		monster.move_to(target, monster.investigate_speed)
	if monster.arrived() or monster.is_stuck():
		monster.change_state(Monster.LISTEN)


func on_noise(world_position: Vector3, _loudness: float) -> void:
	target = world_position
	monster.locomotion.look_target = target + Vector3.UP * 1.0
	monster.move_to(target, monster.investigate_speed)
