class_name BehaviourDef
extends Resource
## Un comportement possible : sa logique (script dérivé de Behaviour) et ses réglages.

enum Tier { WHIM, LIFE, SOCIAL, ORDER, DANGER, REFLEX }

@export var id: StringName = &""
@export var name: String = ""
## Script qui étend Behaviour.
@export var logic: Script
## Étage de priorité : envie < vie < social < ordre < danger < réflexe.
@export var tier: Tier = Tier.WHIM
@export var weight: float = 1.0
## Secondes avant de pouvoir recommencer.
@export var cooldown: float = 0.0
@export var min_time: float = 0.0
## 0 : pas de limite.
@export var max_time: float = 0.0
@export var params: Dictionary = {}
