class_name LookProfile
extends Resource
## Réglages du regard d'un personnage (look_default.tres). Angles en degrés, temps en secondes.

## Du bassin à la tête ; le dernier os (la tête) comble ce que les autres n'ont pas encore fait.
@export var bones: Array[LookBone] = []
## Part du tangage gardée par le dos accroupi (déjà penché) et en l'air.
@export_range(0.0, 1.0) var crouch_spine: float = 0.4
@export_range(0.0, 1.0) var air_spine: float = 0.5
## Vitesse maximale visée par un os (degrés/s).
@export var bone_max_speed: float = 500.0

@export_group("Stabilisation")
## Part des mouvements de tête du clip d'animation effacée pour garder la tête sur le regard.
@export_range(0.0, 1.0) var stabilize: float = 0.85
## Correction maximale (une pose extrême garde son allure).
@export var stabilize_max: float = 50.0

@export_group("Corps")
## Écart regard/corps au-delà duquel les pieds suivent, à l'arrêt.
@export var turn_threshold: float = 55.0
## Écart jugé inconfortable : les pieds se replacent après settle_delay sans bouger.
@export var settle_angle: float = 25.0
@export var settle_delay: float = 1.6
## Écart sous lequel la rotation sur place est finie.
@export var turn_done: float = 1.5
@export var turn_smooth: float = 0.22
@export var move_smooth: float = 0.12
@export var turn_max_speed: float = 480.0
## Vitesse horizontale (m/s) à partir de laquelle le corps suit le regard en continu.
@export var move_speed: float = 0.3

@export_group("Yeux")
@export var eye_yaw_max: float = 25.0
@export var eye_up_max: float = 10.0
@export var eye_down_max: float = 20.0
@export var blink_interval := Vector2(2.2, 6.5)
@export var blink_time: float = 0.16
## Vitesse du regard (degrés/s) qui peut déclencher un clignement.
@export var blink_turn_speed: float = 260.0
@export var micro_interval := Vector2(0.5, 1.8)
@export var micro_angle: float = 0.7
@export var glance_smooth: float = 0.035

@export_group("Attention")
@export var sources: Array[LookSource] = []
## Écart maximal entre le centre du regard et l'élément regardé du coin de l'œil.
@export var glance_max: float = 9.0
@export var glance_time := Vector2(0.5, 1.2)
@export var glance_rest := Vector2(1.0, 3.0)
## Au-delà de cette vitesse du regard, pas de coup d'œil.
@export var glance_calm_speed: float = 40.0

@export_group("Parole")
## Hochement de tête à pleine voix (les yeux le compensent).
@export var speech_nod: float = 2.0
@export var speech_smooth: float = 0.12
