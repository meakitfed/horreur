class_name MonsterLocomotion
extends Node
## Corps animé d'un monstre, vu du cerveau : les états et la séquence d'attaque ne font que
## régler les cibles publiques ci-dessous. Cette classe de base ne bouge rien (corps immobile,
## yeux à `eye_offset`) : chaque monstre la dérive pour animer son modèle
## (voir monsters/grand_maigre/grand_maigre_locomotion.gd).

## Un appui touche le sol (déclenche un son de pas).
signal foot_planted(world_position: Vector3, is_hand: bool, strength: float)

enum Look { WANDER, SCAN, LOCK }

## Yeux par défaut, dans le repère du corps (utilisé si la classe dérivée ne surcharge pas get_eye_position).
@export var eye_offset: Vector3 = Vector3(0.0, 1.3, 0.0)

@export_group("Cibles réglées par le cerveau")
## 0 = posture normale, 1 = ramassé au ras du sol.
@export_range(0.0, 1.0) var crouch_target: float = 0.0
## 0 = posture de marche, 1 = dressé, bras ballants.
@export_range(0.0, 1.0) var rear_target: float = 0.0
## 0 = tête pendante, 1 = tête dressée, aux aguets.
@export_range(0.0, 1.0) var alert_target: float = 0.0
## 0 = rôde, 1 = posture de charge (bas, allongé).
@export_range(0.0, 1.0) var gallop_target: float = 0.0
@export_range(0.0, 1.5) var jaw_target: float = 0.1
@export_range(0.0, 1.0) var tremble: float = 0.3
var look_mode: Look = Look.WANDER
var look_target: Vector3 = Vector3.ZERO
var has_look_target: bool = false
## Attaque : la tête se projette vers ce point (monde).
var lunge_target: Vector3 = Vector3.ZERO
var lunge_amount: float = 0.0
## Attaque : les mains se referment autour de ce point (monde).
var grab_target: Vector3 = Vector3.ZERO
var grab_amount: float = 0.0

var _body: CharacterBody3D
var _excluded: Array[RID] = []


func _ready() -> void:
	_body = get_parent() as CharacterBody3D


## Replace les appuis sous le corps (après une téléportation par exemple).
func snap_feet() -> void:
	pass


## Spasme nerveux (0..1).
func twitch(_strength: float = 1.0) -> void:
	pass


## Lueur des yeux (reflet dans la lampe).
func set_eye_glow(_value: float) -> void:
	pass


## Position monde des yeux (pour la perception et la caméra d'attaque).
func get_eye_position() -> Vector3:
	return _body.global_transform * eye_offset


## Direction monde du regard.
func get_look_direction() -> Vector3:
	return -_body.global_transform.basis.z


## Exclut des corps des raycasts d'appui (le joueur, pour ne pas lui marcher sur la tête).
func exclude_from_ground(rid: RID) -> void:
	if not _excluded.has(rid):
		_excluded.append(rid)
