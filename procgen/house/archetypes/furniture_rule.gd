class_name FurnitureRule
extends Resource
## Une ligne de mobilier d'un RoomArchetype : quel modèle, avec quelle chance, combien, comment
## le poser (PlacementRule), et des meubles enfants posés par rapport à lui (table devant le
## canapé, chaises autour de la table, caisses empilées).

## Nom pour le débogage.
@export var id: StringName
## Modèles : clé de FurnitureModels.LEGACY ou id d'une entrée du catalogue. Tirage selon
## model_weights (vide = uniforme). Vide : tirage dans le catalogue (catalog_category).
@export var models: PackedStringArray = PackedStringArray()
@export var model_weights: PackedFloat32Array = PackedFloat32Array()
## Tirage dans le catalogue (si models est vide) : catégorie, et étiquettes dont au moins une
## doit convenir en plus de la pièce (« room: » de l'archétype) ; anti-répétition par maison.
@export var catalog_category: StringName = &""
@export var catalog_tags: PackedStringArray = PackedStringArray()
## Chance que la ligne soit tentée (multipliée par l'histoire, « furniture_keep », sauf essential).
@export_range(0.0, 1.0) var chance: float = 1.0
@export var essential: bool = false
## Nombre d'exemplaires (min, max).
@export var count: Vector2i = Vector2i(1, 1)
@export var placement: PlacementRule
## Placement de remplacement tiré avec la chance alt_chance (au lieu de placement).
@export var alt_placement: PlacementRule
@export_range(0.0, 1.0) var alt_chance: float = 0.0
## Si le placement échoue : ce placement-ci.
@export var fallback: PlacementRule
## Chance d'être renversé (LyingRule, multipliée par l'histoire, « topple »).
@export_range(0.0, 1.0) var topple_chance: float = 0.0
## Meubles posés par rapport à chaque exemplaire (référence = cet exemplaire).
@export var children: Array[FurnitureRule] = []
## Enfants en chaîne : la référence de chaque enfant est l'enfant précédent (pile).
@export var chain: bool = false
