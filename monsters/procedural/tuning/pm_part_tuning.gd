class_name PMPartTuning
extends Resource
## Réglages des pièces de détail (phase 4, parts/pm_part_*.gd) : tailles, nombres, irrégularités.
## Longueurs relatives : « × hr » = rayon du crâne, « × épaisseur » = épaisseur du membre,
## « × échelle » = p.scale. Valeurs dans tuning/pm_part_tuning.tres.

@export_group("Commun")
## Facteur appliqué à la pièce qui incarne le détail signature (plus grande, plus nombreuse).
@export_range(1.0, 3.0) var signature_scale: float = 1.6
## Facteur appliqué quand la pièce incarne un détail secondaire retenu.
@export_range(1.0, 2.0) var secondary_scale: float = 1.15
## Une pièce reste dans les bornes du corps (avant pièces) gonflées de ce multiple de l'échelle.
@export_range(0.1, 3.0) var bounds_margin_scale: float = 1.2

@export_group("Dents")
## Dents par rangée : minimum + p.jaw × supplément.
@export var teeth_min: int = 5
@export var teeth_per_jaw: int = 8
## Longueur d'une dent (× hr) selon p.jaw, et largeur à la base (× hr).
@export var tooth_len_min: float = 0.16
@export var tooth_len_max: float = 0.46
@export var tooth_width: float = 0.07
## Irrégularité de longueur (± part), dents manquantes, cassées, et crocs (2e dent de chaque côté).
@export_range(0.0, 1.0) var tooth_irregularity: float = 0.45
@export_range(0.0, 0.5) var tooth_missing_chance: float = 0.12
@export_range(0.0, 0.5) var tooth_broken_chance: float = 0.1
@export_range(1.0, 3.0) var fang_scale: float = 1.7
## Signature : seconde rangée intérieure (part de la taille) et bourrelet de gencive (× hr).
@export_range(0.2, 1.0) var inner_row_scale: float = 0.6
@export var gum_radius: float = 0.07

@export_group("Mains")
@export var fingers_min: int = 3
@export var fingers_max: int = 5
## Longueur d'un doigt (× longueur de la main) ; doigts interminables (long_fingers) : × ce facteur.
@export var finger_len: float = 0.8
@export var long_fingers_scale: float = 2.6
## Rayon d'un doigt (× épaisseur du membre) et repli par phalange (rad).
@export var finger_radius: float = 0.2
@export var finger_curl: float = 0.32
## Griffe au bout : longueur de base + p.claws × supplément (× échelle).
@export var claw_len_min: float = 0.02
@export var claw_len_claws: float = 0.1

@export_group("Pieds")
@export var toes_min: int = 3
@export var toes_max: int = 4
## Longueur des orteils (× longueur du pied) ; chance de sabot si les griffes sont courtes.
@export var toe_len: float = 0.55
@export_range(0.0, 1.0) var hoof_chance: float = 0.4
@export_range(0.0, 1.0) var hoof_claws_max: float = 0.3

@export_group("Cornes")
## Longueur : minimum + hasard × supplément (× échelle) ; points du tube (anneaux) ; enroulement (rad).
@export var horn_len_min: float = 0.12
@export var horn_len_rand: float = 0.35
@export_range(6, 32) var horn_points: int = 15
@export var horn_curl_min: float = 0.5
@export var horn_curl_max: float = 2.2
## Profondeur des anneaux (part du rayon) et rayon à la base (× longueur).
@export_range(0.0, 0.4) var horn_ring_depth: float = 0.13
@export var horn_base_ratio: float = 0.17

@export_group("Dos")
## Épines de kératine : longueur (minimum + p.spikes × supplément, × échelle), écart (× échelle).
@export var spine_len_min: float = 0.04
@export var spine_len_spikes: float = 0.18
@export var spine_spacing: float = 0.12
## Plaques dorsales : hauteur et écart (× échelle), poids face aux épines (groupe « dos »).
@export var plate_height: float = 0.13
@export var plate_spacing: float = 0.15
@export_range(0.0, 4.0) var plate_weight: float = 0.6

@export_group("Articulations de poupée")
## Rayon de la boule (× épaisseur du membre) et épaisseur du joint (× rayon de la boule).
@export var ball_scale: float = 1.2
@export var seam_ratio: float = 0.09

@export_group("Pédoncules oculaires")
@export var stalk_len_min: float = 0.1
@export var stalk_len_rand: float = 0.25
@export_range(3, 10) var stalk_points: int = 6

@export_group("Haillons")
@export var rag_count_min: int = 7
@export var rag_count_rand: int = 5
@export var rag_len_min: float = 0.2
@export var rag_len_rand: float = 0.4
## Largeur d'une bande (× échelle) ; part des bandes accrochées aux bras.
@export var rag_width: float = 0.07
@export_range(0.0, 1.0) var rag_arm_share: float = 0.3
