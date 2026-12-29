class_name CompanionSpawnPoint
extends RefCounted
## Où apparaît un compagnon : sur le navmesh, relié à pied au point d'apparition des joueurs, à ciel ouvert (le
## rayon tombé du ciel touche le terrain : ni maison, ni mine), au sec, et hors de vue des joueurs si possible.

const TRIES := 48
const SKY := 60.0
const EYE := 1.6
const BODY := 0.5
## Demi-angle de vue (degrés) d'un joueur.
const VIEW_ANGLE := 55.0


## INF si rien ne convient (ou si la carte de navigation n'est pas encore prête). span : distances (m).
static func find(world: World3D, ctx: GenContext, center: Vector3, span: Vector2, players: Array[Node3D], rng: RandomNumberGenerator) -> Vector3:
	var map: RID = world.navigation_map
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return Vector3.INF
	var seen_only := Vector3.INF
	for i: int in TRIES:
		var dir: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		var at: Vector3 = _ground(world, ctx, center + dir * rng.randf_range(span.x, span.y))
		if not at.is_finite():
			continue
		at = NavigationServer3D.map_get_closest_point(map, at)
		if not _fits(world, ctx, map, center, at, span):
			continue
		if not _seen(world, at, players):
			return at
		if not seen_only.is_finite():
			seen_only = at
	return seen_only


## Terrain à ciel ouvert sous ce point ; INF : toit, arbre, eau, trou, pente.
static func _ground(world: World3D, ctx: GenContext, p: Vector3) -> Vector3:
	var xz := Vector2(p.x, p.z)
	if not ctx.height.contains(xz, 10.0) or ctx.ground_holes.has_point(xz):
		return Vector3.INF
	var h: float = ctx.height.sample(xz)
	if h < ctx.water_level + 0.3:
		return Vector3.INF
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, h + SKY, p.z), Vector3(p.x, h - 5.0, p.z), 1)
	var hit: Dictionary = world.direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit[&"normal"] as Vector3).y < 0.8:
		return Vector3.INF
	var at: Vector3 = hit[&"position"]
	return at if absf(at.y - h) < 0.6 else Vector3.INF


## Le point ramené au navmesh convient encore, et un chemin le relie aux joueurs.
static func _fits(world: World3D, ctx: GenContext, map: RID, center: Vector3, at: Vector3, span: Vector2) -> bool:
	var away: float = Vector2(at.x - center.x, at.z - center.z).length()
	var ground: Vector3 = _ground(world, ctx, at)
	if away < span.x or away > span.y or not ground.is_finite() or absf(ground.y - at.y) > 0.6:
		return false
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, at, center, true)
	return not path.is_empty() and path[path.size() - 1].distance_to(center) < 4.0


static func _seen(world: World3D, at: Vector3, players: Array[Node3D]) -> bool:
	var target: Vector3 = at + Vector3.UP * BODY
	for p: Node3D in players:
		var eye: Vector3 = p.global_position + Vector3.UP * EYE
		if rad_to_deg((-p.global_basis.z).angle_to(target - eye)) > VIEW_ANGLE:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, target, 1)
		if p is CollisionObject3D:
			q.exclude = [(p as CollisionObject3D).get_rid()]
		if world.direct_space_state.intersect_ray(q).is_empty():
			return true
	return false
