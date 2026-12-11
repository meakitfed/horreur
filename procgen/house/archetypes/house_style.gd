class_name HouseStyle
extends Archetype
## Style (archétype) d'une maison, appliqué à toute la maison : époque, étiquettes du catalogue,
## palette de matériaux, probabilités de forme, de sous-sol et d'étages, état et richesse.
## Tiré une fois par maison (HouseArchetypes.style_for_seed) et lu par toutes les features.
##
## Matériaux : chaque option est un Dictionary {"m": nom, "tint": Color, "jitter": float, "w": poids}.
## nom = matériau de env/materials (« brick ») ou entrée MATERIAL du catalogue (« cat:wp_damask_sage »).
## tint multiplie la couleur (blanc par défaut), jitter la fait varier (± fraction), w = poids de tirage.

## Époque, au sens des étiquettes « era: » du catalogue (old, 19c, early20c, mid20c).
@export var era: StringName = &"early20c"
## Valeurs « style: » du catalogue qui conviennent (rural, modest, bourgeois...).
@export var catalog_styles: PackedStringArray = PackedStringArray()

@export_group("Plan")
## Poids rectangle / L / T (vide = HousePlan.SHAPE_WEIGHTS).
@export var shape_weights: PackedFloat32Array = PackedFloat32Array()
## Poids sous-sol aucun / partiel / total (vide = HousePlan.BASEMENT_WEIGHTS).
@export var basement_weights: PackedFloat32Array = PackedFloat32Array()
## Poids 0 / 1 / 2 étages (vide = HousePlan.UPPER_WEIGHTS).
@export var upper_weights: PackedFloat32Array = PackedFloat32Array()

@export_group("État")
## Délabrement de départ (0 neuf .. 1 ruine), tiré dans l'intervalle ; l'histoire l'aggrave.
@export var decay: Vector2 = Vector2(0.3, 0.7)
## Richesse (0 pauvre .. 1 riche), tirée dans l'intervalle.
@export var wealth: Vector2 = Vector2(0.2, 0.6)

@export_group("Matériaux")
@export var exterior: Array[Dictionary] = []
@export var roof: Array[Dictionary] = []
## Revêtements muraux des pièces à vivre (une petite palette commune est tirée par maison).
@export var living_walls: Array[Dictionary] = []
@export var wood_floors: Array[Dictionary] = []
## Murs carrelés (salle de bain, parfois cuisine).
@export var tiled_walls: Array[Dictionary] = []
@export var kitchen_floors: Array[Dictionary] = []
@export var bath_floors: Array[Dictionary] = []
@export var cellar_walls: Array[Dictionary] = []
@export var ceilings: Array[Dictionary] = []
## Nombre de revêtements muraux tirés pour la maison (min, max).
@export var wall_palette_size: Vector2i = Vector2i(3, 5)
