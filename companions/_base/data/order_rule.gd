class_name OrderRule
extends Resource
## Ce que le compagnon fait d'un ordre compris.

## Identifiant de l'ordre (OrderDef.id).
@export var order: StringName = &""
## Comportement qui l'exécute (BehaviourDef.id).
@export var behaviour: StringName = &""
## Palier minimal de celui qui parle ; en dessous, refus certain.
@export var min_level: StringName = &""
@export_range(0, 1) var difficulty: float = 0.0
## Durée (s) pendant laquelle l'ordre reste en vigueur.
@export var hold: float = 10.0
@export var params: Dictionary = {}
