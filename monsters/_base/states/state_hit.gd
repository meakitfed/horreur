extends MonsterState
## TOUCHÉ (Monster.apply_hit, coup d'arme) : recule sous l'impact, sens coupés, tremble pendant
## `hit.stun` s ; puis fuit loin d'où venait le coup pendant `hit.flee` s ; puis reprend sa ronde.
## Un nouveau coup relance l'état (enter).

var _stun: float = 0.0
var _flee: float = 0.0
var _fleeing: bool = false
var _from: Vector3 = Vector3.ZERO


func enter() -> void:
	var hit: MonsterHit = monster.last_hit
	_stun = hit.stun if hit != null else 1.0
	_flee = hit.flee if hit != null else 0.0
	_from = hit.origin if hit != null else monster.global_position
	_fleeing = false
	monster.stop()
	if hit != null and hit.knockback > 0.0:
		monster.velocity += hit.push_direction() * hit.knockback
	monster.perception.enabled = false
	monster.perception.reset()
	var loco: MonsterLocomotion = monster.locomotion
	loco.rear_target = 0.0
	loco.crouch_target = 0.7
	loco.alert_target = 0.0
	loco.gallop_target = 0.0
	loco.jaw_target = 0.6
	loco.tremble = 1.0
	loco.lunge_amount = 0.0
	loco.grab_amount = 0.0
	loco.look_mode = MonsterLocomotion.Look.WANDER
	loco.has_look_target = false
	monster.audio.set_breath(MonsterAudio.Breath.HEAVY)
	monster.audio.click_rate = 0.0
	monster.set_eye_glow(0.15)


func exit() -> void:
	monster.perception.enabled = true


func physics_update(delta: float) -> void:
	if not _fleeing:
		_stun -= delta
		if _stun > 0.0:
			return
		if _flee <= 0.0:
			monster.change_state(Monster.WANDER)
			return
		_fleeing = true
		monster.locomotion.crouch_target = 0.3
		monster.locomotion.tremble = 0.4
		monster.set_eye_glow(0.5)
		monster.move_to(_point_away(), monster.retreat_speed * 1.4)
		return
	_flee -= delta
	if _flee <= 0.0:
		monster.change_state(Monster.WANDER)
	elif monster.arrived() or monster.is_stuck():
		monster.move_to(_point_away(), monster.retreat_speed * 1.4)


## Point du navmesh le plus loin possible de l'origine du coup, parmi quelques tirages.
func _point_away() -> Vector3:
	var best: Vector3 = monster.random_point_near(monster.global_position, 20.0)
	var best_d: float = best.distance_to(_from)
	for i: int in 6:
		var c: Vector3 = monster.random_point_near(monster.global_position, 20.0)
		var d: float = c.distance_to(_from)
		if d > best_d:
			best = c
			best_d = d
	return best
