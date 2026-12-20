class_name MineLightSwitch
extends Archetype
## Commande d'un circuit de mine (archétype) : boîtier à levier, sectionneur à couteau, groupe
## électrogène… Dit où il se pose, ce que dit l'invite et ce qu'il impose au circuit.
## Ajouter une commande = 1 fichier .tres dans lights/switches/ + 1 ligne dans
## MineLightRegistry.SWITCHES (+ 1 ligne dans docs/CATALOGUE.md, section 6). Nouveau modèle :
## 1 fonction dans MineLightModels (switch_body / switch_lever).

enum Mount {
	WALL, ## contre la paroi, à hauteur de main
	FLOOR, ## posé au sol devant la paroi (obstacle)
}

@export var mount: Mount = Mount.WALL
## Modèle procédural (MineLightModels.SWITCHES).
@export var model: StringName = &"lever_box"
## Genres de zones où la poser (UndergroundZone.kind).
@export var zone_kinds: PackedStringArray = PackedStringArray(["room", "gallery", "junction", "dead_end"])
## Invite quand le circuit est éteint / allumé.
@export var prompt_on: String = "Allumer"
@export var prompt_off: String = "Éteindre"
## Son de manœuvre (LightingSounds).
@export var click_sound: StringName = &"click_rotary"
## Comportement imposé au circuit (id de LightingRegistry ; vide = tiré selon l'état).
@export var behaviour: StringName = &""
## Ronronnement tant que le circuit est allumé (0 = aucun) et sa hauteur (groupe électrogène).
@export_range(0.0, 1.0) var hum: float = 0.0
@export var hum_pitch: float = 1.0
## Boîte d'interaction (repère de la commande : Z sort de la paroi, Y vers le haut).
@export var size: Vector3 = Vector3(0.3, 0.4, 0.2)
## Centre de la boîte dans ce repère.
@export var center: Vector3 = Vector3(0.0, 0.0, 0.1)
## Bloque les joueurs (couche 1) en plus d'être visé.
@export var solid: bool = false


func accepts(z: UndergroundZone) -> bool:
	return zone_kinds.has(String(z.kind))
