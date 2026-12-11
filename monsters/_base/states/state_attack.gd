extends MonsterState
## ATTAQUER : saisie. La mise en scène (caméra, secousse, fondu) est confiée à MonsterAttack ;
## à la fin, MonsterAttack émet `caught` (relayé en `player_caught`) puis `released`, qui mène à RECOVER.


func enter() -> void:
	monster.stop()
	monster.velocity = Vector3.ZERO
	monster.face_now(monster.player.global_position)
	monster.perception.enabled = false
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.35
	loco.gallop_target = 0.0
	loco.crouch_target = 0.0
	monster.set_eye_glow(5.0)
	monster.attack.start(monster.player, monster.perception.get_player_eye(), monster.locomotion, monster.audio)


func physics_update(_delta: float) -> void:
	monster.face(monster.player.global_position)
