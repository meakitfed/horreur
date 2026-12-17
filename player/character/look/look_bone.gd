class_name LookBone
extends Resource
## Part d'un os dans le regard : quelle fraction de l'angle il prend, jusqu'où, et à quelle vitesse.

@export var bone: String = ""
## Fraction du lacet / du tangage demandé (le surplus au-delà des limites passe aux os suivants).
@export_range(0.0, 1.0) var yaw_share: float = 0.0
@export_range(0.0, 1.0) var pitch_share: float = 0.0
## Limites anatomiques (degrés, par rapport à l'os parent).
@export var yaw_max: float = 10.0
@export var up_max: float = 10.0
@export var down_max: float = 10.0
## Temps de réponse du ressort (s) : plus court = part plus tôt.
@export var smooth: float = 0.2
## Fait partie du dos : son tangage est réduit accroupi et en l'air (LookProfile).
@export var spine: bool = true
