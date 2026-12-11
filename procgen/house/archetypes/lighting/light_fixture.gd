class_name LightFixture
extends Archetype
## Luminaire (archétype) : où il se fixe, dans quelles pièces et maisons il est cohérent, son
## modèle (entrée du catalogue ou modèle procédural de LightingModels) et sa lumière.
## Ajouter un luminaire = 1 fichier .tres dans archetypes/lighting/fixtures/ + 1 ligne dans
## LightingRegistry.FIXTURES. Un nouveau modèle procédural : 1 fonction dans LightingModels.

enum Mount {
	CEILING, ## au plafond (plafonnier, suspension, ampoule sur fil, tube)
	WALL, ## au mur (applique), circuit de la pièce
	SURFACE, ## posé sur un meuble (lampe de chevet, de bureau), son propre interrupteur
	FLOOR, ## lampadaire au sol, son propre interrupteur
}

@export var mount: Mount = Mount.CEILING
## Type (lu par les comportements) : bulb, tube, pendant, bowl, chandelier, sconce, lamp.
@export var kind: StringName = &"bulb"
## Modèle : id d'une entrée MODEL du catalogue, ou « proc:<nom> » (LightingModels.PROCEDURAL).
@export var model: String = "proc:bare_bulb"
## Ampoule ajoutée sous un modèle du catalogue qui n'en a pas (douille nue) : id du catalogue.
@export var bulb_model: String = ""
## Il porte son propre interrupteur (lampe posée, douille à tirette).
@export var own_switch: bool = false

@export_group("Cohérence")
## Pièces au sens du catalogue (« living », « cellar »... ; RoomArchetype.catalog_room) ; vide = toutes.
@export var rooms: PackedStringArray = PackedStringArray()
## Styles de maison (HouseStyle.id) ; vide = tous.
@export var styles: PackedStringArray = PackedStringArray()
## Richesse de la maison acceptée (min, max).
@export var wealth: Vector2 = Vector2(0.0, 1.0)
## Hauteur libre minimale sous le luminaire (plafonds suspendus : passage de la tête).
@export var min_clearance: float = 1.95

@export_group("Pose")
## Longueur du fil ou de la tige sous le plafond (m), tirée dans l'intervalle (modèles procéduraux).
@export var drop: Vector2 = Vector2(0.0, 0.0)
## Hauteur du point de fixation au-dessus du sol (appliques), tirée dans l'intervalle.
@export var mount_height: Vector2 = Vector2(1.75, 1.9)
## Deux luminaires sur le circuit si la pièce est longue (plafond) ou le mur assez large (applique).
@export var allow_pair: bool = true

@export_group("Lumière")
## Couleur (température de l'ampoule), énergie et portée.
@export var color: Color = Color(1.0, 0.78, 0.52)
@export var energy: float = 2.0
@export var light_range: float = 7.0
@export var attenuation: float = 1.3
## Position de la source dans le repère du luminaire (ancrage à l'origine) ; NAN en x = auto.
@export var light_offset: Vector3 = Vector3(NAN, 0.0, 0.0)
## Priorité pour recevoir une ombre (0 = jamais) : les plus grandes sources d'abord.
@export var shadow_priority: float = 1.0
## Filament incandescent : la couleur rougeoie quand le niveau baisse (faux pour un tube).
@export var incandescent: bool = true


## Ce luminaire convient-il à cette pièce de cette maison ? (catalog_room &"" : toute pièce)
func accepts(catalog_room: StringName, style_id: StringName, house_wealth: float, clearance: float, height: float) -> bool:
	if catalog_room != &"" and not rooms.is_empty() and not rooms.has(String(catalog_room)):
		return false
	if not styles.is_empty() and not styles.has(String(style_id)):
		return false
	if house_wealth < wealth.x or house_wealth > wealth.y:
		return false
	return clearance - height >= min_clearance or mount != Mount.CEILING


func is_lamp() -> bool:
	return mount == Mount.SURFACE or mount == Mount.FLOOR
