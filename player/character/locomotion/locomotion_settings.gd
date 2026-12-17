class_name LocomotionSettings
extends Resource
## Réglages de la locomotion (locomotion_default.tres). Longueurs en m, temps en s, angles en degrés.

@export var states: Array[LocoState] = []

@export_group("Allure")
## Raideur du lissage de la vitesse affichée (1/s).
@export var velocity_stiffness: float = 16.0
@export var start_speed: float = 0.25
@export var stop_speed: float = 0.12
## Part de la vitesse de marche à partir de laquelle la foulée est entière (en dessous : petits pas).
@export_range(0.1, 1.0) var full_stride_at: float = 0.6
@export var max_cadence: float = 2.4

@export_group("Appui des pieds")
## Écart toléré entre le pied posé et l'animation, en marche, avant que le pied ne soit entraîné.
@export var drag_limit: float = 0.28
@export var drag_yaw: float = 50.0
## À l'arrêt, un pied fait un petit pas au-delà de cet écart (distance, lacet).
@export var step_distance: float = 0.07
@export var step_yaw: float = 26.0
@export var step_time: float = 0.3
@export var step_time_fast: float = 0.2
## Vitesse de rotation (degrés/s) du corps qui donne le pas le plus rapide.
@export var step_fast_turn: float = 300.0
@export var step_height: float = 0.075
@export var settle_rate: float = 18.0

@export_group("Terrain")
@export_flags_3d_physics var ground_mask: int = 1
@export var ray_up: float = 0.55
@export var ray_down: float = 0.75
## Le pied en vol sonde aussi le sol là où il sera dans ce temps (s).
@export var look_ahead: float = 0.3
@export var foot_stiffness: float = 90.0
@export var pelvis_stiffness: float = 15.0
## Retour du bassin après une jambe trop tendue (1/s).
@export var reach_stiffness: float = 14.0
@export var pelvis_down: float = 0.45
@export var pelvis_up: float = 0.14
## Pente (degrés) au-delà de laquelle le pied ne s'incline plus.
@export var max_slope: float = 40.0

@export_group("Économie")
## Rayons à chaque image en deçà de near, une image sur far_every jusqu'à far, aucun au-delà.
@export var near_distance: float = 12.0
@export var far_distance: float = 28.0
@export var far_every: int = 6
## Hors champ au-delà de cette distance : ni rayon ni IK.
@export var unseen_distance: float = 8.0

@export_group("Élan du corps")
## Inclinaison par m/s² d'accélération, et maximum.
@export var lean_per_accel: float = 0.75
@export var lean_max: float = 7.0
@export var lean_stiffness: float = 9.0
## Buste penché vers l'avant à pleine course.
@export var run_lean: float = 3.0
## Flexion à la réception : mètres par m/s de chute, maximum, raideur du retour.
@export var land_dip: float = 0.042
@export var land_dip_max: float = 0.36
@export var land_stiffness: float = 9.5
## Vitesses de chute (m/s) entre lesquelles le clip de réception prend de 0 à toute sa place.
@export var land_soft: float = 3.0
@export var land_hard: float = 9.0
@export var land_time := Vector2(0.3, 0.8)

@export_group("Vie au repos")
## Respiration : amplitude du torse (degrés) et rythme (par s), au calme et essoufflé.
@export var breath_angle := Vector2(0.7, 2.6)
@export var breath_rate := Vector2(0.24, 0.62)
## Essoufflement local déduit des courses : temps pour s'essouffler et pour récupérer.
@export var exert_time: float = 9.0
@export var recover_time: float = 14.0
## Report de poids d'un pied sur l'autre : distance, roulis (degrés), période.
@export var sway: float = 0.018
@export var sway_roll: float = 1.4
@export var sway_period: float = 7.0
