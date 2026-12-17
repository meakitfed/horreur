class_name HandFrame
extends RefCounted
## Géométrie d'une main du squelette (mesurée sur sa pose de repos), repère du poignet :
##   Y vers les doigts, -Z côté paume, pouce vers -X (droite) ou +X (gauche).
## contact : repère de la paume, identique pour les deux mains (origine à la surface de la paume,
## Y vers le pouce, -Z vers les doigts) ; la paume regarde alors vers palm (-X droite, +X gauche).
## Doigts : 19 os (4 doigts × métacarpe + 3 phalanges, puis 3 os du pouce), posés en local.

const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Pinky"]
## Longueur de la dernière phalange (m), absente du squelette.
const TIPS: Array[float] = [0.034, 0.038, 0.034, 0.028, 0.04]
const THUMB := 16
const COUNT := 19
## Demi-épaisseur d'un doigt (m).
const FINGER_RADIUS := 0.01
## Prise : fraction poignet -> base du majeur, et épaisseur de la paume sous le poignet (m), mesurées
## sur les maillages des personnages.
const PALM_ALONG := 0.9
const PALM_DEPTH := 0.026

var side: String = "R"
## Sens de la paume le long de X du repère contact (-1 droite, +1 gauche).
var sign_x: float = -1.0
var wrist: int = -1
var contact := Transform3D.IDENTITY
var palm := Vector3.LEFT
var bones: Array[int] = []
var rest: Array[Transform3D] = []


static func create(sk: Skeleton3D, p_side: String) -> HandFrame:
	var f := HandFrame.new()
	f.side = p_side
	f.sign_x = -1.0 if p_side == "R" else 1.0
	f.palm = Vector3(f.sign_x, 0.0, 0.0)
	f.wrist = sk.find_bone("Wrist." + p_side)
	for n: String in FINGERS:
		for j: int in 4:
			f.bones.append(sk.find_bone("%s%d.%s" % [n, j + 1, p_side]))
	for j: int in 3:
		f.bones.append(sk.find_bone("Thumb%d.%s" % [j + 1, p_side]))
	for b: int in f.bones:
		f.rest.append(sk.get_bone_rest(b) if b >= 0 else Transform3D.IDENTITY)
	var knuckle: Vector3 = (f.rest[4] * f.rest[5]).origin
	var t := Vector3(f.sign_x, 0.0, 0.0)
	f.contact = Transform3D(GripDef.hand_basis(t, Vector3.UP), Vector3(0.0, knuckle.y * PALM_ALONG, minf(knuckle.z, 0.0) * 0.5 - PALM_DEPTH))
	return f


func is_valid() -> bool:
	return wrist >= 0 and not bones.has(-1)


func rest_pose() -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for r: Transform3D in rest:
		out.append(r.basis.get_rotation_quaternion())
	return out


## Pose de repos pliée : angle (radians) de chaque phalange vers la paume, 3 par doigt.
func curled(index: Vector3, others: Vector3, thumb: Vector3) -> Array[Quaternion]:
	var out: Array[Quaternion] = rest_pose()
	for f: int in 4:
		var a: Vector3 = index if f == 0 else others
		for j: int in 3:
			out[f * 4 + 1 + j] = bend(f * 4 + 1 + j, a[j])
	set_thumb(out, thumb.x, 0.0, thumb.y, thumb.z)
	return out


## Rotation locale de l'os i, pliée de angle vers la paume.
func bend(i: int, angle: float) -> Quaternion:
	return rest[i].basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, -angle)


## Pouce : opposition (tourne sous la paume), écart, puis pli des deux phalanges (radians).
func set_thumb(pose: Array[Quaternion], oppose: float, spread: float, bend2: float, bend3: float) -> void:
	pose[THUMB] = Quaternion(Vector3.UP, oppose * sign_x) * Quaternion(Vector3.BACK, spread * sign_x) * rest[THUMB].basis.get_rotation_quaternion()
	pose[THUMB + 1] = bend(THUMB + 1, bend2)
	pose[THUMB + 2] = bend(THUMB + 2, bend3)


## Articulations d'un doigt (0..3, 4 = pouce) dans le repère du poignet : base, milieu, bout.
func joints(pose: Array[Quaternion], finger: int) -> Array[Vector3]:
	var first: int = finger * 4
	var n: int = 4 if finger < 4 else 3
	var xf := Transform3D.IDENTITY
	var out: Array[Vector3] = []
	for j: int in n:
		xf = xf * Transform3D(Basis(pose[first + j]), rest[first + j].origin)
		if finger == 4 or j > 0:
			out.append(xf.origin)
	out.append(xf * Vector3(0.0, TIPS[finger], 0.0))
	return out


## Repère du bout de l'index (poignet -> bout) : mêmes axes que contact.
func index_tip(pose: Array[Quaternion]) -> Transform3D:
	var xf := Transform3D.IDENTITY
	for j: int in 4:
		xf = xf * Transform3D(Basis(pose[j]), rest[j].origin)
	var dir: Vector3 = xf.basis.y.normalized()
	return Transform3D(GripDef.hand_basis(Vector3(sign_x, 0.0, 0.0), dir), xf * Vector3(0.0, TIPS[0], 0.0))
