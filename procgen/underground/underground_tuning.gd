class_name UndergroundTuning
extends Resource
## Réglages des souterrains (procgen/underground/underground_tuning.tres). Distances en mètres.

@export_group("Réseaux")
## Chance qu'un établissement ait une mine sous lui (tirée par établissement).
@export_range(0.0, 1.0) var settlement_chance: float = 0.5
## Mines isolées, loin des établissements (en plus).
@export_range(0, 6) var wild_networks: int = 1
## Nombre de cases de galerie visé par réseau (plage tirée).
@export var cells_range := Vector2i(36, 70)
## Côté d'une case (= longueur d'un module), en mètres.
@export var cell: float = 6.0
## Écart de hauteur entre deux niveaux (une pente monte d'un niveau sur une case).
@export var level_step: float = 1.5
## Niveaux sous le niveau 0 atteignables par les pentes.
@export_range(0, 4) var max_depth_levels: int = 2
## Relief maximal sous un réseau (le niveau 0 passe sous le terrain le plus bas) : les cases
## plus basses que le départ moins cette valeur sont refusées.
@export var max_relief: float = 6.0
## Distance au bord de la carte (m) en deçà de laquelle aucune case n'est posée.
@export var map_margin: float = 24.0

@export_group("Croissance (densité)")
## Chance de continuer tout droit plutôt que de tourner.
@export_range(0.0, 1.0) var straight_chance: float = 0.62
## Chance d'ouvrir un embranchement en plus à chaque case.
@export_range(0.0, 1.0) var branch_chance: float = 0.18
## Chance qu'une case droite soit une pente (changement de niveau).
@export_range(0.0, 1.0) var slope_chance: float = 0.12
## Chance qu'une case soit une salle.
@export_range(0.0, 1.0) var room_chance: float = 0.07
## Chance de relier deux galeries voisines au même niveau (boucles).
@export_range(0.0, 1.0) var loop_chance: float = 0.25

@export_group("Profondeur")
## Terre minimale au-dessus du plafond (m), sous le terrain ou sous la dalle d'un sous-sol.
@export var cover: float = 1.5
## Profondeur des sous-sols ajoutée sous les lots (le réseau passe dessous).
@export var basement_allowance: float = 2.8

@export_group("Entrées")
## Entrées en surface visées par réseau (au moins une si possible).
@export var entrances_range := Vector2i(2, 3)
## Longueur maximale d'une descente d'entrée (cases de pente + tranchée).
@export var entrance_max_cells: int = 9
## Montée maximale de la dernière case de tranchée (m).
@export var trench_max_rise: float = 1.9
## Distance minimale d'une entrée à une route ou à un lot (m).
@export var entrance_clearance: float = 4.0
## Hauteur des murs de tranchée au-dessus du terrain (m).
@export var trench_curb: float = 0.35
## Hauteur minimale au-dessus de l'eau d'une sortie de tranchée (m).
@export var entrance_above_water: float = 0.6

@export_group("Caves reliées")
## Part des caves (maisons avec sous-sol, alignées sur le réseau) reliées à la mine.
@export_range(0.0, 1.0) var cellar_link_chance: float = 0.45
## Longueur maximale (cases) du passage entre le bas de l'escalier et une galerie.
@export var link_max_cells: int = 6
## Largeur du trou de la trappe et de l'escalier (m).
@export var hatch_width: float = 1.3
## Pente de l'escalier (degrés).
@export var stair_angle_deg: float = 34.0
## Hauteur libre au-dessus de l'escalier sous la dalle (fixe la longueur du trou).
@export var stair_headroom: float = 2.0
## Marge entre la trappe et les murs de la pièce (m), et palier devant la trappe.
@export var hatch_wall_margin: float = 0.6
@export var hatch_landing: float = 0.9
