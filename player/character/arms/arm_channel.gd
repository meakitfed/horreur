class_name ArmChannel
extends RefCounted
## État d'une main pour ArmRig : sa géométrie, sa prise éventuelle et ses fondus.

enum Role { NONE, MAIN, SUPPORT }

var frame: HandFrame
var solver: ArmSolver
var role: Role = Role.NONE
var grip: ResolvedGrip
## Port de l'objet (CarryPose) de la prise principale.
var carry: CarryPose
## Part du style d'IK (0 : animation pure) et de l'action en cours.
var k: float = 0.0
var act: float = 0.0
## Poignet rendu à la dernière image (repère du squelette) et départ du fondu en cours.
var out := Transform3D.IDENTITY
var from := Transform3D.IDENTITY
var has_out: bool = false
var blend_t: float = 1.0
var blend_len: float = 0.0
var fingers: Array[Quaternion] = []
## Poignet par rapport à l'épaule (mesures de continuité).
var arm := Vector3.ZERO


static func create(sk: Skeleton3D, side: String) -> ArmChannel:
	var c := ArmChannel.new()
	c.frame = HandFrame.create(sk, side)
	c.solver = ArmSolver.create(sk, side)
	return c


func outward() -> float:
	return -c_sign()


## +1 : main gauche, -1 : main droite.
func c_sign() -> float:
	return frame.sign_x


func is_left() -> bool:
	return frame.side == "L"


## Change la prise (null : main libre) ; la main y va en fondu.
func hold(p_role: Role, g: ResolvedGrip, p_carry: CarryPose, seconds: float) -> void:
	role = p_role
	grip = g
	carry = p_carry
	start_blend(seconds)


## La main quitte sa pose actuelle pour son nouveau but en seconds (sans saut).
func start_blend(seconds: float) -> void:
	if not has_out:
		return
	from = out
	blend_t = 0.0
	blend_len = seconds


## Applique le fondu en cours à la cible de cette image.
func blended(goal: Transform3D, delta: float) -> Transform3D:
	if blend_t >= blend_len:
		return goal
	blend_t += delta
	var u: float = clampf(blend_t / maxf(blend_len, 0.0001), 0.0, 1.0)
	u = u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
	return mix(from, goal, u)


static func mix(a: Transform3D, b: Transform3D, u: float) -> Transform3D:
	var q: Quaternion = a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), u)
	return Transform3D(Basis(q), a.origin.lerp(b.origin, u))
