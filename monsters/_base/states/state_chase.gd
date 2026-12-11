extends MonsterState
## CHASSER : bref temps d'armement (se dresse, se tord, hurle), puis charge à quatre pattes,
## bien plus vite que le joueur. Suit la vraie position tant qu'il le voit (et un court instant après),
## sinon la dernière position connue. Perd la trace après `lose_sight_time` sans le voir.

const WINDUP_TIME: float = 0.6

var _windup: float = 0.0
var _repath: float = 0.0
var _blocked: float = 0.0


func enter() -> void:
	_windup = WINDUP_TIME
	_repath = 0.0
	_blocked = 0.0
	monster.stop()
	monster.face(monster.perception.last_known_position)
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.55
	loco.crouch_target = 0.0
	loco.alert_target = 1.0
	loco.jaw_target = 1.25
	loco.tremble = 1.0
	loco.look_mode = MonsterLocomotion.Look.LOCK
	loco.has_look_target = true
	loco.twitch(1.0)
	monster.audio.play_scream()
	monster.audio.set_breath(MonsterAudio.Breath.HEAVY)
	monster.audio.click_rate = 0.0
	monster.set_eye_glow(4.0)
	monster.announce_chase()


func exit() -> void:
	monster.locomotion.gallop_target = 0.0
	monster.locomotion.jaw_target = 0.2
	monster.clear_face()


func physics_update(delta: float) -> void:
	var p: MonsterPerception = monster.perception
	var tracking: bool = p.can_see_player or p.time_since_seen < monster.chase_memory
	var goal: Vector3 = monster.player.global_position if tracking else p.last_known_position
	monster.locomotion.look_target = p.get_player_eye() if tracking else goal + Vector3.UP * 1.5

	if _windup > 0.0:
		_windup -= delta
		monster.face(goal)
		if _windup <= 0.0:
			var loco: MonsterLocomotion = monster.locomotion
			loco.rear_target = 0.0
			loco.gallop_target = 1.0
			loco.crouch_target = 0.1
			monster.clear_face()
			monster.move_to(goal, monster.chase_speed)
		return

	monster.locomotion.jaw_target = 0.75 + 0.35 * sin(Time.get_ticks_msec() * 0.008)
	var dist: float = monster.distance_to_player()
	if dist <= monster.grab_range and (p.can_see_player or dist < 1.2):
		monster.change_state(Monster.ATTACK)
		return
	if p.time_since_seen > monster.lose_sight_time:
		monster.change_state(Monster.SEARCH)
		return
	# Joueur hors d'atteinte (navmesh coupé, perché...) : il s'arrête et le fixe.
	if tracking and not monster.target_reachable() and dist > monster.grab_range + 0.5:
		_blocked += delta
		if _blocked > 1.5:
			monster.change_state(Monster.STALK)
			return
	else:
		_blocked = 0.0
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.15
		monster.move_to(goal, monster.chase_speed)
	elif monster.arrived() and not tracking:
		# Arrivé là où il l'a vu pour la dernière fois, sans rien : il fouille.
		monster.change_state(Monster.SEARCH)
