class_name LootEntry
extends Resource
## Une ligne d'une table de butin : objet, poids relatif, quantité tirée entre min et max.

@export var item: ItemDef
@export var weight: float = 1.0
@export var min_count: int = 1
@export var max_count: int = 1
