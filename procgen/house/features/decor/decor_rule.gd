class_name DecorRule
extends Resource
## Une ligne de décor d'un RoomDecor ou d'un DecorStory : quels petits objets (catégories du
## catalogue ou maillages procéduraux), combien, avec quelle chance, et comment les poser
## (PlacementRule de core/rules/placement ou de features/decor/rules).
## Les objets enfants (children) sont posés par rapport à chaque exemplaire (référence = anchor).

## Nom pour le débogage et les statistiques.
@export var id: StringName
## Couche : clé du multiplicateur de l'histoire de la pièce (DecorStory.multipliers) :
## surface, floor, wall...
@export var layer: StringName = &"surface"
## Catégories du catalogue (au moins une), tirées avec l'anti-répétition.
@export var categories: PackedStringArray = PackedStringArray()
## Maillages procéduraux (DecorMeshes.KINDS : @book, @paper, @cloth, @jar, @flask, @candle,
## @debris, @drawer...) ou ids précis du catalogue. Tirés avec categories, à poids égal par entrée.
@export var models: PackedStringArray = PackedStringArray()
## Pose demandée au catalogue (« place: ») : surface, floor, wall.
@export var place: StringName = &"surface"
## Étiquettes : au moins une (en plus de la pièce), aucune.
@export var tags_any: PackedStringArray = PackedStringArray()
@export var tags_none: PackedStringArray = PackedStringArray()
## Vrai : ignorer la pièce du catalogue (« room: »).
@export var any_room: bool = false
@export_range(0.0, 1.0) var chance: float = 1.0
@export var count: Vector2i = Vector2i(1, 1)
@export var placement: PlacementRule
## Si placement ne trouve rien.
@export var fallback: PlacementRule
## Chance d'être couché ou renversé (multipliée par « topple » de l'histoire et de la pièce).
@export_range(0.0, 1.0) var lying_chance: float = 0.0
## Taille minimale (plus grande dimension, m) pour une collision, si le catalogue en suggère une.
@export var solid_min: float = 0.45
@export var children: Array[DecorRule] = []
## Enfants en chaîne : la référence de chaque enfant est l'enfant précédent.
@export var chain: bool = false
