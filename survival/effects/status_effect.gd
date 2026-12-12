class_name StatusEffect
extends Resource
## Effet / statut empilable (effects/defs/<id>.tres + 1 ligne SurvivalRegistry.EFFECTS).

## REFRESH : une pile, durée relancée. ADD : piles qui s'additionnent (jusqu'à max_stacks), durée
## relancée. INDEPENDENT : instances séparées avec chacune leur durée (au plus max_stacks).
enum StackMode { REFRESH, ADD, INDEPENDENT }

@export var id: StringName = &""
@export var name: String = ""
@export_multiline var description: String = ""
## Durée (s) ; 0 = jusqu'au retrait.
@export var duration: float = 0.0
@export var stack_mode: StackMode = StackMode.REFRESH
@export var max_stacks: int = 1
@export var modifiers: Array[StatModifier] = []
## Montée et descente progressives de l'effet (s).
@export var ramp_in: float = 0.0
@export var ramp_out: float = 0.0
@export var tags: Array[StringName] = []
## Couleur de la teinte (stat vision_tint), mélangée entre effets selon leur contribution.
@export var tint_color: Color = Color(1.0, 1.0, 1.0)
## Comportement scripté facultatif (script qui étend EffectBehavior).
@export var behavior: Script


## Contribution de la teinte d'une pile (pour mélanger les couleurs).
func tint_amount() -> float:
	var total: float = 0.0
	for m: StatModifier in modifiers:
		if m.stat == Stat.VISION_TINT and m.op == StatModifier.Op.ADD:
			total += m.value
	return total
