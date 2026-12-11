extends DamageKind
## Zone affaissée d'un plancher : creux doux (bords au niveau du plancher), praticable (collision
## qui suit le creux, le navmesh aussi). Réglages : depth (Vector2 min, max, m ; défaut 0,05-0,11).
## Les meubles l'évitent (réservation &"sag") ; comme c'est un trou de la région du sol (remplacé
## par la surface creusée), on vérifie aussi que les portes de la pièce restent reliées sans elle.


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, hint: DamagePlanner.Hint) -> DamageSite:
	var spot: Array = p.floor_spot(arch, rng, hint, arch.size(rng), true, false)
	if spot.is_empty():
		return null
	var s := DamageSite.new()
	s.level = spot[0]
	s.room = spot[1]
	s.rect = spot[2]
	var d: Vector2 = param(arch, "depth", Vector2(0.05, 0.11))
	s.data["depth"] = rng.randf_range(d.x, d.y)
	return s


func apply(p: DamagePlanner, s: DamageSite) -> void:
	var fp: FloorPlan = p.ctx.plan.levels[s.level]
	p.ctx.floors[fp.rooms[s.room].uid].add_hole(s.rect)
	p.ctx.reservations.reserve_rect(s.level, s.room, s.rect, fp.floor_y - 0.2, fp.floor_y + 0.5, &"damage", &"sag")
	p.claim_slab(s.level, s.rect.grow(0.1))


func build(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	var region: SurfaceRegion = ctx.floors[fp.rooms[s.room].uid]
	var mat: Material = floor_material(ctx, s.level, s.room)
	var faces: PackedVector3Array = out.interior.dent(DamageGeom.darker(mat, 0.9), s.rect, fp.floor_y, s.data["depth"], true, 10, s.rng("dent"))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	body.name = "Sag%d" % s.seed
	body.set_meta(&"surface", region.surface)
	body.add_child(cs)
	out.root.add_child(body)
