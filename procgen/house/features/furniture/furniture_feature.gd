class_name FurnitureFeature
extends HouseFeature
## Mobilier : chaque pièce est meublée selon les règles (FurnitureRule) de son archétype
## (RoomArchetype), posées par des PlacementRule dans une PlacementArea :
## - aucun meuble dans la zone de dégagement d'une porte ni sur un trou du sol ;
## - les meubles hauts ne masquent pas les fenêtres ;
## - après chaque meuble solide, un remplissage sur grille vérifie que toutes les portes de la
##   pièce restent reliées pour un marcheur de 0,4 m de rayon ;
## - chaises renversées, caisses empilées, miroirs de travers ; l'histoire module (pillage :
##   moins de meubles, plus de chaises renversées) ;
## - tous les niveaux avec les mêmes règles ; la cage d'escalier reste vide.
## plan() : disposition (ctx.props, ctx.surfaces, réservations). build() : collisions (boîtes,
## surface « wood ») : toujours présentes, le navmesh en tient compte. build_detail() : modèles
## (streamés), en MultiMesh pour les modèles répétés.

## Rayon gardé libre autour des meubles pour relier les portes d'une pièce : celui du navmesh
## (0,25 m) plus une cellule de voxel (0,125 m), sinon la créature ne passe pas où le joueur passe.
const PLAYER_R := 0.4
const NAV_CELL := 0.15
const TALL := 0.95
## Profondeur du dégagement devant une porte.
const DOOR_CLEAR := 1.0
## Au-delà, les meubles ne sont plus dessinés (fondu).
const PROPS_VISIBLE := 40.0
## Réservations qui sont déjà des zones de l'aire (les autres deviennent des zones interdites).
const KNOWN_KINDS: Array[StringName] = [&"door_clearance", &"window", &"stairs", &"furniture", &"hole"]

static var _lying := LyingRule.new()


func id() -> StringName:
	return &"furniture"


func furnishing() -> bool:
	return true


func plan(ctx: HouseContext) -> void:
	var notes := HousePlanMemo.new(ctx, id())
	if notes.restore():
		return
	var rng: RandomNumberGenerator = ctx.rng("furniture/plan")
	for fp: FloorPlan in ctx.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			if room.type == HousePlan.RoomType.STAIRS:
				continue
			var arch: RoomArchetype = ctx.archetype_of(room)
			if arch == null:
				continue
			var area: PlacementArea = make_area(ctx, fp, room)
			for rule: FurnitureRule in arch.furniture:
				_apply(ctx, rule, area, rng, fp, room, arch, null)
			await ctx.step()
	notes.save()


## Aire de placement d'une pièce : intérieur entre les faces des murs, ouvertures, dégagement
## des portes, entrées, devant des fenêtres, trous du sol, autres réservations au sol.
static func make_area(ctx: HouseContext, fp: FloorPlan, room: HousePlan.Room) -> PlacementArea:
	var area := PlacementArea.new()
	area.floor_y = fp.floor_y
	area.ceiling_y = fp.ceiling_y()
	area.tall_height = TALL
	area.walker_radius = PLAYER_R
	area.nav_cell = NAV_CELL
	var r: Rect2 = room.rect
	var off: Array[float] = []
	for side: int in 4:
		var ax: bool = side < 2
		var sg: float = -1.0 if side % 2 == 0 else 1.0
		var ext: bool = not fp.exterior_pieces(room, ax, sg).is_empty()
		off.append(HousePlan.EXT_T if ext else HousePlan.INT_T * 0.5)
	area.inner = Rect2(r.position.x + off[2], r.position.y + off[0], r.size.x - off[2] - off[3], r.size.y - off[0] - off[1])
	for o: HousePlan.Opening in fp.openings:
		if o.room_a != room.id and o.room_b != room.id:
			continue
		var side: int = side_of(room.rect, o)
		if side < 0:
			continue
		(area.wall_openings[side] as Array).append(Vector2(o.u0(), o.u1()))
		if o.is_door():
			area.keepouts.append(area.zone(side, o.u0() - 0.2, o.u1() + 0.2, DOOR_CLEAR))
			area.entries.append(area.wall_point(side, o.center, 0.45))
		else:
			area.window_zones.append(area.zone(side, o.u0() - 0.1, o.u1() + 0.1, 0.5))
	# Trous du sol (dégâts) : ni meuble ni passage.
	var region: SurfaceRegion = ctx.floors[room.uid]
	for h: Rect2 in region.holes:
		if room.id == fp.stair_room:
			continue
		var c: Rect2 = h.intersection(area.inner)
		if c.has_area():
			area.add_hole(c.grow(0.1))
	# Réservations d'autres features (au sol) : zones interdites.
	for e: HouseReservations.Entry in ctx.reservations.in_room(fp.index, room.id):
		if KNOWN_KINDS.has(e.kind) or e.box.position.y > fp.floor_y + 1.0:
			continue
		area.keepouts.append(Rect2(e.box.position.x, e.box.position.z, e.box.size.x, e.box.size.z))
	return area


## Face (0 -Z, 1 +Z, 2 -X, 3 +X) du rectangle r où se trouve l'ouverture, -1 si aucune.
static func side_of(r: Rect2, o: HousePlan.Opening) -> int:
	if o.along_x:
		if absf(o.line - r.position.y) < HousePlan.EPS:
			return 0
		if absf(o.line - r.end.y) < HousePlan.EPS:
			return 1
	else:
		if absf(o.line - r.position.x) < HousePlan.EPS:
			return 2
		if absf(o.line - r.end.x) < HousePlan.EPS:
			return 3
	return -1


func _apply(ctx: HouseContext, rule: FurnitureRule, area: PlacementArea, rng: RandomNumberGenerator,
		fp: FloorPlan, room: HousePlan.Room, arch: RoomArchetype, anchor: Placement) -> void:
	var chance: float = rule.chance * (1.0 if rule.essential else ctx.history.mod(&"furniture_keep"))
	if rng.randf() >= chance:
		return
	var n: int = rng.randi_range(rule.count.x, rule.count.y)
	var state: Dictionary = {}
	var ref: Placement = anchor
	for i: int in n:
		var key: StringName = _pick_model(ctx, rule, rng, arch)
		var info: FurnitureModels.ModelInfo = FurnitureModels.info(key) if key != &"" else null
		if info == null:
			continue
		var p: Placement = _place(ctx, rule, area, info, rng, ref, state)
		if p == null:
			continue
		area.commit(p, info.aabb.size, info.solid)
		_record(ctx, area, fp, room, info, p)
		for child: FurnitureRule in rule.children:
			_apply(ctx, child, area, rng, fp, room, arch, p)
		if rule.chain:
			ref = p


func _pick_model(ctx: HouseContext, rule: FurnitureRule, rng: RandomNumberGenerator, arch: RoomArchetype) -> StringName:
	if not rule.models.is_empty():
		var i: int = rng.randi_range(0, rule.models.size() - 1) if rule.model_weights.size() != rule.models.size() \
				else Archetype.pick_index(rng, rule.model_weights)
		return StringName(rule.models[i])
	if rule.catalog_category == &"":
		return &""
	var any_rooms := PackedStringArray(["room:" + String(arch.catalog_room)])
	var pool: Array[AssetEntry] = ctx.catalog.query(rule.catalog_category, rule.catalog_tags, any_rooms, PackedStringArray(["budget:heavy"]))
	# Le style de la maison d'abord, s'il y a de quoi.
	var styled: Array[AssetEntry] = []
	for e: AssetEntry in pool:
		for st: String in ctx.style.catalog_styles:
			if e.has_tag("style:" + st):
				styled.append(e)
				break
	var e2: AssetEntry = AssetCatalog.pick_from(rng, styled if not styled.is_empty() else pool, ctx.usage)
	return e2.id if e2 != null else &""


func _place(ctx: HouseContext, rule: FurnitureRule, area: PlacementArea, info: FurnitureModels.ModelInfo,
		rng: RandomNumberGenerator, anchor: Placement, state: Dictionary) -> Placement:
	var size: Vector3 = info.aabb.size
	var topple: float = clampf(rule.topple_chance * ctx.history.mod(&"topple"), 0.0, 1.0)
	var used: PlacementRule = rule.placement
	if topple > 0.0 and rng.randf() < topple:
		used = _lying
	elif rule.alt_placement != null and rng.randf() < rule.alt_chance:
		used = rule.alt_placement
	if used == null:
		return null
	var p: Placement = used.find(area, size, info.solid, rng, anchor, state)
	if p == null and rule.fallback != null:
		p = rule.fallback.find(area, size, info.solid, rng, anchor, {})
	return p


## Enregistre un meuble posé : objet, réservation, plateau.
func _record(ctx: HouseContext, area: PlacementArea, fp: FloorPlan, room: HousePlan.Room,
		info: FurnitureModels.ModelInfo, p: Placement) -> void:
	var prop := HouseProp.new()
	prop.model = info.key
	prop.level = fp.index
	prop.room = room.id
	prop.solid = info.solid
	prop.owner = id()
	if p.mounted:
		var basis := Basis(Vector3.UP, p.yaw) * Basis(Vector3.BACK, p.tilt)
		prop.xf = Transform3D(basis, Vector3(p.center.x, fp.floor_y + p.mount_height, p.center.y))
		prop.box = prop.xf * info.aabb
		prop.solid = false
	else:
		var basis: Basis = p.basis()
		var box: AABB = Transform3D(basis, Vector3.ZERO) * info.aabb
		var c: Vector3 = box.get_center()
		var base: float = fp.floor_y if is_nan(p.base_y) else p.base_y
		var origin := Vector3(p.center.x - c.x, base - box.position.y, p.center.y - c.z)
		prop.xf = Transform3D(basis, origin)
		prop.box = AABB(box.position + origin, box.size)
	prop.foot = Rect2(prop.box.position.x, prop.box.position.z, prop.box.size.x, prop.box.size.z)
	ctx.props.append(prop)
	ctx.reservations.reserve(fp.index, room.id, prop.box, id(), &"furniture")
	if info.surface and not p.mounted and p.topple == Basis.IDENTITY:
		var s := HouseSurface.new()
		s.level = fp.index
		s.room = room.id
		s.rect = p.foot.grow(-0.03)
		s.y = p.top_y
		s.owner = info.key
		ctx.surfaces.append(s)
		area.add_surface(s.rect, s.y, info.key)


func build(ctx: HouseContext, out: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "PropCollision"
	body.set_meta(&"surface", &"wood")
	for prop: HouseProp in ctx.props:
		if prop.owner != id() or not prop.solid:
			continue
		var shape := BoxShape3D.new()
		shape.size = prop.box.size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = prop.box.get_center()
		body.add_child(cs)
	out.add_child(body)


func build_detail(ctx: HouseContext, out: Node3D) -> void:
	var by_model: Dictionary = {}
	var order: Array[StringName] = []
	for prop: HouseProp in ctx.props:
		if prop.owner != id():
			continue
		if not by_model.has(prop.model):
			by_model[prop.model] = [] as Array[Transform3D]
			order.append(prop.model)
		(by_model[prop.model] as Array[Transform3D]).append(prop.xf)
	for key: StringName in order:
		var info: FurnitureModels.ModelInfo = FurnitureModels.info(key)
		var xfs: Array[Transform3D] = by_model[key]
		HouseMeshCache.draw(out, String(key), FurnitureModels.parts_of(info), xfs, PROPS_VISIBLE)
		await ctx.step()
