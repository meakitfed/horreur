class_name ObedienceTuning
extends Resource
## Poids de l'obéissance : chaque terme s'ajoute à l'obéissance de base du palier (0..1).

@export_group("Ce qui aide")
@export var master_bonus: float = 0.12
@export var named_bonus: float = 0.08
## Écart entre confiance 0 et confiance 100, centré sur 50.
@export var trust_weight: float = 0.25
## Écart entre un trait `obedience` de 0 et de 1, centré sur 0,5.
@export var trait_weight: float = 0.3
## Ordre parfaitement appris.
@export var learned_bonus: float = 0.3

@export_group("Ce qui gêne")
@export var difficulty_penalty: float = 0.45
## Au-delà de ce seuil (0..1), le besoin gêne, jusqu'à sa pénalité entière à 1.
@export var hunger_threshold: float = 0.6
@export var hunger_penalty: float = 0.35
@export var fear_threshold: float = 0.3
@export var fear_penalty: float = 0.5
## Fatigue (1 − énergie).
@export var tired_threshold: float = 0.75
@export var tired_penalty: float = 0.2
## La distance gêne entre ces deux valeurs (m).
@export var near_distance: float = 8.0
@export var far_distance: float = 40.0
@export var distance_penalty: float = 0.25
@export var annoyance_penalty: float = 0.4

@export_group("Bornes")
## Part de la probabilité gardée par un ordre très mal compris.
@export_range(0, 1) var min_confidence_factor: float = 0.5
@export_range(0, 1) var max_probability: float = 0.97

@export_group("Apprentissage")
## Secondes après un ordre réussi où félicitations et gronderies portent sur lui.
@export var feedback_window: float = 12.0
## Part de ce qui reste à apprendre, gagnée en obéissant, puis si on le félicite.
@export_range(0, 1) var practice_gain: float = 0.02
@export_range(0, 1) var praise_gain: float = 0.15
## Part de l'acquis perdue si on le gronde d'avoir obéi.
@export_range(0, 1) var scold_loss: float = 0.25

@export_group("Agacement")
## Le même ordre redit avant ce délai (s) l'agace.
@export var repeat_window: float = 8.0
@export_range(0, 1) var repeat_annoyance: float = 0.3
## Agacement perdu par seconde.
@export var annoyance_recovery: float = 0.025
