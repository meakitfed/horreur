class_name HandActionPlayer
extends RefCounted
## Déroulé d'une action pour un joueur, partagé par son corps et ses bras en vue subjective : les
## deux montrent la même étape au même instant. Les bras (ArmRig) lisent action, time et target.

var action: HandAction
var target: ActionTarget
var time: float = 0.0
## Change à chaque début, fin ou interruption (ArmRig fond alors sa pose).
var serial: int = 0
var _touched: bool = false


## Lance a (remplace l'action en cours). Renvoie le délai (s) avant le contact.
func play(a: HandAction, p_target: ActionTarget) -> float:
	if a == null:
		return 0.0
	action = a
	target = p_target
	time = 0.0
	_touched = false
	serial += 1
	return a.contact


func stop() -> void:
	if action == null:
		return
	action = null
	target = null
	serial += 1


func is_playing(id: StringName = &"") -> bool:
	return action != null and (id == &"" or action.id == id)


## Avance ; chest : position des épaules (monde). Renvoie vrai à l'instant du contact.
func update(delta: float, chest: Vector3) -> bool:
	if action == null:
		return false
	if target != null and action.uses_target():
		var before: bool = time < action.contact or action.loop_to > 0.0
		if (before and target.lost()) or target.xf().origin.distance_to(chest) > action.max_distance:
			stop()
			return false
	time += delta
	if action.loop_to > action.loop_from and time >= action.loop_to:
		time = action.loop_from + fmod(time - action.loop_from, action.loop_to - action.loop_from)
	var hit: bool = not _touched and time >= action.contact
	_touched = _touched or hit
	if time >= action.duration and action.loop_to <= 0.0:
		stop()
	return hit


## Étapes qui encadrent l'instant présent : [avant, après, mélange] ; null = pose normale.
static func span(keys: Array[ActionKey], t: float, duration: float) -> Array:
	var prev: ActionKey = null
	for k: ActionKey in keys:
		if t < k.time:
			var t0: float = prev.time if prev != null else 0.0
			return [prev, k, k.weight((t - t0) / maxf(k.time - t0, 0.001))]
		prev = k
	if prev == null:
		return [null, null, 0.0]
	var u: float = clampf((t - prev.time) / maxf(duration - prev.time, 0.001), 0.0, 1.0)
	return [prev, null, u * u * (3.0 - 2.0 * u)]
