extends DamageKind
## Dégâts d'un pan de toit (le pan est percé dans SurfaceRegion : maillage du toit ouvert).
## - open (bool) : trou à ciel ouvert, chevrons visibles (un entier, les autres cassés), liteaux
##   arrachés ; le plafond de la pièce du dessous est percé sous le trou (projection verticale) :
##   la pluie traverse le comble et tombe dans la pièce (rien d'invisible ne la bloque ; plus petit
##   côté >= 0,6 m, le champ de hauteur de la météo ayant ~11 cm de résolution). Zone mouillée
##   &"sky" sur le sol, puis cascade (plancher pourri, trou...) via DamagePlanner.water() ;
## - sinon tuiles manquantes : liteaux et voligeage visibles, l'eau s'infiltre sans passer
##   (fuite : DamagePlanner.roof_leak, plafond taché ou affaissé en dessous).
## Géométrie du toit faite dans build() (visible de loin, au matériau mouillable du toit).

const ROOF_T := 0.14 ## épaisseur de la couverture (HouseBuilder.ROOF_T)
const MIN_OPEN := 0.6


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, _hint: DamagePlanner.Hint) -> DamageSite:
	var ctx: HouseContext = p.ctx
	var open: bool = param(arch, "open", true)
	for attempt: int in 12:
		var slope: SurfaceRegion = ctx.roofs[rng.randi_range(0, ctx.roofs.size() - 1)]
		var rb: HousePlan.RoofBlock = ctx.plan.roofs[slope.roof_block]
		var size: Vector2 = arch.size(rng)
		if open:
			size = size.max(Vector2(MIN_OPEN, MIN_OPEN))
		var lo: float = (rb.rect.position.x if rb.ridge_along_x else rb.rect.position.y) + 0.7
		var hi: float = (rb.rect.end.x if rb.ridge_along_x else rb.rect.end.y) - 0.7 - size.x
		var dlo: float = 0.45
		var dhi: float = slope.half - 0.45 - size.y
		if hi <= lo or dhi <= dlo:
			continue
		var r := Rect2(snappedf(rng.randf_range(lo, hi), 0.01), snappedf(rng.randf_range(dlo, dhi), 0.01), size.x, size.y)
		var busy: bool = false
		for h: Rect2 in slope.holes:
			busy = busy or h.grow(0.5).intersects(r)
		if busy:
			continue
		var proj: Rect2 = _projection(ctx, slope, r)
		var under: Array = _room_under(p, rb, proj)
		if open and under.is_empty():
			continue
		var s := DamageSite.new()
		s.slope = slope
		s.rect = r
		s.open = false
		s.data["open"] = open
		s.data["proj"] = proj
		if not under.is_empty():
			s.level = under[0]
			s.room = under[1]
		else:
			s.level = -1
		return s
	return null


## Rectangle du plan (x, z) sous le rectangle r du pan.
static func _projection(ctx: HouseContext, slope: SurfaceRegion, r: Rect2) -> Rect2:
	var a: Vector3 = ctx.roof_point(slope, r.position.x, r.position.y)
	var b: Vector3 = ctx.roof_point(slope, r.end.x, r.end.y)
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z))
	return Rect2(lo, hi - lo)


## [niveau, pièce] dont le plafond est sous le comble de ce bloc et contient proj ; [] sinon.
static func _room_under(p: DamagePlanner, rb: HousePlan.RoofBlock, proj: Rect2) -> Array:
	var ctx: HouseContext = p.ctx
	for fp: FloorPlan in ctx.plan.levels:
		if fp.kind == FloorPlan.Kind.BASEMENT or absf(fp.ceiling_y() - rb.base_y) > 0.05:
			continue
		if fp.index + 1 < ctx.plan.levels.size() and ctx.plan.levels[fp.index + 1].is_inside(proj.get_center()):
			continue
		var rid: int = p.room_holding(fp.index, proj, 0.3)
		if rid < 0 or not p.slab_free(fp.index + 1, proj.grow(0.3)):
			continue
		return [fp.index, rid]
	return []


func apply(p: DamagePlanner, s: DamageSite) -> void:
	var ctx: HouseContext = p.ctx
	s.slope.add_hole(s.rect)
	var proj: Rect2 = s.data["proj"]
	if s.level < 0:
		return
	var fp: FloorPlan = ctx.plan.levels[s.level]
	if s.data["open"]:
		ctx.ceilings[fp.rooms[s.room].uid].add_hole(proj)
		ctx.reservations.reserve_rect(s.level, s.room, proj.grow(0.2), fp.ceiling_y() - 0.5, fp.ceiling_y(), &"damage", &"ceiling_damage")
		ctx.reservations.reserve_rect(s.level, s.room, proj.grow(0.2), fp.floor_y, fp.floor_y + 0.3, &"damage", &"debris")
		p.claim_slab(s.level + 1, proj.grow(0.1))
		s.below_rect = proj
		p.water(s.level, proj, 1.0, true)
	else:
		p.roof_leak(s.level, proj, 0.7)


func build(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var pal: HousePalette = ctx.palette
	var rng: RandomNumberGenerator = s.rng("roof")
	var ft: DamageGeom.Frame = DamageGeom.roof_frame(ctx, s.slope, ROOF_T, true)
	var fb: DamageGeom.Frame = DamageGeom.roof_frame(ctx, s.slope, ROOF_T, false)
	var r: Rect2 = s.rect
	var c: Vector2 = r.get_center()
	var open: bool = s.data["open"]
	var ext: DamageGeom = out.exterior
	var j: Array[PackedVector2Array] = DamageGeom.jagged(r, rng, 0.02, minf(0.2, minf(r.size.x, r.size.y) * 0.22), 0.07)
	ext.ring(pal.roof_wet, ft, j[0], j[1], 0.006)
	ext.ring(pal.soffit, fb, j[0], j[1], 0.004)
	ext.band([[pal.roof_wet, 0.0, 0.3], [DamageGeom.wood_dark(), 0.3, 1.0]], j[1], ft, 0.006, fb, 0.004, c)
	var dark: Material = DamageGeom.wood_dark()
	# Point dans l'épaisseur de la couverture : t = 0 dessus, 1 dessous.
	var at: Callable = func(q: Vector2, t: float) -> Vector3:
		return ft.at(q).lerp(fb.at(q), t)
	if not open:
		# Voligeage et liteaux à nu : couvert, la pluie ne passe pas.
		var g: Rect2 = r.grow(0.01)
		ext.quad(DamageGeom.wood(), at.call(g.position, 0.6), at.call(Vector2(g.end.x, g.position.y), 0.6),
			at.call(g.end, 0.6), at.call(Vector2(g.position.x, g.end.y), 0.6), ft.n)
		var d: float = ceilf(r.position.y / 0.32) * 0.32
		while d < r.end.y:
			ext.stick(dark, at.call(Vector2(r.position.x - 0.02, d), 0.45), at.call(Vector2(r.end.x + 0.02, d), 0.45), 0.04, 0.025, ft.n)
			d += 0.32
		return
	# Chevrons (le long de la pente) : le premier entier, les suivants cassés.
	var x: float = ceilf(r.position.x / DamageGeom.RAFTER_STEP) * DamageGeom.RAFTER_STEP
	var first: bool = true
	while x < r.end.x - 0.04:
		var a: Vector3 = at.call(Vector2(x, r.position.y - 0.15), 0.62)
		var b: Vector3 = at.call(Vector2(x, r.end.y + 0.15), 0.62)
		if first:
			ext.stick(dark, a, b, 0.07, 0.12, ft.n)
		else:
			for e: int in 2:
				var root: Vector3 = a if e == 0 else b
				var along: Vector3 = (b - a).normalized() * (1.0 if e == 0 else -1.0)
				var dir: Vector3 = (along - ft.n * rng.randf_range(0.2, 0.9)).normalized()
				var tip: Vector3 = root + dir * r.size.y * rng.randf_range(0.2, 0.4)
				ext.stick(dark, root, tip, 0.07, 0.12, ft.n)
				ext.splinters(dark, tip, dir, rng, 0.07)
		first = false
		x += DamageGeom.RAFTER_STEP
	# Liteaux arrachés : des bouts qui dépassent des bords.
	var d2: float = ceilf(r.position.y / 0.32) * 0.32
	while d2 < r.end.y:
		for e: int in 2:
			if rng.randf() < 0.35:
				continue
			var x0: float = r.position.x - 0.03 if e == 0 else r.end.x + 0.03
			var l: float = rng.randf_range(0.04, minf(0.3, r.size.x * 0.3))
			var x1: float = x0 + l * (1.0 if e == 0 else -1.0)
			ext.stick(dark, at.call(Vector2(x0, d2), 0.3), at.call(Vector2(x1, d2 + rng.randf_range(-0.03, 0.06)), 0.35), 0.04, 0.025, ft.n)
		d2 += 0.32
	# Comble et plafond percé sous le trou (permanent).
	if s.level >= 0:
		var fp: FloorPlan = ctx.plan.levels[s.level]
		out.interior.ceiling_cavity(s.below_rect, fp.ceiling_y(), fp.ceiling_y() + 0.18, true, fp.rooms[s.room].rect, false)


func detail(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	if not s.data["open"] or s.level < 0:
		return
	var fp: FloorPlan = ctx.plan.levels[s.level]
	var rng: RandomNumberGenerator = s.rng("detail")
	var mat: Material = ceiling_material(ctx, s.level, s.room)
	out.interior.ceiling_opening(rng, s.below_rect, fp.ceiling_y(), mat, false)
	var mats: Array[Material] = [ctx.palette.roof, DamageGeom.plaster(), mat]
	out.interior.rubble(rng, s.below_rect.get_center(), fp.floor_y, s.below_rect.size * 0.6, roundi(s.below_rect.get_area() * 10.0) + 5,
		mats, DamageGeom.lath(), fp.rooms[s.room].rect.grow(-0.15))
