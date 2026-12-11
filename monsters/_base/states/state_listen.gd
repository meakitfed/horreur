extends MonsterState
## S'ARRÊTER / ÉCOUTER : se fige, se redresse à moitié, la tête claque d'une direction à l'autre, cliquetis.

var _timer: float = 0.0


func enter() -> void:
	monster.stop()
	_timer = monster.rng.randf_range(monster.listen_time_min, monster.listen_time_max)
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.4
	loco.crouch_target = 0.0
	loco.alert_target = 1.0
	loco.jaw_target = 0.25
	loco.tremble = 0.5
	loco.look_mode = MonsterLocomotion.Look.SCAN
	loco.has_look_target = false
	loco.twitch(0.8)
	monster.audio.click_rate = 0.55
	monster.audio.play_click()


func exit() -> void:
	monster.locomotion.rear_target = 0.0


func physics_update(delta: float) -> void:
	if check_detection():
		return
	if glance_at_player():
		if monster.perception.awareness > 0.55:
			monster.investigate(monster.perception.last_known_position)
		return
	_timer -= delta
	if _timer <= 0.0:
		monster.change_state(Monster.WANDER)


func on_noise(world_position: Vector3, loudness: float) -> void:
	if loudness > 0.02:
		monster.investigate(world_position)
