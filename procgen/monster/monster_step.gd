extends GenStep
## Les monstres enregistrés dans MonsterRegistry.DEFS, chacun selon sa MonsterDef : `count`
## exemplaires posés sur des points de route (donc sur le navmesh), dans un biome autorisé,
## à au moins `min_player_distance` du joueur et `min_spacing` des autres monstres.
## Point et orientation tirés de la graine (clé "monster/<id>").


func id() -> String:
	return "monster"


func run(ctx: GenContext, out: Node3D) -> void:
	for def: MonsterDef in MonsterRegistry.DEFS:
		spawn(ctx, out, def)


## Fait apparaître les exemplaires d'un monstre sous out et les ajoute à ctx.monsters.
static func spawn(ctx: GenContext, out: Node3D, def: MonsterDef) -> Array[Monster]:
	var rng: RandomNumberGenerator = ctx.rng("monster/%s" % def.id)
	var start := Vector2(ctx.spawn.origin.x, ctx.spawn.origin.z)
	var placed: Array[Monster] = []
	for i: int in def.count:
		var at: Vector2 = _pick_point(ctx, def, rng, start)
		var xform := Transform3D(Basis(Vector3.UP, rng.randf_range(-PI, PI)), Vector3(at.x, ctx.height.sample(at) + 0.1, at.y))
		var monster: Monster = def.spawn_under(out, "%s%d" % [String(def.id).to_pascal_case(), i], xform)
		ctx.monsters.append(monster)
		placed.append(monster)
	return placed


## Point de route tiré au hasard parmi ceux qui respectent les règles de la def.
## Repli (réseau trop court) : le point admissible le plus éloigné du joueur.
static func _pick_point(ctx: GenContext, def: MonsterDef, rng: RandomNumberGenerator, start: Vector2) -> Vector2:
	var candidates := PackedVector2Array()
	var farthest := Vector2.ZERO
	var farthest_d: float = -1.0
	for path: RoadNetwork.RoadPath in ctx.roads.paths:
		for p: Vector2 in path.points:
			if not ctx.height.contains(p, 10.0) or ctx.height.sample(p) < ctx.water_level + 0.3:
				continue
			if not def.allows_biome(ctx.biomes.dominant_at(p)):
				continue
			var d: float = p.distance_to(start)
			if d > farthest_d:
				farthest = p
				farthest_d = d
			if d >= def.min_player_distance and _far_from_monsters(ctx, p, def.min_spacing):
				candidates.append(p)
	if candidates.is_empty():
		return farthest
	return candidates[rng.randi_range(0, candidates.size() - 1)]


static func _far_from_monsters(ctx: GenContext, p: Vector2, spacing: float) -> bool:
	for m: Monster in ctx.monsters:
		if Vector2(m.position.x, m.position.z).distance_to(p) < spacing:
			return false
	return true
