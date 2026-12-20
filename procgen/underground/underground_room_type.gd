class_name UndergroundRoomType
extends Resource
## Archétype de salle souterraine (un .tres dans rooms/ + une ligne dans UndergroundRoomTypes.LIST).
## Une salle est un bloc de cases au même niveau ; sa forme (paroi de terre irrégulière, voûte,
## piliers, éboulis) est calculée par UndergroundField, son mobilier par UndergroundDresser.

@export var id: StringName
@export var display_name: String = ""
## Poids du tirage entre archétypes possibles.
@export var weight: float = 1.0
## Taille en cases : x en travers de l'arrivée, y en profondeur (plages incluses).
@export var size_min := Vector2i(1, 1)
@export var size_max := Vector2i(2, 2)
## Hauteur sous voûte au centre (m) et retombée de la voûte contre les parois (m).
@export var ceiling: float = 3.0
@export var arch: float = 0.8
## Amplitude du relief des parois (m, vers l'extérieur ; plafonnée à UndergroundField.MAX_ROOM_AMP).
@export var wall_amp: float = 0.55
## Piliers de roche laissés entre les cases (chambres et piliers).
@export var pillars: bool = false
@export var pillar_radius: float = 0.9
## Tas d'éboulis au sol : nombre par case (moyenne) et hauteur maximale (m).
@export var heaps_per_cell: float = 0.0
@export var heap_height: float = 0.0
## Seulement au bout d'une galerie (salle d'une case, pas d'autre sortie).
@export var dead_end: bool = false
## Sorties en plus de l'arrivée (plage incluse).
@export var exits := Vector2i(1, 2)
## Boisage (cadres) contre les parois.
@export var timbered: bool = false
## Chances par case : caisses, wagonnet.
@export_range(0.0, 1.0) var crate_chance: float = 0.3
@export_range(0.0, 1.0) var cart_chance: float = 0.1
