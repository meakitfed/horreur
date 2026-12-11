class_name OpeningsRegistry
extends RefCounted
## Registre des archétypes d'ouvertures (procgen/house/archetypes/openings/) : modèles de portes,
## de fenêtres, et habillage par style de maison. Ajouter un archétype = son .tres (copier un
## voisin) + 1 ligne ci-dessous. Ordre = ordre des tirages : ajouter à la fin.

const DIR := "res://procgen/house/archetypes/openings/"

const DOORS: PackedStringArray = [
	DIR + "doors/panel_2.tres",
	DIR + "doors/panel_4.tres",
	DIR + "doors/panel_6.tres",
	DIR + "doors/glazed.tres",
	DIR + "doors/cellar_planks.tres",
	DIR + "doors/front_massive.tres",
	DIR + "doors/front_planks.tres",
	DIR + "doors/front_panel_4.tres",
	DIR + "doors/closet.tres",
]

const WINDOWS: PackedStringArray = [
	DIR + "windows/french_2x3.tres",
	DIR + "windows/french_2x2.tres",
	DIR + "windows/french_transom.tres",
	DIR + "windows/single_4.tres",
	DIR + "windows/single_1.tres",
	DIR + "windows/vent_bars.tres",
	DIR + "windows/vent_sash.tres",
]

## Habillage par style de maison (id = HouseStyle.id) ; « default » pour les autres.
const STYLES: PackedStringArray = [
	DIR + "styles/default.tres",
	DIR + "styles/rurale.tres",
	DIR + "styles/ouvriere.tres",
	DIR + "styles/bourgeoise.tres",
]

static var _doors: Array[DoorArchetype] = []
static var _windows: Array[WindowArchetype] = []
static var _styles: Array[OpeningsStyle] = []


static func doors() -> Array[DoorArchetype]:
	if _doors.is_empty():
		for p: String in DOORS:
			_doors.append(load(p) as DoorArchetype)
	return _doors


static func windows() -> Array[WindowArchetype]:
	if _windows.is_empty():
		for p: String in WINDOWS:
			_windows.append(load(p) as WindowArchetype)
	return _windows


static func styles() -> Array[OpeningsStyle]:
	if _styles.is_empty():
		for p: String in STYLES:
			_styles.append(load(p) as OpeningsStyle)
	return _styles


## Habillage du style de maison style_id (celui de « default » s'il n'en a pas).
static func style_for(style_id: StringName) -> OpeningsStyle:
	var fallback: OpeningsStyle = null
	for s: OpeningsStyle in styles():
		if s.id == style_id:
			return s
		if s.id == &"default":
			fallback = s
	return fallback
