extends DamageKind
## Plafond affaissé : le plâtre et son lattis bombent vers le bas (creux lissé, bords au niveau du
## plafond). Taché d'eau s'il est mouillé (cascade sous une fuite, pièce humide).
## Réglages : depth (Vector2 min, max ; défaut 0,06-0,18).

const STAINS: PackedStringArray = ["res://assets/decals/stain_0.png", "res://assets/decals/stain_1.png", "res://assets/decals/leak_1.png"]


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, hint: DamagePlanner.Hint) -> DamageSite:
	var spot: Array = p.ceiling_spot(arch, rng, hint, arch.size(rng))
	if spot.is_empty():
		return null
	var s := DamageSite.new()
	s.level = spot[0]
	s.room = spot[1]
	s.rect = spot[2]
	var d: Vector2 = param(arch, "depth", Vector2(0.06, 0.18))
	s.data["depth"] = rng.randf_range(d.x, d.y)
	return s


func apply(p: DamagePlanner, s: DamageSite) -> void:
	var fp: FloorPlan = p.ctx.plan.levels[s.level]
	p.ctx.ceilings[fp.rooms[s.room].uid].add_hole(s.rect)
	p.ctx.reservations.reserve_rect(s.level, s.room, s.rect.grow(0.2), fp.ceiling_y() - 0.5, fp.ceiling_y(), &"damage", &"ceiling_damage")
	p.claim_slab(s.level + 1, s.rect.grow(0.1))


func build(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	out.interior.dent(ceiling_material(ctx, s.level, s.room), s.rect, fp.ceiling_y(), s.data["depth"], false, 10, s.rng("dent"))


func detail(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	if s.cause != &"water" and ctx.wetness_at(s.level, s.rect.get_center()) <= 0.0:
		return
	var rng: RandomNumberGenerator = s.rng("stain")
	var c: Vector2 = s.rect.get_center()
	var size: float = maxf(s.rect.size.x, s.rect.size.y) * rng.randf_range(0.9, 1.3)
	var basis := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1)) * Basis(Vector3.UP, rng.randf_range(-PI, PI))
	var xf := Transform3D(basis, Vector3(c.x, fp.ceiling_y() - float(s.data["depth"]) * 0.5, c.y))
	out.decals.append([STAINS[rng.randi_range(0, STAINS.size() - 1)], xf, Vector3(size, float(s.data["depth"]) + 0.3, size), rng.randf_range(0.6, 0.9)])
