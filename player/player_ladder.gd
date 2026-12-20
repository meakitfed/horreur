class_name PlayerLadder
extends RefCounted
## Échelles du monde pour le joueur local : nœuds du groupe GROUP avec les métas ladder_bottom,
## ladder_top (points de l'axe, monde) et ladder_exit (direction horizontale pour sortir en haut).
## Près de l'axe, avancer monte et reculer descend, sans gravité ; en haut, le joueur est poussé
## vers la sortie ; en bas, au sol, reculer le fait lâcher l'échelle.

const GROUP := &"ladder"
## Distance horizontale maximale à l'axe pour s'y accrocher (m).
const REACH := 0.6
## Vitesse de montée (m/s) et rappel horizontal vers l'axe (1/s).
const SPEED := 2.2
const CENTER := 6.0
## Hauteur sous le haut où la sortie commence (m) et vitesse de la poussée de sortie (m/s).
const EXIT_BAND := 0.25
const EXIT_PUSH := 2.4

## Échelle tenue (null si aucune).
var ladder: Node3D = null


## Échelle utilisable depuis la position p (null si aucune).
static func find(tree: SceneTree, p: Vector3) -> Node3D:
	for n: Node in tree.get_nodes_in_group(GROUP):
		var l: Node3D = n as Node3D
		if l == null or not l.is_inside_tree() or not l.has_meta(&"ladder_bottom"):
			continue
		var b: Vector3 = l.get_meta(&"ladder_bottom")
		var t: Vector3 = l.get_meta(&"ladder_top")
		if p.y < b.y - 0.3 or p.y > t.y + 0.2:
			continue
		if Vector2(p.x - b.x, p.z - b.z).length() < REACH:
			return l
	return null


## Met à jour la vitesse du corps s'il grimpe (input : axes de déplacement, y < 0 = avancer).
## Vrai si le joueur est sur l'échelle (la gravité et la marche normale ne s'appliquent pas).
func climb(body: CharacterBody3D, input: Vector2) -> bool:
	var p: Vector3 = body.global_position
	ladder = find(body.get_tree(), p)
	if ladder == null:
		return false
	var b: Vector3 = ladder.get_meta(&"ladder_bottom")
	var t: Vector3 = ladder.get_meta(&"ladder_top")
	var up: float = -input.y
	# En bas et au sol : on ne s'accroche qu'en avançant.
	if body.is_on_floor() and up <= 0.0 and p.y < b.y + 0.4:
		ladder = null
		return false
	var to_axis := Vector2(b.x - p.x, b.z - p.z)
	var v := Vector3(to_axis.x * CENTER, up * SPEED, to_axis.y * CENTER)
	if up > 0.0 and p.y > t.y - EXIT_BAND:
		var exit: Vector3 = ladder.get_meta(&"ladder_exit", Vector3.ZERO)
		v = Vector3(exit.x * EXIT_PUSH, SPEED * 0.5, exit.z * EXIT_PUSH)
	body.velocity = v
	return true
