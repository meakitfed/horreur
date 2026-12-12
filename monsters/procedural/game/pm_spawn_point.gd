class_name PMSpawnPoint
extends RefCounted
## Point d'apparition d'un monstre procédural à une distance donnée d'un joueur : direction au
## hasard, au sol réel, hors de l'eau, hors des maisons (le rayon tombé du ciel doit toucher le
## terrain, pas un toit), hors des sous-sols. Préfère un point du navmesh ; réessaie plusieurs
## directions et distances.

const TRIES: int = 16
## Écarts de distance essayés (facteurs).
const DISTANCE_FACTORS: Array[float] = [1.0, 0.9, 1.1, 0.8, 1.2]


## Rend [vrai, point] ou [faux, Vector3.ZERO].
static func find(w: PMGameWorld, center: Vector3, distance: float, rng: RandomNumberGenerator) -> Array:
	for need_nav: bool in [true, false]:
		var start: float = rng.randf() * TAU
		for f: float in DISTANCE_FACTORS:
			for i: int in TRIES:
				var a: float = start + TAU * float(i) / float(TRIES) + rng.randf_range(-0.1, 0.1)
				var p: Vector3 = center + Vector3(cos(a), 0.0, sin(a)) * distance * f
				var got: Array = _check(w, p, need_nav)
				if got[0]:
					return got
	return [false, Vector3.ZERO]


static func _check(w: PMGameWorld, p: Vector3, need_nav: bool) -> Array:
	var ctx: GenContext = w.ctx
	var xz := Vector2(p.x, p.z)
	if not ctx.height.contains(xz, 10.0):
		return [false, p]
	var h: float = ctx.height.sample(xz)
	if h < ctx.water_level + 0.3 or ctx.ground_holes.has_point(xz):
		return [false, p]
	var space: PhysicsDirectSpaceState3D = w.anchor.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 60.0, p.z), Vector3(p.x, h - 5.0, p.z), 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return [false, p]
	var at: Vector3 = hit[&"position"]
	# Toit, arbre, mur : le premier obstacle n'est pas le terrain. Pente trop raide : refus.
	if absf(at.y - h) > 0.6 or (hit[&"normal"] as Vector3).y < 0.7:
		return [false, p]
	if need_nav:
		var map: RID = w.anchor.get_world_3d().navigation_map
		if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
			return [false, p]
		var snapped: Vector3 = NavigationServer3D.map_get_closest_point(map, at)
		if Vector2(snapped.x - at.x, snapped.z - at.z).length() > 1.5 or absf(snapped.y - at.y) > 1.0:
			return [false, p]
	return [true, at]
