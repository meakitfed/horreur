extends MonsterState
## APRÈS L'ATTAQUE : s'éloigne du joueur, sens coupés, pendant `recover_time` secondes,
## puis reprend sa ronde. (La conséquence réelle de la capture est laissée à l'intégration.)

var _timer: float = 0.0


func enter() -> void:
	_timer = monster.recover_time
	monster.perception.enabled = false
	monster.perception.reset()
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.0
	loco.crouch_target = 0.2
	loco.alert_target = 0.2
	loco.gallop_target = 0.0
	loco.jaw_target = 0.15
	loco.tremble = 0.4
	loco.look_mode = MonsterLocomotion.Look.WANDER
	loco.has_look_target = false
	monster.audio.set_breath(MonsterAudio.Breath.CALM)
	monster.audio.click_rate = 0.1
	monster.set_eye_glow(0.6)
	monster.move_to(monster.point_away_from_player(25.0), monster.retreat_speed)


func exit() -> void:
	monster.perception.enabled = true


func physics_update(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		monster.change_state(Monster.WANDER)
	elif monster.arrived():
		monster.stop()
