class_name PMDetailBudget
extends Resource
## Réglages du budget de détails (phase 2) : 1 détail signature + au plus max_secondary secondaires.
## Valeurs dans tuning/pm_detail_budget.tres ; la logique est dans genome/pm_details.gd (PMDetails).

## Nombre maximal de détails secondaires gardés en plus de la signature.
@export var max_secondary: int = 2
## Chance qu'un détail « pièce seule » (PMDetails.PART_ONLY) soit retenu comme secondaire.
@export var part_only_chance: float = 0.5
## Valeur imposée au détail signature s'il est absent après le tirage des gènes
## (horns, growths, tentacles, body_mouths, eyes, extra_heads : comptes ; spikes : 0..1 ;
## tail : longueur en multiple de l'échelle).
@export var signature_minimum: Dictionary[StringName, float] = {}
## Nombre d'yeux à partir duquel « eyes » compte comme un détail.
@export var many_eyes_from: int = 3
## Facteur de taille des yeux quand la signature en impose beaucoup.
@export var many_eyes_size_factor: float = 0.65
## Nombre d'yeux gardés quand « eyes » est hors budget.
@export var plain_eye_count: int = 2
## Cou minimal (multiple de l'échelle) quand la signature impose plusieurs têtes.
@export var hydra_neck_min: float = 0.25
