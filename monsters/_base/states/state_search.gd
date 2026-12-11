extends MonsterState
## FOUILLER : a perdu la trace. Va à la dernière position connue, renifle, puis inspecte
## quelques points autour en s'arrêtant pour écouter. Abandonne au bout de `search_duration`.

var _center: Vector3 = Vector3.ZERO
var _points_left: int = 0
var _timer: float = 0.0
var _pause: float = 0.0


func enter() -> void:
	_center = monster.perception.last_known_position
	_points_left = monster.search_points
	_timer = monster.search_duration
	_pause = 0.0
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.0
	loco.crouch_target = 0.3
	loco.alert_target = 0.8
	loco.gallop_target = 0.0
	loco.jaw_target = 0.3
	loco.tremble = 0.6
	loco.look_mode = MonsterLocomotion.Look.SCAN
	loco.has_look_target = false
	monster.audio.set_breath(MonsterAudio.Breath.HEAVY)
	monster.audio.click_rate = 0.8
	monster.set_eye_glow(1.5)
	monster.announce_lost(_center)
	monster.move_to(_center, monster.search_speed)


func physics_update(delta: float) -> void:
	# Le retrouver le fait charger s'il n'est pas trop loin.
	if check_detection(monster.stalk_distance):
		return
	_timer -= delta
	if _timer <= 0.0:
		monster.change_state(Monster.WANDER)
		return
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			_next_point()
		return
	if monster.arrived() or monster.is_stuck():
		_pause = monster.rng.randf_range(1.0, 2.4)
		monster.stop()
		monster.locomotion.rear_target = 0.3
		monster.locomotion.twitch(0.7)
		monster.audio.play_click()


func on_noise(world_position: Vector3, _loudness: float) -> void:
	_center = world_position
	_pause = 0.0
	monster.locomotion.rear_target = 0.0
	monster.move_to(world_position, monster.search_speed)


func _next_point() -> void:
	monster.locomotion.rear_target = 0.0
	_points_left -= 1
	if _points_left <= 0:
		monster.change_state(Monster.WANDER)
		return
	monster.move_to(monster.random_point_near(_center, monster.search_radius), monster.search_speed)
	monster.audio.set_breath(MonsterAudio.Breath.CALM)
