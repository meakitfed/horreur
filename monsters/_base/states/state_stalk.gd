extends MonsterState
## TRAQUER / OBSERVER : le moment de tension.
## Alterne deux phases :
## - OBSERVER : dressé sur ses pattes arrière, immobile, bras ballants, tête penchée verrouillée sur le joueur, râle ;
## - RAMPER : retombe à quatre pattes et se rapproche en biais, au ras du sol, sans le quitter des yeux.
## La tension monte tant qu'il voit le joueur (plus vite si la lampe le fixe, ou si le joueur est près).
## Elle déclenche la charge à un seuil tiré au hasard. Le joueur qui s'approche ou s'enfuit en courant la déclenche aussi.

enum Phase { OBSERVE, CREEP }

var _phase: Phase = Phase.OBSERVE
var _phase_timer: float = 0.0
var _tension: float = 0.0
var _tension_goal: float = 10.0
var _unseen: float = 0.0
var _last_distance: float = 0.0


func enter() -> void:
	_tension = 0.0
	_unseen = 0.0
	_tension_goal = monster.rng.randf_range(monster.stalk_time_min, monster.stalk_time_max)
	_last_distance = monster.distance_to_player()
	var loco: MonsterLocomotion = monster.locomotion
	loco.look_mode = MonsterLocomotion.Look.LOCK
	loco.has_look_target = true
	loco.tremble = 0.6
	loco.twitch(1.0)
	monster.audio.set_breath(MonsterAudio.Breath.CALM)
	monster.audio.click_rate = 0.5
	monster.audio.play_click()
	monster.set_eye_glow(2.2)
	monster.announce_detection()
	_start_observe()


func exit() -> void:
	monster.audio.set_staring(false)
	monster.locomotion.rear_target = 0.0
	monster.clear_face()


func physics_update(delta: float) -> void:
	var p: MonsterPerception = monster.perception
	var dist: float = monster.distance_to_player()
	monster.locomotion.look_target = p.get_player_eye() if p.can_see_player else p.last_known_position + Vector3.UP * 1.5

	if p.can_see_player:
		_unseen = 0.0
		var rate: float = 1.0
		if p.flashlight_on_me:
			rate += monster.stare_flashlight_multiplier
		if dist < monster.stalk_distance * 0.6:
			rate += 1.0
		_tension += rate * delta
		# Le joueur s'approche trop, ou s'enfuit en courant : la proie déclenche la charge.
		var fleeing: bool = p.player_speed >= p.sprint_speed_threshold and dist > _last_distance + 0.01
		if dist <= monster.charge_distance or _tension >= _tension_goal or fleeing:
			monster.change_state(Monster.CHASE)
			return
	else:
		_unseen += delta
		if _unseen > monster.stalk_lose_time:
			monster.change_state(Monster.SEARCH)
			return
	_last_distance = dist

	_phase_timer -= delta
	match _phase:
		Phase.OBSERVE:
			monster.face(p.last_known_position)
			if _phase_timer <= 0.0 or not p.can_see_player:
				_start_creep()
		Phase.CREEP:
			if not p.can_see_player:
				monster.move_to(p.last_known_position, monster.stalk_speed)
			if monster.arrived() or monster.is_stuck() or _phase_timer <= 0.0:
				_start_observe()


func _start_observe() -> void:
	_phase = Phase.OBSERVE
	_phase_timer = monster.rng.randf_range(2.5, 5.0)
	monster.stop()
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 1.0
	loco.crouch_target = 0.0
	loco.alert_target = 1.0
	loco.jaw_target = 0.4
	loco.gallop_target = 0.0
	monster.audio.set_staring(true)


func _start_creep() -> void:
	_phase = Phase.CREEP
	_phase_timer = monster.rng.randf_range(3.0, 5.0)
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.0
	loco.crouch_target = 0.55
	loco.alert_target = 0.4
	loco.jaw_target = 0.2
	monster.audio.set_staring(false)
	# Se rapproche en décrivant un arc, à une distance un peu plus courte à chaque fois.
	var player_pos: Vector3 = monster.perception.last_known_position
	var away: Vector3 = monster.global_position - player_pos
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3.BACK
	var angle: float = monster.rng.randf_range(0.35, 0.8) * (-1.0 if monster.rng.randf() < 0.5 else 1.0)
	var radius: float = maxf(monster.charge_distance + 1.5, minf(away.length(), monster.stalk_distance) * monster.rng.randf_range(0.7, 0.9))
	var goal: Vector3 = player_pos + away.normalized().rotated(Vector3.UP, angle) * radius
	monster.face(player_pos)
	monster.move_to(monster.closest_nav_point(goal), monster.stalk_speed)
