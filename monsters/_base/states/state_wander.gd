extends MonsterState
## RÔDER : marche lente et hésitante vers un point au hasard du navmesh, tête basse qui balaie.

var _started: bool = false
var _stop_check: float = 1.0
var _glancing: bool = false


func enter() -> void:
	_started = false
	_glancing = false
	_stop_check = 1.0
	var loco: MonsterLocomotion = monster.locomotion
	loco.crouch_target = 0.1
	loco.rear_target = 0.0
	loco.alert_target = 0.1
	loco.gallop_target = 0.0
	loco.jaw_target = 0.15
	loco.tremble = 0.35
	loco.look_mode = MonsterLocomotion.Look.WANDER
	loco.has_look_target = false
	monster.audio.set_breath(MonsterAudio.Breath.CALM)
	monster.audio.click_rate = 0.12
	monster.set_eye_glow(0.6)
	monster.clear_face()
	_pick_target()


func physics_update(delta: float) -> void:
	if check_detection():
		return
	if glance_at_player():
		_glancing = true
		if monster.perception.awareness > 0.55:
			monster.investigate(monster.perception.last_known_position)
		return
	if _glancing:
		# Fausse alerte : il reprend sa ronde.
		_glancing = false
		monster.clear_face()
		monster.locomotion.look_mode = MonsterLocomotion.Look.WANDER
		monster.locomotion.has_look_target = false
		monster.locomotion.alert_target = 0.1
		_pick_target()
	if not _started:
		_pick_target()
		return
	if monster.arrived() or monster.is_stuck():
		monster.change_state(Monster.LISTEN)
		return
	_stop_check -= delta
	if _stop_check <= 0.0:
		_stop_check = 1.0
		if monster.rng.randf() < monster.random_stop_chance:
			monster.change_state(Monster.LISTEN)


func on_noise(world_position: Vector3, loudness: float) -> void:
	if loudness > 0.05:
		monster.investigate(world_position)


func _pick_target() -> void:
	if not monster.nav_ready():
		return
	var center: Vector3 = monster.global_position
	monster.move_to(monster.random_point_near(center, monster.wander_radius), monster.prowl_speed)
	_started = true
