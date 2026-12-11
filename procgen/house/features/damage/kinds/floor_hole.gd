extends DamageKind
## Trou dans un plancher (niveau avec un niveau dessous, plancher de bois, hors escalier).
## Réglages (params « damage/... ») :
## - open (bool, défaut true) : grand trou où l'on tombe au niveau du dessous (plus petit côté
##   >= MIN_OPEN : la capsule du joueur, 0,32 m de rayon, y passe) ; sinon petit trou, bloqué à
##   pied par une collision basse invisible (pas de chute) ;
## - pierce (bool, défaut true) : le plafond du dessous est percé aussi (on voit la pièce du
##   dessous) ; sinon fond de lattis visible entre les solives (planches manquantes) ;
## - boards (bool) : planches manquantes, fente le long de x de 1 à 3 planches de large.
## Visuel : planches éclatées, coupe du plancher, solives (cassées sous un grand trou), lattes
## pendantes, gravats sur le sol du dessous.

## Plus petit côté d'un trou ouvert : diamètre de la capsule du joueur (0,64 m) + marge.
const MIN_OPEN := 0.95
## Plus grand côté d'un petit trou (bloqué) : sous le diamètre de la capsule.
const MAX_SMALL := 0.6
## Hauteur de la collision qui interdit d'entrer dans un petit trou (le joueur ne saute pas).
const GUARD_H := 0.5
const BOARD_W := 0.14


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, hint: DamagePlanner.Hint) -> DamageSite:
	var open: bool = param(arch, "open", true)
	var size: Vector2 = arch.size(rng)
	if param(arch, "boards", false):
		size = Vector2(size.x, BOARD_W * rng.randi_range(1, 3))
	if open:
		size = size.max(Vector2(MIN_OPEN, MIN_OPEN))
	else:
		size.y = minf(size.y, MAX_SMALL)
	var spot: Array = p.floor_spot(arch, rng, hint, size, true, open, Vector2(MIN_OPEN, MIN_OPEN) if open else Vector2.ZERO)
	if spot.is_empty():
		return null
	var s := DamageSite.new()
	s.level = spot[0]
	s.room = spot[1]
	s.rect = spot[2]
	s.open = open
	s.blocked = not open
	s.data["below"] = spot[3]
	s.data["pierce"] = bool(param(arch, "pierce", true))
	return s


func apply(p: DamagePlanner, s: DamageSite) -> void:
	var ctx: HouseContext = p.ctx
	var below: FloorPlan = ctx.plan.levels[s.level - 1]
	var bid: int = s.data["below"]
	if s.data["pierce"]:
		ctx.punch_floor(s.level, s.rect, &"damage")
		s.below_rect = s.rect
		ctx.reservations.reserve_rect(s.level - 1, bid, s.rect.grow(0.3), below.floor_y, below.floor_y + 0.4, &"damage", &"debris")
		ctx.reservations.reserve_rect(s.level - 1, bid, s.rect.grow(0.2), below.ceiling_y() - 0.5, below.ceiling_y(), &"damage", &"ceiling_damage")
	else:
		var fp: FloorPlan = ctx.plan.levels[s.level]
		ctx.floors[fp.rooms[s.room].uid].add_hole(s.rect)
		ctx.reservations.reserve_rect(s.level, s.room, s.rect, fp.slab_bottom(), fp.ceiling_y(), &"damage", &"hole")
	p.claim_slab(s.level, s.rect.grow(0.1))
	if s.open:
		p.claim_slab(s.level - 1, s.rect.grow(0.6))


func build(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	var below: FloorPlan = ctx.plan.levels[s.level - 1]
	if s.blocked:
		var body := StaticBody3D.new()
		body.name = "HoleGuard%d" % s.seed
		body.set_meta(&"surface", &"wood")
		var shape := BoxShape3D.new()
		var r: Rect2 = s.rect.grow(0.02)
		shape.size = Vector3(r.size.x, GUARD_H + 0.1, r.size.y)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = Vector3(r.get_center().x, fp.floor_y - 0.1 + (GUARD_H + 0.1) * 0.5, r.get_center().y)
		body.add_child(cs)
		out.root.add_child(body)
	if not s.data["pierce"]:
		# Fond de la fente : dessus du lattis du plafond du dessous (sinon on verrait au travers).
		var y: float = below.ceiling_y() + 0.02
		var r: Rect2 = s.rect.grow(0.01)
		out.interior.quad(DamageGeom.lath(), Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
			Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y), Vector3.UP)


func detail(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var fp: FloorPlan = ctx.plan.levels[s.level]
	var below: FloorPlan = ctx.plan.levels[s.level - 1]
	var bid: int = s.data["below"]
	var rng: RandomNumberGenerator = s.rng("detail")
	var top_mat: Material = floor_material(ctx, s.level, s.room)
	var ceil_mat: Material = ceiling_material(ctx, s.level - 1, bid)
	var pierce: bool = s.data["pierce"]
	out.interior.floor_opening(rng, s.rect, fp.floor_y, below.ceiling_y(), top_mat, ceil_mat, s.open, pierce)
	if pierce:
		var amount: int = roundi(s.rect.get_area() * (16.0 if s.open else 9.0)) + 4
		var mats: Array[Material] = [DamageGeom.plaster(), ceil_mat, DamageGeom.wood_dark()]
		out.interior.rubble(rng, s.rect.get_center(), below.floor_y, s.rect.size * 0.6, amount, mats, top_mat,
			below.rooms[bid].rect.grow(-0.15))
