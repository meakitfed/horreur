class_name HouseStreamer
extends Node
## Streaming du détail des maisons : charge le détail visuel (mobilier, décor, lumières) d'une
## maison quand la cible s'en approche à moins de load_distance, le décharge au-delà de
## unload_distance (hystérésis : pas de va-et-vient à la limite). Une seule maison se charge à la
## fois, la plus proche d'abord, par tranches de budget_ms par image (création des nœuds sur le
## thread principal par lots). La structure et les collisions restent toujours en place : le
## navmesh, cuit une fois, reste juste.

## Distances au bord de l'emprise de la maison (m).
@export var load_distance: float = 45.0
@export var unload_distance: float = 60.0
## Temps de création de nœuds par image pendant un chargement (ms).
@export var budget_ms: float = 3.0
## Intervalle entre deux évaluations des distances (s).
@export var check_interval: float = 0.2
## Cible suivie ; null = caméra active du viewport.
@export var target: Node3D

var houses: Array[ProceduralHouse] = []
var loads: int = 0
var unloads: int = 0
var _timer: float = 0.0
var _busy: bool = false


func add_house(h: ProceduralHouse) -> void:
	h.detail_mode = ProceduralHouse.Detail.STREAMED
	houses.append(h)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = check_interval
	update()


## Évalue les distances : décharge les maisons trop loin, lance le chargement de la plus proche
## à portée (si aucun chargement n'est en cours).
func update() -> void:
	var eye: Variant = _eye()
	if eye == null:
		return
	var p: Vector3 = eye
	var best: ProceduralHouse = null
	var best_d: float = INF
	for h: ProceduralHouse in houses:
		if not is_instance_valid(h) or h.plan == null:
			continue
		var d: float = edge_distance(h, p)
		if h.detail_loaded and d > unload_distance:
			h.unload_detail()
			unloads += 1
		elif not h.detail_loaded and not h.is_loading_detail() and d < load_distance and d < best_d:
			best = h
			best_d = d
	if best != null and not _busy:
		_busy = true
		await best.load_detail(_next_frame, budget_ms)
		loads += 1
		_busy = false


func is_busy() -> bool:
	return _busy


## Distance horizontale du point p au bord de l'emprise de la maison (0 dedans).
static func edge_distance(h: ProceduralHouse, p: Vector3) -> float:
	var l: Vector3 = h.to_local(p)
	var b: Rect2 = h.plan.bounds()
	var dx: float = maxf(maxf(b.position.x - l.x, l.x - b.end.x), 0.0)
	var dz: float = maxf(maxf(b.position.y - l.z, l.z - b.end.y), 0.0)
	return Vector2(dx, dz).length()


func _eye() -> Variant:
	if target != null and is_instance_valid(target):
		return target.global_position
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else null


func _next_frame() -> void:
	await get_tree().process_frame
