class_name PerceptionProfile
extends RefCounted
## Ce que perçoit et peut faire un joueur, résolu par l'hôte (EffectStack.resolve_profile) et envoyé
## à son propriétaire (SurvivalSync) : stats de Stat.PROFILE + couleur de teinte.
## Rendu purement local : PerceptionFX (vue), AudioFX (ouïe), BodyFX (vitesse, course).

## Seuil sous lequel une stat de perception est considérée nulle (rendu coupé).
const EPSILON: float = 0.002

var values: Dictionary[StringName, float] = {}
var tint_color: Color = Color(1.0, 1.0, 1.0)


func _init() -> void:
	for stat: StringName in Stat.PROFILE:
		values[stat] = float(Stat.BASE[stat])


func get_value(stat: StringName) -> float:
	return values.get(stat, float(Stat.BASE.get(stat, 0.0)))


func can_sprint() -> bool:
	return get_value(Stat.CAN_SPRINT) > 0.5


## Aucun effet de vue : le shader plein écran est masqué (aucun coût).
func is_vision_neutral() -> bool:
	for stat: StringName in [Stat.VISION_BLUR, Stat.VISION_WOBBLE, Stat.VISION_DOUBLE,
			Stat.VISION_TUNNEL, Stat.VISION_TINT, Stat.VISION_DARK]:
		if get_value(stat) > EPSILON:
			return false
	return true


func is_hearing_neutral() -> bool:
	return get_value(Stat.HEARING_MUFFLE) <= EPSILON and get_value(Stat.HEARING_RING) <= EPSILON


## Tableau compact pour le réseau (ordre de Stat.PROFILE, puis la teinte RVB).
func to_packed() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for stat: StringName in Stat.PROFILE:
		out.append(get_value(stat))
	out.append(tint_color.r)
	out.append(tint_color.g)
	out.append(tint_color.b)
	return out


static func from_packed(data: PackedFloat32Array) -> PerceptionProfile:
	var p := PerceptionProfile.new()
	var n: int = Stat.PROFILE.size()
	if data.size() < n + 3:
		return p
	for i: int in n:
		p.values[Stat.PROFILE[i]] = Stat.clamp_value(Stat.PROFILE[i], data[i])
	p.tint_color = Color(data[n], data[n + 1], data[n + 2])
	return p


func is_equal_approx_to(other: PerceptionProfile, eps: float = 0.001) -> bool:
	if other == null:
		return false
	for stat: StringName in Stat.PROFILE:
		if absf(get_value(stat) - other.get_value(stat)) > eps:
			return false
	return tint_color.is_equal_approx(other.tint_color)
