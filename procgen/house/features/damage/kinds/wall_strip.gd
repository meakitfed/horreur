extends DamageKind
## Revêtement arraché sur une face de mur (côté pièce) : tache irrégulière qui met à nu le lattis,
## la brique ou un enduit plus ancien (matériau du catalogue, étiquettes de l'archétype), bordée
## d'un chant d'enduit épais et éclaté ; quelques éclats au pied du mur.
## Réglages : interior / exterior (bool : murs permis ; un mur extérieur est pris par sa face
## intérieure), lip (épaisseur de l'enduit, m ; ~0 pour une peinture qui pèle), fallback (matériau
## si le catalogue n'a rien), flakes (bool : éclats au sol).


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, _hint: DamagePlanner.Hint) -> DamageSite:
	var size: Vector2 = arch.size(rng)
	var spot: Array = p.wall_spot(arch, rng, size, param(arch, "interior", true), param(arch, "exterior", false), true,
		Vector2(0.05, 0.9))
	if spot.is_empty():
		return null
	var w: HouseWall = spot[0]
	var sides: Array[int] = []
	for side: int in 2:
		if w.room_at(side, (float(spot[1]) + float(spot[2])) * 0.5) >= 0:
			sides.append(side)
	if sides.is_empty():
		return null
	var s := DamageSite.new()
	s.wall = w
	s.side = sides[rng.randi_range(0, sides.size() - 1)]
	s.level = w.level
	s.room = w.room_at(s.side, (float(spot[1]) + float(spot[2])) * 0.5)
	s.rect = Rect2(spot[1], spot[3], float(spot[2]) - float(spot[1]), float(spot[4]) - float(spot[3]))
	s.data["mat"] = exposed_material(p.ctx, arch, rng, "use:wall", str(param(arch, "fallback", "cat:lath_exposed")))
	return s


func apply(p: DamagePlanner, s: DamageSite) -> void:
	p.claim_wall(s.wall, s.rect.position.x, s.rect.end.x)


func detail(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var w: HouseWall = s.wall
	var rng: RandomNumberGenerator = s.rng("detail")
	var f: DamageGeom.Frame = DamageGeom.wall_frame(w, s.side)
	var floor_y: float = w.fp.floor_y
	var r := Rect2(s.rect.position + Vector2(0.0, floor_y), s.rect.size)
	var c: Vector2 = r.get_center()
	var wall_mat: Material = face_material(ctx, w, s.side, c.x)
	var bare: Material = HouseMaterials.resolve(str(s.data["mat"]))
	var lip: float = float(param(s.arch, "lip", 0.012))
	var inner: PackedVector2Array = DamageGeom.blob(c, r.size * 0.42, rng, 26, 0.32)
	var outer: PackedVector2Array = DamageGeom.shrink(inner, c, -rng.randf_range(0.025, 0.06))
	var lo: Vector2 = r.position
	var hi: Vector2 = r.end
	for i: int in inner.size():
		inner[i] = inner[i].clamp(lo, hi)
		outer[i] = outer[i].clamp(lo - Vector2(0.03, 0.03), hi + Vector2(0.03, 0.03))
		outer[i].y = maxf(outer[i].y, floor_y + 0.11)
		inner[i].y = maxf(inner[i].y, floor_y + 0.12)
	out.interior.fan(bare, f, c, inner, 0.002)
	if lip > 0.004:
		out.interior.band([[wall_mat, 0.0, 1.0]], inner, f, lip, f, 0.002, c)
	out.interior.ring_slanted(wall_mat, f, outer, inner, 0.001, maxf(lip, 0.003))
	if param(s.arch, "flakes", true) and rng.randf() < 0.75:
		var n: Vector3 = w.normal(s.side)
		var base: Vector3 = f.at(Vector2(c.x, floor_y), 0.0) + n * 0.22
		var mats: Array[Material] = [wall_mat, DamageGeom.plaster()]
		out.interior.rubble(rng, Vector2(base.x, base.z), floor_y, Vector2(0.25, 0.25) + Vector2(r.size.x, r.size.x) * 0.15,
			rng.randi_range(4, 10), mats, null, ctx.plan.levels[s.level].rooms[s.room].rect.grow(-0.15))
