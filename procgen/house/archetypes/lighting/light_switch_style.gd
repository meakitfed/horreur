class_name LightSwitchStyle
extends Archetype
## Interrupteur mural d'époque (archétype), modélisé par LightingModels : plaque ou socle, et
## organe mobile (bouton rotatif, bascule, poussoir à bascule). Un style par maison, cohérent
## avec son époque ; les pièces de service (cave, grenier) peuvent prendre un style « utilitaire »
## monté en saillie avec sa gaine de fil apparente.
## Ajouter un style = 1 fichier .tres dans archetypes/lighting/switches/ + 1 ligne dans
## LightingRegistry.SWITCHES.

enum Model {
	ROTARY, ## socle rond en porcelaine ou bakélite, manette rotative (quart de tour)
	TOGGLE, ## plaque, petite manette qui bascule haut / bas
	ROCKER, ## plaque, large touche à bascule
}

@export var model: Model = Model.TOGGLE
## Époques (HouseStyle.era : 19c, early20c, mid20c) ; vide = toutes.
@export var eras: PackedStringArray = PackedStringArray()
## Styles de maison (HouseStyle.id) ; vide = tous.
@export var styles: PackedStringArray = PackedStringArray()
## Style des pièces de service (cave, grenier, débarras).
@export var utility: bool = false
## Gaine de fil apparente jusqu'au plafond (montage en saillie).
@export_range(0.0, 1.0) var conduit_chance: float = 0.0

@export_group("Matériaux")
@export var plate_color: Color = Color(0.86, 0.83, 0.76)
@export var plate_metallic: float = 0.0
@export var plate_roughness: float = 0.35
@export var knob_color: Color = Color(0.12, 0.08, 0.06)
@export var knob_metallic: float = 0.0
@export var knob_roughness: float = 0.3

@export_group("Son")
## Son du clic (LightingSounds) : click_rotary, click_toggle, click_rocker.
@export var click: StringName = &"click_toggle"


func accepts(era: StringName, style_id: StringName) -> bool:
	return (eras.is_empty() or eras.has(String(era))) and (styles.is_empty() or styles.has(String(style_id)))
