class_name RoomDecor
extends Archetype
## Décor d'un genre de pièce (au sens du catalogue : living, kitchen, cellar...) : petits objets
## (DecorRule), tableaux, textiles, poussière. Tiré une fois par pièce parmi ceux qui conviennent.
## Ajouter : un .tres dans archetypes/decor/rooms/ + son chemin dans DecorRegistry.ROOMS.

## Pièces du catalogue acceptées (RoomArchetype.catalog_room).
@export var rooms: PackedStringArray = PackedStringArray()
## Styles de maison acceptés (HouseStyle.id) ; vide = tous.
@export var styles: Array[StringName] = []
@export var rules: Array[DecorRule] = []

@export_group("Tableaux")
## Chance d'avoir des tableaux, et nombre (min, max) d'emplacements.
@export_range(0.0, 1.0) var painting_chance: float = 0.0
@export var paintings: Vector2i = Vector2i(1, 3)
## Genres préférés (« art: » du catalogue) ; vide = tous.
@export var painting_art: PackedStringArray = PackedStringArray()

@export_group("Textiles")
@export_range(0.0, 1.0) var rug_chance: float = 0.0
@export_range(0.0, 1.0) var curtain_chance: float = 0.0

@export_group("Poussière")
## Toiles d'araignée : chance par coin de plafond.
@export_range(0.0, 1.0) var cobweb_chance: float = 0.3
## Poussière au sol (opacité relative).
@export var dust: float = 1.0


func accepts(catalog_room: StringName, style: HouseStyle) -> bool:
	if not rooms.has(String(catalog_room)):
		return false
	return styles.is_empty() or style == null or styles.has(style.id)
