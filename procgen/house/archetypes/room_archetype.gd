class_name RoomArchetype
extends Archetype
## Archétype de pièce : une variante d'un type de pièce du plan (HousePlan.RoomType), avec ses
## contraintes (surface, niveau préféré, styles), son étiquette de catalogue, son humidité et
## ses règles de mobilier. Tiré une fois par pièce (feature plan) parmi ceux qui conviennent.

## Type de pièce du plan auquel s'applique la variante.
@export var room_type: HousePlan.RoomType = HousePlan.RoomType.BEDROOM
## Surface (m², murs compris) acceptée.
@export var min_area: float = 0.0
@export var max_area: float = 1000.0
## Niveaux acceptés (FloorPlan.Kind) ; vide = tous.
@export var levels: Array[int] = []
## Niveau préféré (poids x preferred_boost), -1 = aucun.
@export var preferred_level: int = -1
@export var preferred_boost: float = 3.0
## Styles de maison acceptés (HouseStyle.id) ; vide = tous.
@export var styles: Array[StringName] = []
## Pièce au sens du catalogue (« room: » : living, kitchen, study...).
@export var catalog_room: StringName = &"any"
## Humidité propre de la pièce (0..1) : zone mouillée ajoutée par la feature structure.
@export_range(0.0, 1.0) var wet: float = 0.0
## Mobilier, dans l'ordre de pose.
@export var furniture: Array[FurnitureRule] = []
## Étiquettes de décor libres (lues par la feature décor).
@export var decor_tags: PackedStringArray = PackedStringArray()


func accepts(room: HousePlan.Room, level_kind: int, style: HouseStyle) -> bool:
	if room.type != room_type:
		return false
	var a: float = room.area()
	if a < min_area or a > max_area:
		return false
	if not levels.is_empty() and not levels.has(level_kind):
		return false
	return styles.is_empty() or style == null or styles.has(style.id)
