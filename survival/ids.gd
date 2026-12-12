class_name Stat
extends RefCounted
## Identifiants des statistiques modulables par les effets (StatModifier.stat), leur valeur de base
## et leurs bornes. Perception normalisée 0..1 ; corps et métabolisme en multiplicateurs (base 1).
## Ajouter une stat = une constante + une entrée dans BASE et BOUNDS.

# Vue
const VISION_BLUR: StringName = &"vision_blur"
const VISION_WOBBLE: StringName = &"vision_wobble"
const VISION_DOUBLE: StringName = &"vision_double"
const VISION_TUNNEL: StringName = &"vision_tunnel"
const VISION_TINT: StringName = &"vision_tint"
const VISION_DARK: StringName = &"vision_dark"
# Ouïe
const HEARING_MUFFLE: StringName = &"hearing_muffle"
const HEARING_RING: StringName = &"hearing_ring"
# Corps
const MOVE_MUL: StringName = &"move_mul"
const SPRINT_MUL: StringName = &"sprint_mul"
const CAN_SPRINT: StringName = &"can_sprint"
const STAMINA_MAX: StringName = &"stamina_max"
const STAMINA_REGEN: StringName = &"stamina_regen"
# Métabolisme
const HUNGER_RATE: StringName = &"hunger_rate"
const FATIGUE_RATE: StringName = &"fatigue_rate"
const HEALTH_REGEN: StringName = &"health_regen"

## Valeur sans aucun effet.
const BASE: Dictionary[StringName, float] = {
	VISION_BLUR: 0.0, VISION_WOBBLE: 0.0, VISION_DOUBLE: 0.0, VISION_TUNNEL: 0.0,
	VISION_TINT: 0.0, VISION_DARK: 0.0, HEARING_MUFFLE: 0.0, HEARING_RING: 0.0,
	MOVE_MUL: 1.0, SPRINT_MUL: 1.0, CAN_SPRINT: 1.0, STAMINA_MAX: 1.0, STAMINA_REGEN: 1.0,
	HUNGER_RATE: 1.0, FATIGUE_RATE: 1.0, HEALTH_REGEN: 0.0,
}

## Bornes appliquées après résolution (x = min, y = max).
const BOUNDS: Dictionary[StringName, Vector2] = {
	VISION_BLUR: Vector2(0.0, 1.0), VISION_WOBBLE: Vector2(0.0, 1.0), VISION_DOUBLE: Vector2(0.0, 1.0),
	VISION_TUNNEL: Vector2(0.0, 1.0), VISION_TINT: Vector2(0.0, 1.0), VISION_DARK: Vector2(0.0, 1.0),
	HEARING_MUFFLE: Vector2(0.0, 1.0), HEARING_RING: Vector2(0.0, 1.0),
	MOVE_MUL: Vector2(0.1, 2.0), SPRINT_MUL: Vector2(0.0, 2.0), CAN_SPRINT: Vector2(0.0, 1.0),
	STAMINA_MAX: Vector2(0.1, 3.0), STAMINA_REGEN: Vector2(0.0, 5.0),
	HUNGER_RATE: Vector2(0.0, 10.0), FATIGUE_RATE: Vector2(0.0, 10.0), HEALTH_REGEN: Vector2(-50.0, 50.0),
}

## Stats envoyées au propriétaire dans le PerceptionProfile (ordre du tableau réseau).
const PROFILE: Array[StringName] = [
	VISION_BLUR, VISION_WOBBLE, VISION_DOUBLE, VISION_TUNNEL, VISION_TINT, VISION_DARK,
	HEARING_MUFFLE, HEARING_RING, MOVE_MUL, SPRINT_MUL, CAN_SPRINT,
]


static func is_known(stat: StringName) -> bool:
	return BASE.has(stat)


static func clamp_value(stat: StringName, value: float) -> float:
	var b: Vector2 = BOUNDS.get(stat, Vector2(-INF, INF))
	return clampf(value, b.x, b.y)
