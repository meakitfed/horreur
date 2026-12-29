class_name CompanionTuning
extends Resource
## Réglages d'une espèce de compagnon : corps (déplacement, animation, pose, voix) puis valeurs lues par le
## cerveau et le réseau. Ressource partagée : aucun état ici.

@export_group("Allures")
## Vitesse demandée par allure (m/s) : &"walk", &"trot", &"run", &"crawl".
@export var paces: Dictionary[StringName, float] = {}
## Vitesse (m/s) où le pied posé ne glisse pas, par animation d'allure lue à sa vitesse normale.
@export var reference_speeds: Dictionary[StringName, float] = {}
## Passages marche -> trot et trot -> galop (m/s) ; hystérésis : part du seuil à redescendre.
@export var trot_from: float = 1.35
@export var run_from: float = 3.4
@export_range(0.0, 0.5) var gait_hysteresis: float = 0.14
@export var playback_min: float = 0.5
@export var playback_max: float = 2.0
## Blessé : vitesse maximale (m/s).
@export var limp_speed: float = 0.75

@export_group("Déplacement")
@export var acceleration: float = 5.0
@export var braking: float = 7.0
## Rotation maximale (rad/s) à l'arrêt et au galop, et accélération de rotation (rad/s²).
@export var turn_slow: float = 4.5
@export var turn_fast: float = 2.8
@export var turn_acceleration: float = 26.0
## Écart de cap (degrés) sans ralentir, puis où il ne fait presque plus que tourner.
@export var turn_free_angle: float = 14.0
@export var turn_stop_angle: float = 85.0
## Écart (degrés) permis entre le corps et sa trajectoire.
@export var crab_angle: float = 22.0
## Une cible qui bouge de moins que ça (m) ne relance pas de recherche de chemin.
@export var repath_distance: float = 0.3
## Bloqué : moins de stuck_distance m parcourus en stuck_time s alors qu'il veut avancer.
@export var stuck_distance: float = 0.3
@export var stuck_time: float = 1.6
## Il s'écarte des joueurs plus proches que ça (m), à cette vitesse (m/s).
@export var push_radius: float = 0.5
@export var push_speed: float = 0.9
## Porte : portée (m) du regard devant lui, angle (degrés) à partir duquel elle le laisse passer.
@export var door_reach: float = 0.95
@export var door_open_angle: float = 45.0

@export_group("Animations")
## Identifiant du jeu -> nom du clip du modèle.
@export var clips: Dictionary[StringName, StringName] = {}
## Hauteur de l'attitude : 0 debout (par défaut), 1 assis, 2 couché, 3 étendu sur le flanc ou le dos.
@export var levels: Dictionary[StringName, int] = {}
## Fondu (s) entre deux animations de même hauteur, puis en plus par hauteur descendue ou remontée.
@export var fade: float = 0.25
@export var fade_down: float = 0.3
@export var fade_up: float = 0.4
## Fondu d'entrée (s) propre à certaines animations (vives).
@export var fades: Dictionary[StringName, float] = {}
## Gestes pendant lesquels il continue d'avancer.
@export var mobile_gestures: Array[StringName] = []
## Petits gestes sans clip, faits par le modificateur de pose : durée (s).
@export var micro_gestures: Dictionary[StringName, float] = {}
## Animations où la tête est occupée : pas de regard.
@export var no_look: Array[StringName] = []
## Animations qui expriment déjà l'humeur : queue et oreilles à peine modifiées.
@export var expressive: Array[StringName] = []
## Animations qui ouvrent elles-mêmes la gueule.
@export var own_mouth: Array[StringName] = []

@export_group("Pose")
## Os du regard (de la poitrine à la tête) et part de la rotation prise par chacun (somme 1).
@export var look_bones: Array[StringName] = []
@export var look_shares := PackedFloat32Array()
## Regard, par rapport au corps : lacet maximal, tangage le plus bas et le plus haut (degrés).
@export var look_yaw_max: float = 80.0
@export var look_pitch_min: float = -45.0
@export var look_pitch_max: float = 50.0
@export var look_halflife: float = 0.13
@export var tail_bones: Array[StringName] = []
@export var tail_shares := PackedFloat32Array()
## Humeur de la queue -> (relevée en degrés, amplitude du balancement en degrés, balancements par seconde).
@export var tail_moods: Dictionary[StringName, Vector3] = {}
@export var tail_halflife: float = 0.18
@export var ear_bones: Array[StringName] = []
## Rotation des oreilles (degrés) : couchées en arrière (ears = -1), pointées en avant (ears = 1).
@export var ear_back: float = 36.0
@export var ear_forward: float = 10.0
@export var root_bone: StringName = &"bassin"
@export var chest_bone: StringName = &"poitrine"
@export var jaw_bone: StringName = &"machoire"
@export var jaw_open: float = 24.0
## Pente : inclinaison maximale (degrés) et demi-distance entre appuis avant et arrière (m).
@export var slope_max: float = 32.0
@export var stance: float = 0.28
## Au-delà de cette distance de la caméra (m), pas de modificateur de pose.
@export var pose_distance: float = 32.0

@export_group("Souffle")
## Essoufflement 0..1 gagné par seconde de galop, perdu par seconde de repos ; il halète au-dessus du seuil.
@export var exertion_gain: float = 0.16
@export var exertion_loss: float = 0.055
@export_range(0.0, 1.0) var pant_threshold: float = 0.3
## Respirations par seconde au repos et essoufflé, et amplitude (degrés) à la poitrine.
@export var breath_rate: float = 0.35
@export var pant_rate: float = 3.2
@export var breath_degrees: float = 0.9

@export_group("Voix")
@export var bus: StringName = &"SFX"
## &"bark", &"growl", &"snarl", &"whine", &"howl", &"yelp", &"pant".
@export var sounds: Dictionary[StringName, CompanionSound] = {}
@export var pant_sound: StringName = &"pant"
## Un même son redemandé plus tôt que ça (s) ne refait pas de bruit pour les monstres.
@export var noise_interval: float = 0.4

@export_group("Sens (cerveau)")
## Il sent un monstre jusqu'à cette distance (m), sans ligne de vue.
@export var scent_range: float = 34.0
@export var sight_range: float = 24.0
## Distances (m) d'alerte, de grognement, de danger immédiat.
@export var alert_range: float = 30.0
@export var growl_range: float = 20.0
@export var danger_range: float = 9.0

@export_group("Santé (cerveau)")
@export var health: float = 100.0
## Temps (s) pour le soigner quand il gît, puis durée (s) où il boite.
@export var downed_time: float = 180.0
@export var limp_time: float = 120.0
@export var heal_per_minute: float = 10.0

@export_group("Sacrifice (cerveau)")
@export var sacrifice_range: float = 14.0
@export var sacrifice_contact: float = 1.4
@export var sacrifice_stun: float = 3.0

@export_group("Suivi et réseau")
## Perdu : plus loin que ça (m) de son maître et hors de vue de tous, il le rejoint.
@export var lost_distance: float = 45.0
@export var snapshot_rate: float = 10.0


## Clip du modèle pour un identifiant du jeu (un nom de clip est accepté tel quel).
func clip(id: StringName) -> StringName:
	return clips.get(id, id)


## Hauteur de l'attitude (0 debout … 3 étendu).
func level(id: StringName) -> int:
	return levels.get(id, 0)
