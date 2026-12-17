class_name ArmHoldModifier
extends SkeletonModifier3D
## Pose un bras par-dessus l'animation (après elle) : tenir la lampe torche pointée vers le
## regard, ou tendre la main (pousser une porte, appuyer sur un interrupteur).
## Chaque segment (bras, avant-bras, main) est tourné au plus court pour pointer dans une
## direction voulue (espace du squelette, avant = +Z des modèles Quaternius). L'influence
## (SkeletonModifier3D) mélange cette pose avec l'animation : 0 = animation seule.

## Côté du bras (« R » : droit, la lampe ; « L » : gauche, les gestes en vue subjective).
@export var side: String = "R"
## Tangage du regard (radians, positif vers le haut).
var pitch: float = 0.0
## Lacet du regard par rapport au corps (CharacterLook.body_yaw_offset).
var yaw: float = 0.0
## 0 : bras replié qui tient la lampe ; 1 : bras tendu vers l'avant.
var reach: float = 0.0
## Part « vers le bas » du bras qui tient la lampe (plus petite : lampe plus haute, vue subjective).
@export var hold_down: float = 0.85
## Hauteur visée par le bras tendu (-1 bas .. 1 haut), ajoutée au tangage.
var reach_lift: float = 0.0

var _chain: Array[int] = []
var _tips: Array[int] = []


func _ready() -> void:
	_resolve()


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_resolve()


func _resolve() -> void:
	var sk: Skeleton3D = get_skeleton()
	_chain.clear()
	_tips.clear()
	if sk == null:
		return
	for pair: Array in [["UpperArm.", "LowerArm."], ["LowerArm.", "Wrist."], ["Wrist.", "Middle1."]]:
		var b: int = sk.find_bone(pair[0] + side)
		var t: int = sk.find_bone(pair[1] + side)
		if b >= 0 and t >= 0:
			_chain.append(b)
			_tips.append(t)


func _process_modification_with_delta(_delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or _chain.size() < 3:
		return
	var out: float = -1.0 if side == "R" else 1.0  # Vers l'extérieur du corps (x du modèle).
	var p: float = pitch + reach * reach_lift * 0.6
	var aim: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0.0, sin(p), cos(p))
	var down := Vector3.DOWN
	var inward := Vector3(-out, 0.0, 0.0)
	# Bras : vers le bas et l'avant (replié) ou dans l'axe du regard (tendu).
	var upper: Vector3 = (down * hold_down + aim * 0.55 + Vector3(out, 0.0, 0.0) * 0.12).normalized().lerp(
			(aim * 1.0 + down * 0.25).normalized(), reach).normalized()
	# Avant-bras : vers le regard, un peu vers l'intérieur (lampe devant la poitrine).
	var fore: Vector3 = (aim + inward * 0.35 * (1.0 - reach)).normalized()
	var hand: Vector3 = aim
	var dirs: Array[Vector3] = [upper, fore, hand]
	for i: int in _chain.size():
		_point(sk, _chain[i], _tips[i], dirs[i])


## Tourne l'os b pour que sa direction (vers l'os tip) soit want (espace du squelette).
static func _point(sk: Skeleton3D, b: int, tip: int, want: Vector3) -> void:
	var g: Transform3D = sk.get_bone_global_pose(b)
	var cur: Vector3 = sk.get_bone_global_pose(tip).origin - g.origin
	if cur.length_squared() < 1e-8:
		return
	var swing := Quaternion(cur.normalized(), want.normalized())
	sk.set_bone_global_pose(b, Transform3D(Basis(swing) * g.basis, g.origin))
