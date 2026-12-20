class_name UndergroundEntranceType
extends Resource
## Archétype d'entrée de mine depuis la surface (un .tres dans entrances/ + une ligne dans
## UndergroundEntranceTypes.LIST). Les caves reliées (trappe + escalier) sont à part
## (UndergroundLinks). Posé par UndergroundEntrances, construit par UndergroundBuilder.

enum Kind {
	## Galerie qui débouche à flanc de terrain : montée couverte, puis une seule case de
	## tranchée plate au niveau du terrain (déblai devant la bouche, aplani).
	PORTAL,
	## Puits vertical depuis un bout de galerie, échelle jusqu'à un orifice propre en surface.
	SHAFT,
}

@export var id: StringName
@export var display_name: String = ""
@export var kind: Kind = Kind.PORTAL
## Poids du tirage entre les archétypes possibles à un même endroit.
@export var weight: float = 1.0

@export_group("Galerie en paroi")
## Terrain devant la bouche : au plus max_cut m au-dessus du sol de la galerie (déblai, aplani),
## au plus max_fill m en dessous (remblai).
@export var max_cut: float = 1.6
@export var max_fill: float = 0.5
## Déblai permis quand le réseau n'a sinon aucune entrée praticable à pied (m).
@export var deep_cut: float = 5.0
## Terre ajoutée au-dessus de la descente dans ce même cas (talus, m).
@export var max_mound: float = 3.0
## Rayon du parvis aplani devant la bouche et largeur du raccord au terrain (m).
@export var forecourt_radius: float = 3.0
@export var forecourt_blend: float = 4.0

@export_group("Puits")
## Demi-côté du puits (m) et hauteur de la margelle de terre au-dessus du terrain (m).
@export var shaft_half: float = 0.85
@export var collar: float = 0.3
## Profondeur maximale du sol de la galerie sous le terrain (m).
@export var max_depth: float = 10.0
