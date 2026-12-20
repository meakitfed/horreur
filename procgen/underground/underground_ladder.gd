class_name UndergroundLadder
extends RefCounted
## Échelle de bois (deux montants, barreaux) entre deux points d'un même axe vertical, contre une
## paroi : nœud du groupe PlayerLadder.GROUP avec les métas que lit le joueur (ladder_bottom,
## ladder_top, ladder_exit, en monde, posées à l'entrée dans l'arbre). Pas de collision : on la
## traverse, on la prend en s'en approchant.

const RAIL := Vector2(0.07, 0.09)
const RUNG := 0.045
const RUNG_STEP := 0.3
const WIDTH := 0.5
## Montants au-dessus du haut (prise pour sortir) (m).
const OVER := 0.9


## Échelle dont le pied est à bottom (repère du parent), haute de height, face vers face (sens
## horizontal : du mur vers le grimpeur) ; exit = direction de sortie en haut (repère du parent).
static func make(bottom: Vector3, height: float, face: Vector3, exit: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Ladder"
	var f: Vector3 = Vector3(face.x, 0.0, face.z).normalized()
	var side: Vector3 = Vector3.UP.cross(f).normalized()
	root.transform = Transform3D(Basis(side, Vector3.UP, f), bottom)
	var mat: Material = UndergroundPlaceholders.planks()
	var total: float = height + OVER
	for s: float in [-1.0, 1.0]:
		_box(root, Vector3(s * WIDTH * 0.5, total * 0.5, 0.0), Vector3(RAIL.x, total, RAIL.y), mat)
	var y: float = RUNG_STEP
	while y < height + 0.05:
		_box(root, Vector3(0.0, y, 0.0), Vector3(WIDTH, RUNG, RUNG), mat)
		y += RUNG_STEP
	root.add_to_group(PlayerLadder.GROUP)
	# Axe de prise : devant l'échelle, là où se tient le grimpeur.
	var grip: Vector3 = f * 0.35
	root.set_meta(&"local_bottom", bottom + grip)
	root.set_meta(&"local_top", bottom + grip + Vector3.UP * height)
	root.set_meta(&"local_exit", exit.normalized())
	root.tree_entered.connect(_publish.bind(root))
	return root


## Métas en monde (le parent peut être tourné).
static func _publish(root: Node3D) -> void:
	var parent: Node3D = root.get_parent() as Node3D
	var xf: Transform3D = parent.global_transform if parent != null else Transform3D.IDENTITY
	root.set_meta(&"ladder_bottom", xf * (root.get_meta(&"local_bottom") as Vector3))
	root.set_meta(&"ladder_top", xf * (root.get_meta(&"local_top") as Vector3))
	root.set_meta(&"ladder_exit", (xf.basis * (root.get_meta(&"local_exit") as Vector3)).normalized())


static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
