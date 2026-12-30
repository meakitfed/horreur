@tool
class_name GrandMaigrePose
extends RefCounted
## Description d'une pose complète de la créature, dans l'espace local du squelette
## (avant = -Z, haut = +Y). Remplie par GrandMaigreLocomotion, résolue par GrandMaigreRig.

const ARM_L: int = 0
const ARM_R: int = 1
const LEG_L: int = 2
const LEG_R: int = 3

## Bas du dos (début de la colonne, à la jonction des hanches).
var hip: Vector3 = Vector3(0.0, 1.12, 0.4)
## Haut du thorax (base du cou).
var chest_top: Vector3 = Vector3(0.0, 1.3, -0.75)
## Point de contrôle de la courbe de la colonne (bosse du dos).
var spine_ctrl: Vector3 = Vector3(0.0, 1.45, -0.15)
## Torsion du thorax autour de la colonne (radians) : contorsion dans les passages étroits.
var spine_roll: float = 0.0

var head_pos: Vector3 = Vector3(0.0, 1.22, -1.4)
var neck_ctrl: Vector3 = Vector3(0.0, 1.45, -1.05)
## Direction du regard (unitaire).
var head_dir: Vector3 = Vector3.FORWARD
## Inclinaison latérale de la tête (radians), le « penché de chouette ».
var head_roll: float = 0.0
## 0 = mâchoire fermée, 1 = grande ouverte, > 1 = désarticulée.
var jaw_open: float = 0.1

## Point visé par chaque membre (bout des doigts / orteils), indices ARM_L.. LEG_R.
var limb_target: Array[Vector3] = [
	Vector3(-0.8, 0.0, -1.35), Vector3(0.8, 0.0, -1.35),
	Vector3(-0.65, 0.0, 0.85), Vector3(0.65, 0.0, 0.85),
]
## Direction poignet -> jointures (ou cheville -> orteils).
var limb_end_dir: Array[Vector3] = [
	Vector3(0.0, -0.85, -0.5).normalized(), Vector3(0.0, -0.85, -0.5).normalized(),
	Vector3(0.0, -0.9, -0.35).normalized(), Vector3(0.0, -0.9, -0.35).normalized(),
]
## Direction vers laquelle plie le coude / genou.
var limb_pole: Array[Vector3] = [
	Vector3(-0.6, 1.0, 0.2), Vector3(0.6, 1.0, 0.2),
	Vector3(-0.4, 1.0, -0.4), Vector3(0.4, 1.0, -0.4),
]
## Doigts : 0 = étalés au sol, 1 = recroquevillés en griffe.
var finger_curl: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Écartement des doigts (radians).
var finger_spread: float = 0.45


static func make_default() -> GrandMaigrePose:
	return GrandMaigrePose.new()


## Milieu du corps (repère du squelette) : toujours du bon côté des murs, départ de la chaîne des os.
var core := Vector3(0.0, 0.9, 0.0)
## Bute les os contre les murs (null : aucun mur, dans l'éditeur ou une visionneuse).
var reach: GrandMaigreReach
var space := Transform3D.IDENTITY


## Bout d'un os parti de from : il s'arrête avant le mur au lieu de le traverser.
func stop(from: Vector3, to: Vector3, margin: float = 0.06) -> Vector3:
	return space.affine_inverse() * reach.clip(space * from, space * to, margin) if reach != null else to
