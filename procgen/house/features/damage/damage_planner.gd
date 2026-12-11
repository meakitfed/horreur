class_name DamagePlanner
extends RefCounted
## Tirage et placement des dégâts d'une maison (passe plan de la feature dégâts) :
## - nombre de dégâts selon le délabrement, la taille de la maison et l'histoire (mod « damage ») ;
## - archétypes « age » tirés au poids (DamageArchetype.weight_for) ;
## - cascades d'eau (water()) : sous un trou du toit, la pluie tombe sur le plancher, qui pourrit
##   (archétypes « water » : plancher affaibli, trou, planches manquantes), et si le plancher est
##   percé l'eau continue au niveau du dessous ; une fuite sans ciel ouvert tache et affaisse le
##   plafond du dessous ;
## - règles communes : jamais dans la cage d'escalier ni dans le dégagement d'une porte (porte
##   d'entrée comprise), pas deux dégâts sur la même zone d'un plancher (dessus et dessous), et
##   tout ce qui coupe le sol (trou, plancher affaibli) garde les portes de la pièce reliées pour un
##   marcheur de 0,4 m de rayon (PlacementArea.navigable, comme le mobilier) : un détour existe.

## Nombre de dégâts « age » : pièces × RATE × délabrement × mod(« damage »).
const RATE := 0.6
const MAX_BUDGET := 14
## Retrait minimal d'un dégât de sol depuis les axes des murs.
const WALL_MARGIN := 0.35


## Indication de cascade : un dégât tiré sous une arrivée d'eau.
class Hint:
	var level: int = 0
	var center := Vector2.ZERO
	## 0..1
	var amount: float = 1.0
	## La pluie tombe à ciel ouvert (sinon : fuite).
	var sky: bool = false


var ctx: HouseContext
var data := DamageData.new()
var rng: RandomNumberGenerator

var _zones: Dictionary = {} ## indice de dalle (niveau du plancher) -> Array[Rect2]
var _walls: Dictionary = {} ## HouseWall -> Array[Vector2] (u0, u1 occupés)
var _counts: Dictionary = {} ## id d'archétype -> nombre
var _tries: int = 0


func _init(p_ctx: HouseContext) -> void:
	ctx = p_ctx
	rng = ctx.rng("damage/plan")


func run() -> void:
	var h: HouseHistory = ctx.history
	var budget: int = mini(MAX_BUDGET, roundi(ctx.plan.room_count() * RATE * h.decay * h.mod(&"damage") * rng.randf_range(0.6, 1.3)))
	var pool: Array = []
	for a: DamageArchetype in DamageRegistry.all():
		if a.has_cause("age"):
			pool.append(a)
	for i: int in budget:
		var a: DamageArchetype = Archetype.pick(rng, pool, func(x: Archetype) -> float:
			var da: DamageArchetype = x
			return 0.0 if count(da) >= da.max_count else da.weight_for(h)) as DamageArchetype
		if a == null:
			break
		place(a, null)
		await ctx.step()


func count(a: DamageArchetype) -> int:
	return _counts.get(a.id, 0)


## Tente de placer un dégât de l'archétype (hint : cascade). Renvoie le dégât ou null.
func place(a: DamageArchetype, hint: Hint) -> DamageSite:
	if count(a) >= a.max_count:
		return null
	var kind: DamageKind = DamageRegistry.kind_of(a)
	_tries += 1
	var site: DamageSite = kind.plan(self, a, ctx.rng("damage/try/%d" % _tries), hint)
	if site == null:
		return null
	site.arch = a
	site.kind = kind
	site.seed = ctx.seed_for("damage/site/%d" % data.sites.size())
	site.cause = &"water" if hint != null else &"age"
	data.sites.append(site)
	_counts[a.id] = count(a) + 1
	if site.weak:
		data.weak.append(site)
	kind.apply(self, site)
	return site


## Arrivée d'eau sur le sol du niveau level (rect du plan) : zone mouillée, puis dégâts en cascade.
func water(level: int, rect: Rect2, amount: float, sky: bool) -> void:
	if amount < 0.1 or level < 0:
		return
	var zone := WetZone.make(level, rect.grow(0.25 if sky else 0.4), clampf(amount, 0.0, 1.0), &"sky" if sky else &"leak")
	ctx.wet_zones.append(zone)
	(data.sky if sky else data.leaks).append(zone)
	var hint := Hint.new()
	hint.level = level
	hint.center = rect.get_center()
	hint.amount = amount
	hint.sky = sky
	var chance: float = clampf(amount * (0.45 + ctx.history.decay * 0.5), 0.0, 0.95)
	if level > 0 and rng.randf() < chance:
		# Plancher pourri sous l'eau.
		var s: DamageSite = _cascade(DamageArchetype.Target.FLOOR, hint)
		if s != null and (s.open or s.weak) and sky:
			# Pas de flaque dessinée au-dessus d'un plancher qui s'ouvre (ou s'ouvrira).
			data.sky.erase(zone)
		if s != null and s.open and sky:
			water(level - 1, s.rect, amount * 0.8, true)
			return
	if level > 0:
		# L'eau traverse le plancher : fuite et plafond taché ou affaissé en dessous.
		var below: FloorPlan = ctx.plan.levels[level - 1]
		if below.room_at(hint.center) >= 0:
			var leak := WetZone.make(level - 1, Rect2(hint.center - Vector2(0.6, 0.6), Vector2(1.2, 1.2)), amount * 0.5, &"leak")
			ctx.wet_zones.append(leak)
			data.leaks.append(leak)
			var h2 := Hint.new()
			h2.level = level - 1
			h2.center = hint.center
			h2.amount = amount * 0.6
			if rng.randf() < chance * 0.8:
				_cascade(DamageArchetype.Target.CEILING, h2)


## Fuite sous un toit (tuiles manquantes) : plafond du niveau level et sol mouillé.
func roof_leak(level: int, rect: Rect2, amount: float) -> void:
	var zone := WetZone.make(level, rect.grow(0.3), clampf(amount * 0.6, 0.0, 1.0), &"leak")
	ctx.wet_zones.append(zone)
	data.leaks.append(zone)
	var hint := Hint.new()
	hint.level = level
	hint.center = rect.get_center()
	hint.amount = amount
	if rng.randf() < clampf(amount * (0.5 + ctx.history.decay * 0.5), 0.0, 0.95):
		_cascade(DamageArchetype.Target.CEILING, hint)


func _cascade(target: DamageArchetype.Target, hint: Hint) -> DamageSite:
	var pool: Array = []
	for a: DamageArchetype in DamageRegistry.all():
		if a.target == target and a.has_cause("water"):
			pool.append(a)
	var a: DamageArchetype = Archetype.pick(rng, pool, func(x: Archetype) -> float:
		var da: DamageArchetype = x
		return 0.0 if count(da) >= da.max_count else da.weight) as DamageArchetype
	return place(a, hint) if a != null else null


# ---------------------------------------------------------------------------
# Règles de placement communes
# ---------------------------------------------------------------------------

## La zone r de la dalle slab (plancher du niveau slab = plafond du niveau slab - 1) est libre.
func slab_free(slab: int, r: Rect2) -> bool:
	for z: Rect2 in _zones.get(slab, []):
		if z.intersects(r):
			return false
	return true


func claim_slab(slab: int, r: Rect2) -> void:
	if not _zones.has(slab):
		_zones[slab] = [] as Array[Rect2]
	(_zones[slab] as Array[Rect2]).append(r)


func wall_free(w: HouseWall, u0: float, u1: float) -> bool:
	for o: HousePlan.Opening in w.openings:
		if o.u1() + 0.3 > u0 and o.u0() - 0.3 < u1:
			return false
	for r: Vector2 in _walls.get(w, []):
		if r.y + 0.2 > u0 and r.x - 0.2 < u1:
			return false
	return true


func claim_wall(w: HouseWall, u0: float, u1: float) -> void:
	if not _walls.has(w):
		_walls[w] = [] as Array[Vector2]
	(_walls[w] as Array[Vector2]).append(Vector2(u0, u1))


## Pièce (id) qui contient r à WALL_MARGIN de ses murs, hors cage d'escalier ; -1 sinon.
func room_holding(level: int, r: Rect2, margin: float = WALL_MARGIN) -> int:
	var fp: FloorPlan = ctx.plan.levels[level]
	var id: int = fp.room_at(r.get_center())
	if id < 0:
		return -1
	var room: HousePlan.Room = fp.rooms[id]
	if room.type == HousePlan.RoomType.STAIRS or id == fp.stair_room:
		return -1
	return id if room.rect.grow(-margin).encloses(r) else -1


## Hors du dégagement des portes et de la cage d'escalier (avec une marge).
func clear_of_doors(level: int, r: Rect2) -> bool:
	var fp: FloorPlan = ctx.plan.levels[level]
	var g: Rect2 = r.grow(0.25)
	var box := AABB(Vector3(g.position.x, fp.floor_y - 0.1, g.position.y), Vector3(g.size.x, 0.6, g.size.y))
	var kinds: Array[StringName] = [&"door_clearance", &"stairs", &"breach"]
	return ctx.reservations.query(level, box, kinds).is_empty() \
		and not ctx.plan.cage.grow(0.6).intersects(r)


## Les portes de la pièce restent reliées si r devient infranchissable (trou, plancher affaibli).
func walk_ok(level: int, room_id: int, r: Rect2) -> bool:
	var fp: FloorPlan = ctx.plan.levels[level]
	var area: PlacementArea = FurnitureFeature.make_area(ctx, fp, fp.rooms[room_id])
	# Comme FurnitureFeature.make_area pour les trous déjà percés : marge de 0,1 m.
	area.add_hole(r.grow(0.1).intersection(area.inner))
	return area.navigable()


## Rectangle de taille size dans la pièce room (retrait margin), au hasard ou centré au plus près
## de center (cascade).
func rect_in_room(level: int, room_id: int, size: Vector2, rr: RandomNumberGenerator, center: Variant, margin: float = WALL_MARGIN) -> Rect2:
	var inner: Rect2 = ctx.plan.levels[level].rooms[room_id].rect.grow(-margin)
	if inner.size.x < size.x or inner.size.y < size.y:
		return Rect2()
	var lo: Vector2 = inner.position
	var hi: Vector2 = inner.end - size
	var p := Vector2(rr.randf_range(lo.x, hi.x), rr.randf_range(lo.y, hi.y))
	if center is Vector2:
		p = ((center as Vector2) - size * 0.5).clamp(lo, hi)
	return Rect2(p.snapped(Vector2(0.01, 0.01)), size.snapped(Vector2(0.01, 0.01)))


## Candidat de sol au niveau level (au hasard parmi ceux permis si level < 0) : niveau avec un
## niveau dessous, pièce à plancher de bois hors escalier, pièce du dessous unique sous le
## rectangle. blocks_walk : vérifie aussi l'accessibilité ; min_size : taille minimale gardée. Renvoie [niveau, pièce, rect, pièce
## du dessous] ou [] si rien ne convient après quelques essais.
func floor_spot(arch: DamageArchetype, rr: RandomNumberGenerator, hint: Hint, size: Vector2, blocks_walk: bool, landing: bool,
		min_size: Vector2 = Vector2.ZERO) -> Array:
	var levels: Array[int] = []
	for fp: FloorPlan in ctx.plan.levels:
		if fp.index > 0 and arch.allows_level(fp.kind) and (hint == null or hint.level == fp.index):
			levels.append(fp.index)
	if levels.is_empty():
		return []
	for attempt: int in 14:
		var li: int = levels[rr.randi_range(0, levels.size() - 1)]
		var fp: FloorPlan = ctx.plan.levels[li]
		var rid: int = fp.room_at(hint.center) if hint != null else rr.randi_range(0, fp.rooms.size() - 1)
		if rid < 0:
			return []
		var room: HousePlan.Room = fp.rooms[rid]
		if room.type == HousePlan.RoomType.STAIRS or ctx.floors[room.uid].surface != &"wood":
			if hint != null:
				return []
			continue
		var s: Vector2 = size if attempt < 7 else (size * 0.8).max(min_size)
		var center: Variant = null
		if hint != null:
			center = hint.center + Vector2(rr.randf_range(-0.4, 0.4), rr.randf_range(-0.4, 0.4)) * (1.0 if attempt > 0 else 0.0)
		var r: Rect2 = rect_in_room(li, rid, s, rr, center)
		if not r.has_area() or room_holding(li, r) != rid:
			continue
		var bid: int = room_holding(li - 1, r, 0.2)
		if bid < 0:
			continue
		if not slab_free(li, r.grow(0.3)) or not clear_of_doors(li, r):
			continue
		if landing and not slab_free(li - 1, r.grow(0.4)):
			continue
		if blocks_walk and not walk_ok(li, rid, r):
			continue
		return [li, rid, r, bid]
	return []


## Candidat de plafond au niveau level : pièce hors escalier, et au-dessus soit le plancher du
## niveau suivant (en entier), soit le comble. Renvoie [niveau, pièce, rect, comble (bool),
## y du dessous des planches du dessus] ou [].
func ceiling_spot(arch: DamageArchetype, rr: RandomNumberGenerator, hint: Hint, size: Vector2) -> Array:
	var levels: Array[int] = []
	for fp: FloorPlan in ctx.plan.levels:
		if arch.allows_level(fp.kind) and (hint == null or hint.level == fp.index):
			levels.append(fp.index)
	if levels.is_empty():
		return []
	for attempt: int in 12:
		var li: int = levels[rr.randi_range(0, levels.size() - 1)]
		var fp: FloorPlan = ctx.plan.levels[li]
		var rid: int = fp.room_at(hint.center) if hint != null else rr.randi_range(0, fp.rooms.size() - 1)
		if rid < 0:
			return []
		if fp.rooms[rid].type == HousePlan.RoomType.STAIRS:
			if hint != null:
				return []
			continue
		var center: Variant = hint.center if hint != null else null
		var r: Rect2 = rect_in_room(li, rid, size if attempt < 6 else size * 0.75, rr, center, 0.3)
		if not r.has_area() or room_holding(li, r, 0.3) != rid:
			continue
		if not slab_free(li + 1, r.grow(0.3)):
			continue
		var attic: bool = true
		var top_y: float = fp.ceiling_y() + 0.18
		if li + 1 < ctx.plan.levels.size():
			var up: FloorPlan = ctx.plan.levels[li + 1]
			var n_in: int = 0
			for c: Vector2 in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
				n_in += 1 if up.is_inside(c) else 0
			if n_in == 4:
				attic = false
				top_y = up.floor_y - 0.025
				# Le plancher du dessus doit être plein là (pas la trémie, pas un autre trou).
				var uid_room: int = up.room_at(r.get_center())
				if uid_room < 0 or up.rooms[uid_room].type == HousePlan.RoomType.STAIRS:
					continue
			elif n_in > 0:
				continue
		return [li, rid, r, attic, top_y]
	return []


## Candidat sur un mur : niveau permis, mur intérieur et / ou extérieur, portion libre de largeur
## size.x (loin des ouvertures, des coins et des autres dégâts), même pièce de chaque côté sur
## toute la portion, aucune cage d'escalier. Renvoie [mur, u0, u1, y0, y1] (y depuis le
## plancher) ou [].
func wall_spot(arch: DamageArchetype, rr: RandomNumberGenerator, size: Vector2, interior: bool, exterior: bool,
		basement_exterior: bool, y0_range: Vector2) -> Array:
	var cands: Array[HouseWall] = []
	for w: HouseWall in ctx.walls:
		if not arch.allows_level(w.fp.kind):
			continue
		if w.exterior() and (not exterior or (w.fp.kind == FloorPlan.Kind.BASEMENT and not basement_exterior)):
			continue
		if not w.exterior() and not interior:
			continue
		cands.append(w)
	if cands.is_empty():
		return []
	for attempt: int in 14:
		var w: HouseWall = cands[rr.randi_range(0, cands.size() - 1)]
		var width: float = size.x if attempt < 7 else size.x * 0.7
		var a: float = w.line.a + 0.35
		var b: float = w.line.b - 0.35 - width
		if b <= a:
			continue
		var u0: float = snappedf(rr.randf_range(a, b), 0.01)
		var u1: float = u0 + width
		if not wall_free(w, u0, u1):
			continue
		var ok: bool = true
		for side: int in 2:
			var ra: int = w.room_at(side, u0 + 0.02)
			if ra != w.room_at(side, u1 - 0.02):
				ok = false
			elif ra >= 0 and (w.fp.rooms[ra].type == HousePlan.RoomType.STAIRS or ra == w.fp.stair_room):
				ok = false
		if not ok:
			continue
		var y0: float = rr.randf_range(y0_range.x, y0_range.y)
		var y1: float = minf(y0 + size.y, w.fp.wall_height - 0.15)
		if y1 - y0 < 0.3:
			continue
		return [w, u0, u1, y0, y1]
	return []
