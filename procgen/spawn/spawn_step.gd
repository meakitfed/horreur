extends GenStep
## Point d'apparition du joueur : sur une route d'accès, juste avant un établissement,
## le regard tourné vers lui. Préfère le plus gros établissement.


func id() -> String:
	return "spawn"


func run(ctx: GenContext, _out: Node3D) -> void:
	var order: Array[Settlement] = ctx.settlements.duplicate()
	order.sort_custom(func(a: Settlement, b: Settlement) -> bool: return a.kind > b.kind or (a.kind == b.kind and a.id < b.id))
	for s: Settlement in order:
		var p: Vector2 = _approach_point(ctx, s)
		if p.is_finite():
			_set_spawn(ctx, p, s.center)
			return
	# Repli : milieu de la première route.
	if not ctx.roads.paths.is_empty():
		var path: RoadNetwork.RoadPath = ctx.roads.paths[0]
		var p: Vector2 = path.points[path.points.size() / 2]
		_set_spawn(ctx, p, path.points[path.points.size() - 1])
	else:
		_set_spawn(ctx, Vector2.ZERO, Vector2(0.0, -1.0))


## Premier point d'une route d'accès, en partant de l'établissement, situé hors de son rayon.
func _approach_point(ctx: GenContext, s: Settlement) -> Vector2:
	var want: float = s.radius + 10.0
	for path: RoadNetwork.RoadPath in ctx.roads.paths:
		if path.from_settlement == path.to_settlement:
			continue
		if path.from_settlement != s.id and path.to_settlement != s.id:
			continue
		var pts: PackedVector2Array = path.points
		if path.to_settlement == s.id:
			pts = pts.duplicate()
			pts.reverse()
		for p: Vector2 in pts:
			if p.distance_to(s.center) >= want:
				return p
	return Vector2(INF, INF)


func _set_spawn(ctx: GenContext, p: Vector2, look_at: Vector2) -> void:
	var dir: Vector2 = (look_at - p).normalized()
	# Le joueur regarde vers son -Z local.
	var yaw: float = atan2(-dir.x, -dir.y)
	ctx.spawn = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, ctx.height.sample(p) + 0.05, p.y))
