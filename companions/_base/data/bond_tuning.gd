class_name BondTuning
extends Resource
## Réglages de la relation : ce qui la fait monter, l'oubli, et le choix du maître.

@export_group("Départ")
@export_range(-100, 100) var start_affection: float = 0.0
@export_range(0, 100) var start_trust: float = 0.0

@export_group("Présence")
## Familiarité gagnée par minute tout près de lui.
@export var familiarity_per_minute: float = 5.0
## En deçà (m), le gain est entier ; il décroît ensuite jusqu'à far_distance, où il est nul.
@export var near_distance: float = 4.0
## Au-delà (m), le joueur est considéré absent.
@export var far_distance: float = 14.0
## Soin appliqué à qui reste à moins de near_distance (vide : aucun), et toutes les combien de secondes.
@export var presence_care: StringName = &"presence"
@export var presence_interval: float = 15.0

@export_group("Plafond d'affection")
## L'affection gagnée ne dépasse pas affection_cap_base + familiarité × affection_cap_per_familiarity.
@export var affection_cap_base: float = 15.0
@export var affection_cap_per_familiarity: float = 1.0

@export_group("Oubli")
## Absence (s) avant que l'oubli commence.
@export var forget_delay: float = 60.0
## Demi-vies, en minutes.
@export var affection_half_life: float = 8.0
@export var trust_half_life: float = 10.0
@export var familiarity_half_life: float = 180.0
## Rancune : une affection négative revient vers 0.
@export var grudge_half_life: float = 15.0
## Soins récents : s'effacent toujours, même en présence du joueur.
@export var care_half_life: float = 5.0
## Part de l'affection et de la confiance atteintes qui reste acquise.
@export_range(0, 1) var floor_ratio: float = 0.4

@export_group("Paliers")
## Un palier acquis n'est perdu que si une valeur passe sous son seuil de cette marge.
@export var level_hysteresis: float = 4.0

@export_group("Score d'attachement")
@export var affection_weight: float = 0.4
@export var trust_weight: float = 0.2
@export var familiarity_weight: float = 0.1
@export var care_weight: float = 0.3

@export_group("Maître")
## Palier et score requis pour devenir maître.
@export var master_level: StringName = &"ami"
@export var master_score: float = 40.0
## Durée (s) pendant laquelle un premier maître doit tenir ces conditions.
@export var master_gain_time: float = 10.0
## Sous ce score, il n'a plus de maître.
@export var master_lose_score: float = 25.0
## Avance de score et durée (s) nécessaires pour détrôner le maître.
@export var master_margin: float = 8.0
@export var master_switch_time: float = 75.0

@export_group("Deuil")
## Durée (s) pendant laquelle il pleure un maître mort ou parti, sans en prendre un autre.
@export var mourning_time: float = 90.0
## Conditions, plus douces, pour adopter ensuite un nouveau maître.
@export var heir_level: StringName = &"connu"
@export var heir_score: float = 20.0


## Affection maximale que des soins peuvent donner à cette familiarité.
func affection_cap(familiarity: float) -> float:
	return minf(affection_cap_base + familiarity * affection_cap_per_familiarity, 100.0)


## Part (0..1) du gain de familiarité à cette distance.
func nearness(distance: float) -> float:
	if distance <= near_distance:
		return 1.0
	return clampf(inverse_lerp(far_distance, near_distance, distance), 0.0, 1.0)
