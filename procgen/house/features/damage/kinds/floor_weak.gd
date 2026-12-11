extends DamageKind
## Plancher affaibli : planches à peine plus sombres et légèrement creusées, qui grincent sous les
## pas et cèdent si l'on y reste ou y marche (WeakFloor : seuil de temps et de poids réglables) :
## chute au niveau du dessous, bruit, débris, et le trou reste ouvert.
## Taille >= 1 m de côté (on tombe vraiment). Toujours accessible : les portes de la pièce restent
## reliées sans y passer. La créature l'évite (obstacle du navmesh).
## Réglages : collapse_time (s de charge du joueur), break_weight (kg : cède aussitôt).

const MIN_SIZE := 1.0


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, hint: DamagePlanner.Hint) -> DamageSite:
	var size: Vector2 = arch.size(rng).max(Vector2(MIN_SIZE, MIN_SIZE))
	var spot: Array = p.floor_spot(arch, rng, hint, size, true, true, Vector2(MIN_SIZE, MIN_SIZE))
	if spot.is_empty():
		return null
	var s := DamageSite.new()
	s.level = spot[0]
	s.room = spot[1]
	s.rect = spot[2]
	s.weak = true
	s.data["below"] = spot[3]
	return s


func apply(p: DamagePlanner, s: DamageSite) -> void:
	var ctx: HouseContext = p.ctx
	var below: FloorPlan = ctx.plan.levels[s.level - 1]
	var bid: int = s.data["below"]
	# Le plancher et le plafond du dessous sont retirés de la géométrie : WeakFloor les remplace
	# par des pièces qui peuvent disparaître.
	ctx.punch_floor(s.level, s.rect, &"damage")
	s.below_rect = s.rect
	ctx.reservations.reserve_rect(s.level - 1, bid, s.rect.grow(0.3), below.floor_y, below.floor_y + 0.4, &"damage", &"debris")
	ctx.reservations.reserve_rect(s.level - 1, bid, s.rect.grow(0.2), below.ceiling_y() - 0.5, below.ceiling_y(), &"damage", &"ceiling_damage")
	p.claim_slab(s.level, s.rect.grow(0.1))
	p.claim_slab(s.level - 1, s.rect.grow(0.6))


func build(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	var below: FloorPlan = ctx.plan.levels[s.level - 1]
	var wf := WeakFloor.new()
	wf.name = "WeakFloor%d" % s.seed
	wf.rect = s.rect
	wf.floor_y = fp.floor_y
	wf.ceiling_y = below.ceiling_y()
	wf.floor_mat = floor_material(ctx, s.level, s.room)
	wf.ceiling_mat = ceiling_material(ctx, s.level - 1, s.data["below"])
	wf.surface = ctx.floors[fp.rooms[s.room].uid].surface
	wf.seed = s.seed
	wf.collapse_time = float(param(s.arch, "collapse_time", wf.collapse_time))
	wf.break_weight = float(param(s.arch, "break_weight", wf.break_weight))
	wf.setup()
	out.root.add_child(wf)
