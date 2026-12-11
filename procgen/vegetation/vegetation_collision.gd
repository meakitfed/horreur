class_name VegetationCollision
extends Node
## Collisions de la végétation streamées : le corps d'une région n'est dans l'arbre de scène (donc
## dans l'espace physique) que si un joueur ou la caméra est à moins de load_distance de la région ;
## au-delà de unload_distance il en sort, gardé tel quel en mémoire (rien n'est reconstruit).
## Pendant la génération tout reste en place (le navmesh est cuit d'après ces corps) : le tri
## commence quand ctx.finished est vrai. Chez l'hôte, les joueurs distants (groupe « player »)
## comptent aussi : les monstres près d'eux butent sur les troncs.

## Distances au bord de la région (m), avec hystérésis.
@export var load_distance: float = 40.0
@export var unload_distance: float = 55.0
## Intervalle entre deux évaluations (s).
@export var check_interval: float = 0.25

var ctx: GenContext
var _bodies: Array[StaticBody3D] = []
var _rects: Array[Rect2] = []
var _parents: Array[Node] = []
var _timer: float = 0.0


## Confie un corps (déjà dans l'arbre) couvrant la région rect (plan x, z).
func add_body(body: StaticBody3D, rect: Rect2) -> void:
	_bodies.append(body)
	_rects.append(rect)
	_parents.append(body.get_parent())


## Nombre de corps confiés.
func body_count() -> int:
	return _bodies.size()


## Nombre de corps actuellement dans l'arbre.
func active_count() -> int:
	var n: int = 0
	for b: StaticBody3D in _bodies:
		n += 1 if b.get_parent() != null else 0
	return n


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = check_interval
	update()


## Met les corps proches dans l'arbre et retire les lointains (rien tant que la génération n'est
## pas finie ou sans joueur ni caméra).
func update() -> void:
	if ctx == null or not ctx.finished:
		return
	var eyes: Array[Vector2] = _eyes()
	if eyes.is_empty():
		return
	for i: int in _bodies.size():
		var body: StaticBody3D = _bodies[i]
		var d: float = INF
		for e: Vector2 in eyes:
			d = minf(d, _rect_distance(_rects[i], e))
		if body.get_parent() != null and d > unload_distance:
			_parents[i].remove_child(body)
		elif body.get_parent() == null and d < load_distance:
			_parents[i].add_child(body)


func _eyes() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not is_inside_tree():
		return out
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if n is Node3D:
			var p: Vector3 = (n as Node3D).global_position
			out.append(Vector2(p.x, p.z))
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		out.append(Vector2(cam.global_position.x, cam.global_position.z))
	return out


static func _rect_distance(r: Rect2, p: Vector2) -> float:
	var dx: float = maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
	var dy: float = maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
	return Vector2(dx, dy).length()


func _notification(what: int) -> void:
	# Les corps sortis de l'arbre n'ont plus de parent qui les libère.
	if what == NOTIFICATION_PREDELETE:
		for b: StaticBody3D in _bodies:
			if is_instance_valid(b) and b.get_parent() == null:
				b.free()
