class_name StatModifier
extends Resource
## Modification d'une stat (ids.gd) par un effet. Résolution (EffectStack) :
## base + Σ ADD, puis × Π MUL, puis au moins chaque MAX, puis bornes de la stat.
## Multiplié par le nombre de piles (ADD : × piles, MUL : puissance piles, MAX : inchangé) et par
## le poids de rampe de l'effet (0..1).

enum Op { ADD, MUL, MAX }

@export var stat: StringName = &""
@export var op: Op = Op.ADD
@export var value: float = 0.0
