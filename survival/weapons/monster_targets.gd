class_name MonsterTargets
extends RefCounted
## Les monstres vus par les armes, toutes familles confondues (groupe MonsterHit.GROUP : monstres de
## base Monster et procéduraux ProcMonster) : centre, rayon, choix de la cible d'un coup, bruit
## transmis à leur perception (Monster.alert_to / PMWorld.emit_noise). Hôte seulement.

## Marge de contact : un monstre collé au joueur est touché même hors du cône (m).
const TOUCH_MARGIN := 0.35
## Autres êtres qu'une arme peut toucher sans être des monstres (un compagnon) : Node3D avec
## apply_hit(hit: MonsterHit) -> bool, hit_center() -> Vector3 et hit_radius() -> float. Ils ne
## comptent ni pour le bruit, ni comme monstres.
const OTHERS := &"weapon_target"


## Monstres présents (qui acceptent un coup).
static func all(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if tree == null:
		return out
	for n: Node in tree.get_nodes_in_group(MonsterHit.GROUP):
		if n is Node3D and n.is_inside_tree() and n.has_method(&"apply_hit") and not n.is_queued_for_deletion():
			out.append(n as Node3D)
	return out


## Êtres du groupe OTHERS présents.
static func others(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if tree == null:
		return out
	for n: Node in tree.get_nodes_in_group(OTHERS):
		if n is Node3D and n.is_inside_tree() and not n.is_queued_for_deletion():
			out.append(n as Node3D)
	return out


## Centre du corps (ce que l'on vise).
static func center_of(m: Node3D) -> Vector3:
	if m.is_in_group(OTHERS):
		return m.call(&"hit_center")
	if m is Monster:
		return m.global_position + Vector3.UP * (m as Monster).perception.body_center_height
	if m is ProcMonster and (m as ProcMonster).animator != null:
		return (m.global_position + (m as ProcMonster).head_world()) * 0.5
	return m.global_position + Vector3.UP


## Rayon approximatif du corps (m).
static func radius_of(m: Node3D) -> float:
	if m.is_in_group(OTHERS):
		return m.call(&"hit_radius")
	if m is ProcMonster and (m as ProcMonster).spec != null:
		return maxf((m as ProcMonster).radius(), 0.3)
	return 0.45


## Monstre le plus proche touché par un coup porté depuis origin vers dir (portée jusqu'à la
## surface, cône, rien de solide entre les deux) ; à défaut un autre être (OTHERS) : dans une mêlée,
## le coup va d'abord au monstre. null sinon.
static func pick_melee(tree: SceneTree, space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		reach: float, cone_degrees: float, exclude: Array[RID]) -> Node3D:
	var m: Node3D = _nearest(all(tree), space, origin, dir, reach, cone_degrees, exclude)
	return m if m != null else _nearest(others(tree), space, origin, dir, reach, cone_degrees, exclude)


static func _nearest(among: Array[Node3D], space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		reach: float, cone_degrees: float, exclude: Array[RID]) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for m: Node3D in among:
		var c: Vector3 = center_of(m)
		var r: float = radius_of(m)
		var d: float = origin.distance_to(c)
		if d - r > reach:
			continue
		var angle: float = rad_to_deg(dir.angle_to(c - origin)) if d > 0.01 else 0.0
		if angle > cone_degrees and d > r + TOUCH_MARGIN:
			continue
		if not visible(space, origin, c, m, r, exclude):
			continue
		if d < best_d:
			best = m
			best_d = d
	return best


## Rien de solide (couche 1) entre from et le centre du monstre m (le monstre lui-même ne cache pas).
static func visible(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, m: Node3D, r: float, exclude: Array[RID]) -> bool:
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Node = hit[&"collider"] as Node
	if col != null and (col == m or m.is_ancestor_of(col)):
		return true
	return from.distance_to(hit[&"position"] as Vector3) >= from.distance_to(to) - r


## Le monstre (ou un de ses ancêtres) auquel appartient un nœud touché, sinon null.
static func owner_monster(n: Node) -> Node3D:
	while n != null:
		if n.is_in_group(MonsterHit.GROUP) and n is Node3D:
			return n as Node3D
		n = n.get_parent()
	return null


## Bruit à at qui porte à radius m : les monstres de base à portée l'entendent (plus fort près),
## chaque monde de monstres procéduraux le reçoit (leur ouïe filtre la distance). Rend le nombre de
## monstres de base alertés.
static func noise(tree: SceneTree, at: Vector3, radius: float) -> int:
	if radius <= 0.0:
		return 0
	var alerted: int = 0
	var worlds: Array[PMWorld] = []
	for m: Node3D in all(tree):
		if m is ProcMonster:
			var w: PMWorld = (m as ProcMonster).world
			if w != null and not worlds.has(w):
				worlds.append(w)
				w.emit_noise(at, radius)
		elif m.has_method(&"alert_to"):
			var d: float = m.global_position.distance_to(at)
			if d < radius:
				m.call(&"alert_to", at, 1.0 - d / radius)
				alerted += 1
	return alerted
