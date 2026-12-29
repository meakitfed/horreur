class_name NeedDef
extends Resource
## Un besoin, de 0 à 1 : `hunger`, `attention` et `fear` pressent quand ils montent, `energy` quand il baisse.

@export var id: StringName = &""
@export_range(0, 1) var start: float = 0.0
## Variation par minute, éveillé puis au repos (négative : baisse).
@export var rate: float = 0.0
@export var rest_rate: float = 0.0
