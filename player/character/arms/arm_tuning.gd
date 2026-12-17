class_name ArmTuning
extends Resource
## Réglages des bras (ArmRig), communs au corps et à la vue subjective : arms/tuning.tres.

@export_group("Mélanges")
## Durée (s) du fondu quand la main change de but (objet changé, action lancée ou interrompue).
@export var blend_time: float = 0.22
## Vitesse (1/s) d'arrivée du coude, de l'épaule et du buste à leur place.
@export var settle_rate: float = 14.0
@export var finger_rate: float = 18.0
@export_group("Bras")
## Direction du coude, repère du corps (x vers l'extérieur, y haut, -z avant).
@export var elbow_hint := Vector3(0.4, -1.0, 0.3)
## Au-delà de cette part de la longueur du bras, l'extension s'amortit (jamais tendu net).
@export_range(0.8, 1.0) var soft_reach: float = 0.96
## Rotation maximale de l'épaule vers la cible (degrés), de shoulder_from à shoulder_to longueurs.
@export var shoulder_max: float = 24.0
@export var shoulder_from: float = 0.85
@export var shoulder_to: float = 1.35
## Angle maximal entre l'avant-bras et la main (degrés).
@export var wrist_max: float = 72.0
## Part du roulis de la main prise par l'avant-bras.
@export_range(0.0, 1.0) var forearm_twist: float = 0.5
@export_group("Balancement")
## Retard des mains sur le regard : mètres et radians par rad/s, et maximum.
@export var sway_offset: float = 0.006
@export var sway_max: float = 0.03
@export var sway_turn: float = 0.02
@export var sway_turn_max: float = 0.12
## Ressort (1/s) du retour.
@export var sway_stiffness: float = 11.0
## Amplitude (m) des pas en marchant, en courant ; part gardée accroupi et sur le corps.
@export var bob_walk: float = 0.012
@export var bob_run: float = 0.022
@export var bob_crouch: float = 0.6
@export var body_share: float = 0.35
@export var run_speed: float = 4.2
@export_group("Repères")
## Bouche : depuis l'os de la tête (repère du squelette, +z avant), et depuis la caméra.
@export var mouth_body := Vector3(0.0, 0.025, 0.115)
@export var mouth_view := Vector3(0.0, -0.135, -0.15)
## Lampe accrochée à la poitrine quand les deux mains sont prises (repère de l'os Chest).
## Vue subjective : part de la longueur du bras au-delà de laquelle le modèle avance vers la cible.
@export var view_reach: float = 0.85
@export var chest_clip := Vector3(-0.075, 0.06, 0.13)
