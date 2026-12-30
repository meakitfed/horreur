class_name CompanionCareTuning
extends Resource
## Réglages des interactions d'une espèce (CompanionDef.interactions). Ressource partagée : aucun état.

@export_group("Gestes")
## Distance maximale (m) acceptée par l'hôte entre le joueur et le compagnon.
@export var reach: float = 3.5
## Délai minimal (s) entre deux gestes d'un même joueur, et rythme des caresses quand E reste enfoncé.
@export var cooldown: float = 0.7
@export var hold_interval: float = 1.5
## Zone à viser (m) et hauteur de son centre.
@export var touch_size := Vector3(0.5, 0.75, 1.15)
@export var touch_height: float = 0.38
## Hauteur (m) de la main au-dessus de l'os de la tête.
@export var pet_height: float = 0.1

@export_group("Humeur (seuils des besoins, 0..1)")
## Peur à partir de laquelle on le calme au lieu de le caresser.
@export var afraid_above: float = 0.6
@export var hungry_above: float = 0.7
@export var tired_below: float = 0.2
## Sous cette faim, il refuse ce qu'on lui tend.
@export var full_below: float = 0.04

@export_group("Caresse forcée")
## Un second geste malgré le grognement, dans ce délai (s) : il claque des dents.
@export var warning_time: float = 25.0
## Part de l'effet du soin « forced_pet » quand il ne fait que grogner.
@export_range(0, 1) var warning_scale: float = 0.4
@export var snap_damage: float = 6.0
## Ce n'est qu'un avertissement : il ne fait jamais descendre les PV sous ce seuil.
@export var snap_min_health: float = 5.0

@export_group("Soin")
## Santé rendue par un bandage quand il n'est que blessé.
@export var bandage_health: float = 45.0

@export_group("Présence et nourriture au sol")
## Joueur accroupi et immobile à moins de crouch_range (m) : un soin toutes les crouch_interval s.
@export var crouch_range: float = 4.5
@export var crouch_interval: float = 6.0
@export var crouch_speed: float = 0.25
## Écart de hauteur (m) au-delà duquel un aliment lâché ne l'intéresse pas (portée : CompanionTuning.food_range).
@export var food_height: float = 1.8
@export var scan_interval: float = 0.5

@export_group("Coups")
## Part des dégâts d'une arme subie.
@export var weapon_damage: float = 1.0
@export var hit_height: float = 0.4
@export var hit_radius: float = 0.38

@export_group("Balle en gueule")
## Os qui la porte, et sa place dans le repère de cet os (m).
@export var mouth_bone: StringName = &""
@export var mouth_offset := Vector3.ZERO
