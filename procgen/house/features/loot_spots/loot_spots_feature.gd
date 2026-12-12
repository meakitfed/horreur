class_name LootSpotsFeature
extends HouseFeature
## Emplacements de butin : publie, pièce par pièce, des points libres au sol et sur le dessus des
## meubles (ctx.publish(KEY, Array[LootSpot])), sans rien savoir des objets qu'on y posera.
## Après le décor : évite meubles, dégagement des portes, cage et trémie d'escalier, trous et
## débris (réservations), et les objets de décor posés. Jamais dans une pièce d'escalier.
## Données seulement (plan) : rien n'est construit ici.

const KEY := &"loot/spots"
## Emplacements au sol par pièce (au plus) et essais par emplacement.
const FLOOR_SPOTS := Vector2i(1, 2)
const FLOOR_TRIES := 12
## Emplacements sur les meubles par pièce (au plus) et essais par meuble.
const SURFACE_SPOTS := 2
const SURFACE_TRIES := 4
## Dessus de meuble trop haut pour y voir un objet (m au-dessus du plancher).
const SURFACE_MAX_HEIGHT := 1.4
## Distance minimale aux murs (axes des cloisons) et entre deux emplacements (m).
const WALL_MARGIN := 0.45
const SPACING := 0.6
const HALF := 0.2
const FLOOR_HEIGHT := 0.4
const SURFACE_HEIGHT := 0.3
const SURFACE_HALF := 0.12
## Réservations qui interdisent un dessus de meuble (quelque chose posé ou suspendu au-dessus).
const SURFACE_BLOCKERS: Array[StringName] = [&"furniture", &"light"]


func id() -> StringName:
	return &"loot_spots"


func furnishing() -> bool:
	return true


func plan(ctx: HouseContext) -> void:
	var spots: Array[LootSpot] = []
	var decor: DecorPlan = ctx.data(DecorFeature.PLAN_KEY) as DecorPlan
	for fp: FloorPlan in ctx.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			if room.type == HousePlan.RoomType.STAIRS:
				continue
			var rng: RandomNumberGenerator = ctx.rng("loot_spots/%d" % room.uid)
			var blockers: Array[AABB] = _decor_boxes(decor, fp.index, room.id)
			_surface_spots(ctx, fp, room, rng, blockers, spots)
			_floor_spots(ctx, fp, room, rng, blockers, spots)
			await ctx.step()
	ctx.publish(KEY, spots)


func _floor_spots(ctx: HouseContext, fp: FloorPlan, room: HousePlan.Room, rng: RandomNumberGenerator, blockers: Array[AABB], spots: Array[LootSpot]) -> void:
	var area: Rect2 = room.rect.grow(-WALL_MARGIN - HALF)
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var wanted: int = rng.randi_range(FLOOR_SPOTS.x, FLOOR_SPOTS.y)
	var placed: int = 0
	for t: int in FLOOR_TRIES:
		if placed >= wanted:
			break
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		var s := _make(fp, room, LootSpot.FLOOR, Vector3(p.x, fp.floor_y, p.y), HALF, FLOOR_HEIGHT, rng)
		if _floor_ok(ctx, fp, s, blockers, spots):
			_add(s, spots)
			placed += 1


func _surface_spots(ctx: HouseContext, fp: FloorPlan, room: HousePlan.Room, rng: RandomNumberGenerator, blockers: Array[AABB], spots: Array[LootSpot]) -> void:
	var tops: Array[HouseSurface] = []
	for s: HouseSurface in ctx.surfaces:
		if s.level == fp.index and s.room == room.id and s.y - fp.floor_y <= SURFACE_MAX_HEIGHT:
			tops.append(s)
	# Ordre tiré (Fisher-Yates avec le générateur de la pièce : déterministe).
	for i: int in range(tops.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: HouseSurface = tops[i]
		tops[i] = tops[j]
		tops[j] = tmp
	var placed: int = 0
	for top: HouseSurface in tops:
		if placed >= SURFACE_SPOTS:
			break
		var area: Rect2 = top.rect.grow(-SURFACE_HALF)
		if area.size.x <= 0.0 or area.size.y <= 0.0:
			continue
		for t: int in SURFACE_TRIES:
			var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
			var s := _make(fp, room, LootSpot.FURNITURE, Vector3(p.x, top.y, p.y), SURFACE_HALF, SURFACE_HEIGHT, rng)
			var b: AABB = s.box()
			b.position.y += 0.03
			if ctx.reservations.query(fp.index, b, SURFACE_BLOCKERS).is_empty() and _clear_of(b, blockers, spots):
				_add(s, spots)
				placed += 1
				break


func _make(fp: FloorPlan, room: HousePlan.Room, surface: StringName, pos: Vector3, half: float, height: float, rng: RandomNumberGenerator) -> LootSpot:
	var s := LootSpot.new()
	s.level = fp.index
	s.room = room.id
	s.room_type = room.type
	s.surface = surface
	s.position = pos
	s.yaw = rng.randf_range(-PI, PI)
	s.half_size = half
	s.height = height
	return s


func _floor_ok(ctx: HouseContext, fp: FloorPlan, s: LootSpot, blockers: Array[AABB], spots: Array[LootSpot]) -> bool:
	var b: AABB = s.box()
	var foot := Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
	if fp.hole.size != Vector2.ZERO and fp.hole.grow(0.2).intersects(foot):
		return false
	if fp.stair_room >= 0 and ctx.plan.cage.grow(0.2).intersects(foot):
		return false
	b.position.y -= 0.05  # Trous, affaissements et débris du plancher.
	return ctx.reservations.is_free(fp.index, b.grow(0.05)) and _clear_of(b, blockers, spots)


## Libre des objets de décor et des emplacements déjà pris.
func _clear_of(b: AABB, blockers: Array[AABB], spots: Array[LootSpot]) -> bool:
	for d: AABB in blockers:
		if d.intersects(b):
			return false
	var base := Vector3(b.get_center().x, b.position.y, b.get_center().z)
	for o: LootSpot in spots:
		if o.position.distance_to(base) < SPACING:
			return false
	return true


func _add(s: LootSpot, spots: Array[LootSpot]) -> void:
	s.index = spots.size()
	spots.append(s)


## Boîtes des objets de décor de la pièce qui ont du volume (tapis et decals exclus).
static func _decor_boxes(decor: DecorPlan, level: int, room: int) -> Array[AABB]:
	var out: Array[AABB] = []
	if decor == null:
		return out
	for it: DecorItem in decor.items_in(level, room):
		if it.box.size.y > 0.04:
			out.append(it.box)
	return out
