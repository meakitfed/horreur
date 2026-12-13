class_name PMVoiceMood
extends RefCounted
## Humeurs de la voix (clés de PMAudioTuning.mood_weights / mood_interval), tirées de l'état du cerveau.

const CALM: StringName = &"calm"
const CURIOUS: StringName = &"curious"
const HUNT: StringName = &"hunt"
const ATTACK: StringName = &"attack"
const FLEE: StringName = &"flee"
const PAIN: StringName = &"pain"


static func from_brain_state(s: int) -> StringName:
	if s == PMBrain.State.APPROACH:
		return HUNT
	if s == PMBrain.State.ATTACK:
		return ATTACK
	if s == PMBrain.State.FLEE or s == PMBrain.State.COWER:
		return FLEE
	if s == PMBrain.State.STUNNED:
		return PAIN
	if s == PMBrain.State.STARE or s == PMBrain.State.INVESTIGATE or s == PMBrain.State.MOTH \
			or s == PMBrain.State.SOCIAL:
		return CURIOUS
	return CALM
