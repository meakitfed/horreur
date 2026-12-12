class_name VaccineComponent
extends ItemComponent
## Vaccin : immunise (effet « immunité » portant vaccine_tag, pendant duration) contre les maladies
## dont DiseaseDef.vaccine_tag est ce tag. Ne guérit pas une maladie déjà en cours.

const TAG := &"immunite"

@export var vaccine_tag: StringName = &""
## Durée de l'immunité (s ; 0 = toute la partie).
@export var duration: float = 1200.0

var _effect: StatusEffect


func consumable() -> bool:
	return true


func on_consume(ctx: ConsumeContext) -> void:
	ctx.apply_effect(immunity())


## Effet d'immunité (construit une fois).
func immunity() -> StatusEffect:
	if _effect == null:
		_effect = StatusEffect.new()
		_effect.id = StringName("immunite_%s" % vaccine_tag)
		_effect.name = "Immunité"
		_effect.duration = duration
		_effect.tags = [TAG, vaccine_tag]
	return _effect
