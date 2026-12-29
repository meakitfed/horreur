extends GenStep
## Une maison procédurale (ProceduralHouse) par lot, façade vers la rue.
## Passe avant le terrain : l'emprise de chaque sous-sol est ajoutée à ctx.ground_holes pour que
## le terrain (maillage, collision) et le navmesh y soient percés, et le sol est mis à la hauteur
## du lot sous les perrons. Un sous-sol n'est permis que si son dessous reste au-dessus de l'eau.
## Chaque maison est un îlot de navigation (ctx.nav_islands), cuit dans son repère.
## Plan et structure (maillages, collisions des murs, sols et meubles) de toutes les maisons tout
## de suite ; le détail visuel (meubles, décor, lumières) est streamé à l'approche du joueur par un
## HouseStreamer (nœud « Streamer » de la sortie).
## Sol mis à la hauteur du lot autour d'un perron (le lot aplani ne couvre pas toujours un perron
## profond), puis raccordé au relief sur FALLOFF mètres. La chaussée n'est pas touchée.
const STOOP_PAD := 1.0
const STOOP_FALLOFF := 3.0


func id() -> String:
	return "houses"


func run(ctx: GenContext, out: Node3D) -> void:
	var streamer := HouseStreamer.new()
	streamer.name = "Streamer"
	out.add_child(streamer)
	for lot: Lot in ctx.all_lots():
		var house := ProceduralHouse.new()
		house.name = "House_%d" % lot.house_seed
		house.house_seed = lot.house_seed
		house.max_basement_depth = ProceduralHouse.basement_depth_for(lot.height, ctx.water_level)
		house.position = Vector3(lot.center.x, lot.height, lot.center.y)
		house.rotation.y = lot.yaw
		house.build_on_ready = false
		house.memo = ctx.memo
		house.mine_hatch = ctx.mine_hatches.get(lot.house_seed) as MineHatch
		streamer.add_house(house)
		out.add_child(house)
		# Budget de chargement : la maison rend une vraie image quand sa tranche est écoulée
		# (génération d'une traite sans arbre de scène : rien à rendre).
		var yield_fn: Callable = ctx.next_frame if ctx.tree != null else Callable()
		await house.rebuild_async(yield_fn, GenContext.LOAD_BUDGET_MS)
		lot.footprint = house.plan.bounds()
		for r: Rect2 in house.plan.ground_holes():
			ctx.ground_holes.add_quad(PackedVector2Array([
				lot.to_world(r.position), lot.to_world(Vector2(r.end.x, r.position.y)),
				lot.to_world(r.end), lot.to_world(Vector2(r.position.x, r.end.y))]))
		_flatten_stoops(ctx, lot, house.plan)
		_add_cellar(ctx, lot, house)
		ctx.nav_islands.append(house.make_nav_island(func(p: Vector2) -> float: return ctx.height.sample(p)))
		await ctx.checkpoint()


## Accès à la cave (ctx.cellars) : palier de la trappe vers la mine si elle est posée, sinon
## palier du rez-de-chaussée en haut de l'escalier du sous-sol, tourné vers la descente.
func _add_cellar(ctx: GenContext, lot: Lot, house: ProceduralHouse) -> void:
	var plan: HousePlan = house.plan
	if plan.basement == HousePlan.Basement.NONE or plan.flights.is_empty():
		return
	var spot := CellarSpot.new()
	spot.house_seed = lot.house_seed
	var at := Vector2.ZERO
	var face := Vector2.ZERO
	var y: float = 0.0
	var hatch: MineHatch = house.ctx.data(&"mine_hatch") as MineHatch
	if hatch != null:
		spot.mine = true
		at = _landing_strip_center(hatch)
		face = hatch.hole.get_center() - at
		y = hatch.floor_y
	else:
		at = Vector2(plan.flight_top_x() + plan.flight_up * HousePlan.STAIR_LANDING * 0.5, plan.flight.get_center().y)
		face = Vector2(-plan.flight_up, 0.0)
		y = plan.ground().floor_y
	var p: Vector2 = lot.to_world(at)
	var d: Vector2 = (lot.to_world(at + face.normalized()) - p).normalized()
	spot.position = Vector3(p.x, lot.height + y + 0.05, p.y)
	spot.yaw = atan2(-d.x, -d.y)
	ctx.cellars.append(spot)


## Milieu de la partie du palier hors du trou (MineHatch.landing contient le trou) : la bande la
## plus large entre le bord du palier et celui du trou.
static func _landing_strip_center(h: MineHatch) -> Vector2:
	var l: Rect2 = h.landing
	var o: Rect2 = h.hole
	var c: Vector2 = o.get_center()
	var gaps: Array[float] = [o.position.x - l.position.x, l.end.x - o.end.x, o.position.y - l.position.y, l.end.y - o.end.y]
	var best: int = 0
	for i: int in 4:
		if gaps[i] > gaps[best]:
			best = i
	match best:
		0: return Vector2(l.position.x + gaps[0] * 0.5, c.y)
		1: return Vector2(o.end.x + gaps[1] * 0.5, c.y)
		2: return Vector2(c.x, l.position.y + gaps[2] * 0.5)
		_: return Vector2(c.x, o.end.y + gaps[3] * 0.5)


## Passe avant le terrain : le relief modifié ici est celui que le terrain maille.
func _flatten_stoops(ctx: GenContext, lot: Lot, plan: HousePlan) -> void:
	var g: MapGrid = ctx.height
	var h: PackedFloat32Array = g.data
	for r: Rect2 in plan.stoop_rects():
		var area: Rect2 = r.grow(STOOP_PAD)
		var wb := Rect2(lot.to_world(area.position), Vector2.ZERO)
		for c: Vector2 in [Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]:
			wb = wb.expand(lot.to_world(c))
		var ir: Rect2i = g.index_rect(wb.grow(STOOP_FALLOFF))
		for j: int in range(ir.position.y, ir.end.y + 1):
			for i: int in range(ir.position.x, ir.end.x + 1):
				var p: Vector2 = g.world_of(i, j)
				var l: Vector2 = lot.to_local(p)
				var d: float = Vector2(maxf(maxf(area.position.x - l.x, l.x - area.end.x), 0.0), maxf(maxf(area.position.y - l.y, l.y - area.end.y), 0.0)).length()
				if d > STOOP_FALLOFF:
					continue
				# Raccord progressif vers la chaussée, qui garde sa hauteur.
				var road: float = clampf((ctx.roads.edge_distance(p) - 0.5) / 1.5, 0.0, 1.0)
				if road <= 0.0:
					continue
				var k: int = j * g.res + i
				h[k] = lerpf(h[k], lot.height, (1.0 - smoothstep(0.0, STOOP_FALLOFF, d)) * road)
