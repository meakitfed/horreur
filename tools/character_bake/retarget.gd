extends RefCounted
## Reciblage d'un clip de la Universal Animation Library (squelette Rigify « DEF-… ») vers un modèle.
## Par rotations globales : delta = pose_UAL * repos_UAL⁻¹, appliqué à la pose de LIAISON du modèle
## (T-pose) dont les membres sont alignés sur le repos UAL. Le bassin suit le déplacement des hanches
## UAL à l'échelle des jambes ; les pieds suivent ceux d'UAL (même hauteur de semelle, donc posés) et
## les jambes s'y plient par IK. Les os non appariés (doigts) gardent la pose de liaison.

const BakeRig := preload("res://tools/character_bake/bake_rig.gd")
const FPS := 30.0

## Os du modèle <- os UAL.
const MAP: Dictionary[String, String] = {
	"Body": "DEF-hips", "Abdomen": "DEF-spine.001", "Torso": "DEF-spine.002", "Chest": "DEF-spine.003",
	"Neck": "DEF-neck", "Head": "DEF-head",
	"Shoulder.L": "DEF-shoulder.L", "UpperArm.L": "DEF-upper_arm.L", "LowerArm.L": "DEF-forearm.L", "Wrist.L": "DEF-hand.L",
	"Shoulder.R": "DEF-shoulder.R", "UpperArm.R": "DEF-upper_arm.R", "LowerArm.R": "DEF-forearm.R", "Wrist.R": "DEF-hand.R",
	"UpperLeg.L": "DEF-thigh.L", "LowerLeg.L": "DEF-shin.L", "Foot.L": "DEF-foot.L",
	"UpperLeg.R": "DEF-thigh.R", "LowerLeg.R": "DEF-shin.R", "Foot.R": "DEF-foot.R",
}
## Alignement des bras : [os du modèle, bout du modèle, os UAL, bout UAL] (« .S » = côté).
const ALIGN: Array[Array] = [
	["Shoulder.S", "UpperArm.S", "DEF-shoulder.S", "DEF-upper_arm.S"],
	["UpperArm.S", "LowerArm.S", "DEF-upper_arm.S", "DEF-forearm.S"],
	["LowerArm.S", "Wrist.S", "DEF-forearm.S", "DEF-hand.S"],
	["Wrist.S", "Middle1.S", "DEF-hand.S", "DEF-f_middle.01.S"],
	["UpperLeg.S", "LowerLeg.S", "DEF-thigh.S", "DEF-shin.S"],
	["LowerLeg.S", "Foot.S", "DEF-shin.S", "DEF-foot.S"],
]
## Inclinaison gardée par le cou et la tête : le mannequin UAL regarde ses pieds accroupi et en l'air.
const UPRIGHT: Dictionary[String, float] = {"Neck": 0.75, "Head": 0.3}

var _rig: BakeRig
var _ual: BakeRig
var _ref: Array[Transform3D] = []
var _ual_rest: Array[Transform3D] = []
var _ual_flat: Array[Basis] = []
var _scale: float = 1.0


func _init(rig: BakeRig, ual: BakeRig) -> void:
	_rig = rig
	_ual = ual
	_ual_rest = ual.to_globals(ual.rest_locals)
	var locals: Array[Transform3D] = rig.bind_locals.duplicate()
	for side: String in FootRig.SIDES:
		for a: Array in ALIGN:
			var names: Array[String] = []
			for n: String in a:
				names.append(n.replace(".S", "." + side))
			var g: Array[Transform3D] = rig.to_globals(locals)
			var b: int = rig.bone(names[0])
			var cur: Vector3 = g[rig.bone(names[1])].origin - g[b].origin
			var want: Vector3 = _ual_rest[ual.bone(names[3])].origin - _ual_rest[ual.bone(names[2])].origin
			g[b].basis = FootRig.swing(g[b].basis, cur, want)
			locals[b] = g[rig.sk.get_bone_parent(b)].affine_inverse() * g[b]
	_ref = rig.to_globals(locals)
	for s: int in 2:
		_ref[rig.feet.foot[s]] = rig.bind[rig.feet.foot[s]]
	var ual_leg: float = _ual_rest[ual.bone("DEF-thigh.L")].origin.y
	_scale = rig.bind[rig.feet.thigh[0]].origin.y / ual_leg


## Poses globales du clip (FPS images par seconde), à partir de start (s), jusqu'à end (0 : la fin).
func frames(src: Animation, start: float = 0.0, end: float = 0.0) -> Array:
	var length: float = (end if end > 0.0 else src.length) - start
	var n: int = maxi(ceili(length * FPS), 1)
	var out: Array = []
	for f: int in n + 1:
		out.append(_pose(src, start + length * f / n))
	return out


func _pose(src: Animation, t: float) -> Array[Transform3D]:
	var ug: Array[Transform3D] = _ual.to_globals(_ual.sample(src, t))
	var g: Array[Transform3D] = []
	g.resize(_rig.sk.get_bone_count())
	for b: int in _rig.order:
		var p: int = _rig.sk.get_bone_parent(b)
		var bone_name: String = _rig.sk.get_bone_name(b)
		g[b] = _rig.bind_locals[b] if p < 0 else g[p] * _rig.bind_locals[b]
		if not MAP.has(bone_name):
			continue
		var u: int = _ual.bone(MAP[bone_name])
		var delta: Basis = ug[u].basis.orthonormalized() * _ual_rest[u].basis.orthonormalized().inverse()
		if UPRIGHT.has(bone_name):
			var ahead: Vector3 = delta * Vector3.BACK
			var level := Quaternion(Vector3.UP, atan2(ahead.x, ahead.z))
			delta = Basis(level.slerp(delta.get_rotation_quaternion(), UPRIGHT[bone_name]))
		g[b].basis = delta * _ref[b].basis.orthonormalized()
		if bone_name == "Body":
			g[b].origin = _rig.bind[b].origin + (ug[u].origin - _ual_rest[u].origin) * _scale
	var targets: Array[Transform3D] = []
	for s: int in 2:
		var u: int = _ual.bone("DEF-foot." + FootRig.SIDES[s])
		var f: int = _rig.feet.foot[s]
		targets.append(_foot_target(s, ug[u], _ual_rest[u], g[f].basis))
	_rig.shift_body(g, Vector3.DOWN * maxf(_rig.missing_drop(g, targets), 0.0))
	_rig.place_feet(g, targets)
	return g


## Cible d'un pied : la cheville UAL est à 10 cm du sol, celle des modèles presque au sol. On suit
## donc le point au sol sous la semelle (talon UAL), puis on le repose avec la géométrie du modèle.
func _foot_target(s: int, u: Transform3D, rest: Transform3D, basis: Basis) -> Transform3D:
	var turn: Basis = u.basis.orthonormalized() * rest.basis.orthonormalized().inverse()
	var toe: Vector3 = _ual_rest[_ual.bone("DEF-toe." + FootRig.SIDES[s])].origin
	var heel_w: Vector3 = u.origin + turn * Vector3(0.0, -rest.origin.y, -0.03)
	var ball_w: Vector3 = u.origin + turn * Vector3(0.0, -rest.origin.y, toe.z - rest.origin.z)
	var low: bool = heel_w.y <= ball_w.y
	var contact: Vector3 = heel_w if low else ball_w
	var pivot: Vector3 = _rig.feet.heel[s] if low else _rig.feet.ball[s]
	var rel: Basis = basis.orthonormalized() * _rig.feet.flat[s].inverse()
	var side: float = _rig.bind[_rig.feet.foot[s]].origin.x - rest.origin.x
	var at := Vector3(contact.x + side, contact.y, contact.z) * Vector3(1.0, _scale, _scale)
	return Transform3D(basis.orthonormalized(), at - rel * pivot)
