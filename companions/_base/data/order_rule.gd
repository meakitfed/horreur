class_name OrderRule
extends Resource
## Ce que le compagnon fait d'un ordre compris.

## Identifiant de l'ordre (OrderDef.id).
@export var order: StringName = &""
## Comportement qui l'exécute (BehaviourDef.id) ; vide : il se tait pendant hold s (« chut »), tout de suite et sans
## quitter l'ordre en cours.
@export var behaviour: StringName = &""
## Palier minimal de celui qui parle ; en dessous, refus certain.
@export var min_level: StringName = &""
@export_range(0, 1) var difficulty: float = 0.0
## Durée (s) pendant laquelle l'ordre reste en vigueur.
@export var hold: float = 10.0
## Bref : l'ordre d'avant est mis de côté, et reprend ensuite pour le temps qui lui restait.
@export var brief: bool = false
## Le ramène vers quelqu'un : bloqué en route, il peut réapparaître près de lui (CompanionRescue).
@export var joins: bool = false
## Donné avant l'arrivée du danger, il le laisse encore s'interposer ou faire diversion.
@export var defends: bool = false
@export var params: Dictionary = {}
