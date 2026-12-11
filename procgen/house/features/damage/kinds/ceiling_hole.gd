extends DamageKind
## Trou dans un plafond (le plancher du dessus reste entier, ou c'est le comble) : plâtre éclaté,
## lattis qui dépasse et pend, cavité (solives, dessous des planches ou plancher du grenier),
## plâtras au sol en dessous.


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, hint: DamagePlanner.Hint) -> DamageSite:
	var spot: Array = p.ceiling_spot(arch, rng, hint, arch.size(rng))
	if spot.is_empty():
		return null
	var s := DamageSite.new()
	s.level = spot[0]
	s.room = spot[1]
	s.rect = spot[2]
	s.data["attic"] = spot[3]
	s.data["top_y"] = spot[4]
	return s


func apply(p: DamagePlanner, s: DamageSite) -> void:
	var fp: FloorPlan = p.ctx.plan.levels[s.level]
	p.ctx.ceilings[fp.rooms[s.room].uid].add_hole(s.rect)
	p.ctx.reservations.reserve_rect(s.level, s.room, s.rect.grow(0.2), fp.ceiling_y() - 0.5, fp.ceiling_y(), &"damage", &"ceiling_damage")
	p.ctx.reservations.reserve_rect(s.level, s.room, s.rect.grow(0.2), fp.floor_y, fp.floor_y + 0.3, &"damage", &"debris")
	p.claim_slab(s.level + 1, s.rect.grow(0.1))


func build(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	out.interior.ceiling_cavity(s.rect, fp.ceiling_y(), s.data["top_y"], s.data["attic"], fp.rooms[s.room].rect)


func detail(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	var rng: RandomNumberGenerator = s.rng("detail")
	var mat: Material = ceiling_material(ctx, s.level, s.room)
	out.interior.ceiling_opening(rng, s.rect, fp.ceiling_y(), mat)
	var mats: Array[Material] = [DamageGeom.plaster(), mat]
	out.interior.rubble(rng, s.rect.get_center(), fp.floor_y, s.rect.size * 0.55, roundi(s.rect.get_area() * 12.0) + 4, mats,
		DamageGeom.lath(), fp.rooms[s.room].rect.grow(-0.15))
