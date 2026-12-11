class_name OpeningsStyle
extends Archetype
## Habillage des ouvertures pour un style de maison (id = HouseStyle.id ; « default » sinon) :
## bois, couleurs de peinture, profils de chambranle, volets, rideaux. Ajouter un style =
## 1 .tres dans archetypes/openings/styles/ + son chemin dans OpeningsRegistry.STYLES.

## Bois des portes et menuiseries (ids catalogue « door_wood ») et poids.
@export var woods: PackedStringArray = PackedStringArray(["stained_pine"])
@export var wood_weights: PackedFloat32Array = PackedFloat32Array()
## Couleurs de peinture (une tirée pour les portes, une pour les fenêtres et volets).
@export var paints: PackedColorArray = PackedColorArray([Color(0.78, 0.76, 0.7)])
@export var paint_chance: float = 0.6
## Profils de chambranle (noms de FrameModels.PROFILES) et poids.
@export var casing_profiles: PackedStringArray = PackedStringArray(["bead"])
## Largeur du chambranle (m).
@export var casing_width: Vector2 = Vector2(0.07, 0.09)
## Encadrement extérieur en pierre ou enduit clair autour des fenêtres.
@export var stone_surround: float = 0.0

@export_group("Volets")
@export var shutter_chance: float = 0.6
## Types : planks_z (planches et barres en Z), louvre (persiennes), panel (panneaux).
@export var shutter_types: PackedStringArray = PackedStringArray(["planks_z"])
@export var shutter_weights: PackedFloat32Array = PackedFloat32Array()
@export var interior_shutter_chance: float = 0.0

@export_group("Rideaux")
@export var curtain_chance: float = 0.5
## Tissus du catalogue (ids « fabric », « use:curtain »).
@export var fabrics: PackedStringArray = PackedStringArray(["fabric001"])
## Rideaux jusqu'au sol (sinon à l'appui).
@export var long_curtain_chance: float = 0.3
