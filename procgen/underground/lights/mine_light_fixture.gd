class_name MineLightFixture
extends Archetype
## Luminaire de mine (archétype) : lampe pendue à la voûte, guirlande d'ampoules le long d'une
## galerie, lanterne accrochée à la paroi. Dit dans quelles zones il est cohérent
## (UndergroundZone.kind / room_type), comment il se pose et quelle lumière il donne.
## Ajouter un luminaire = 1 fichier .tres dans lights/fixtures/ + 1 ligne dans
## MineLightRegistry.FIXTURES (+ 1 ligne dans docs/CATALOGUE.md, section 6).
## Nouveau modèle procédural : 1 fonction dans MineLightModels.

enum Mount {
	HANG, ## pendu sous la voûte par un fil (un luminaire par point de plafond retenu)
	STRING, ## guirlande : câble tendu d'un point de plafond à l'autre, ampoules espacées
	WALL, ## accroché à un crochet planté dans la paroi
}

@export var mount: Mount = Mount.HANG
## Type lu par les comportements des circuits (LightBehaviour.kinds) : bulb, pendant, lamp.
@export var kind: StringName = &"bulb"
## Modèle : id d'une entrée MODEL du catalogue (assets/library) ou « proc:<nom> »
## (MineLightModels.PROCEDURAL). Un modèle du catalogue absent retombe sur « proc:bulb ».
@export var model: String = "proc:bulb"

@export_group("Cohérence")
## Genres de zones acceptés (UndergroundZone.kind : room, gallery, junction, dead_end).
@export var zone_kinds: PackedStringArray = PackedStringArray(["room", "junction"])
## Archétypes de salle acceptés (vide = toutes) ; ignoré hors des salles.
@export var room_types: PackedStringArray = PackedStringArray()
## Nombre minimal de cases de la zone (une guirlande demande au moins deux cases).
@export var min_cells: int = 1

@export_group("Pose")
## Fil sous la voûte (m), tiré dans l'intervalle ; allongé sous une voûte haute.
@export var drop: Vector2 = Vector2(0.15, 0.5)
## Hauteur visée du bas du luminaire au-dessus du sol sous une voûte haute (m).
@export var hang_height: float = 2.6
## Hauteur minimale du bas du luminaire au-dessus du sol (passage de la tête, m).
@export var min_clearance: float = 2.0
## Écart minimal entre deux luminaires d'une zone ; guirlande : écart entre ampoules (m).
@export var spacing: float = 5.0
## Luminaires au plus par zone (guirlande : une par zone).
@export var max_per_zone: int = 2
## Guirlande : une source de lumière toutes les N ampoules (les autres ne font que luire).
@export var lights_every: int = 2

@export_group("Lumière")
@export var color: Color = Color(1.0, 0.72, 0.45)
@export var energy: float = 1.8
@export var light_range: float = 6.5
@export var attenuation: float = 1.4
## Priorité pour recevoir une ombre (0 = jamais).
@export var shadow_priority: float = 1.0
## Filament : la couleur rougeoie quand le niveau baisse.
@export var incandescent: bool = true


## Ce luminaire convient-il à cette zone ?
func accepts(z: UndergroundZone) -> bool:
	if not zone_kinds.has(String(z.kind)):
		return false
	if z.kind == &"room" and not room_types.is_empty() and not room_types.has(String(z.room_type)):
		return false
	if z.cells.size() < min_cells:
		return false
	return mount == Mount.WALL or z.height >= min_clearance + 0.25
