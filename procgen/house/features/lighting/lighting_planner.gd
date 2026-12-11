class_name LightingPlanner
extends RefCounted
## Décisions de l'éclairage d'une maison (données seulement, appelé par la feature lighting) :
## - un circuit principal par pièce : plafonnier, suspension, ampoule sur fil, tube, lustre ou
##   appliques, choisis parmi les LightFixture cohérents avec la pièce, le style, la richesse et la
##   hauteur sous plafond ; interrupteur mural près de la porte par laquelle on arrive dans la pièce
##   (parcours depuis l'entrée), côté poignée, à 1,1 m ; un seul style d'interrupteur par maison
##   (époque), un style utilitaire en cave et au grenier ;
## - parfois une lampe (de chevet, de bureau, lampadaire) avec son propre interrupteur ;
## - un comportement (LightBehaviour) par circuit, tiré selon l'état de la maison (histoire :
##   light_working, délabrement, humidité de la pièce).
## Réservations : &"switch" (devant l'interrupteur, du sol à 1,3 m) et &"light" (appliques,
## lampadaire) pour que le mobilier et le décor les laissent libres.

## Hauteur du centre de l'interrupteur au-dessus du sol.
const SWITCH_Y := 1.1
## Largeur du chambranle (feature openings) et écart entre chambranle et plaque.
const TRIM := 0.07
const SWITCH_GAP := 0.12
## Chance d'une lampe par pièce (catalog_room), sauf param « lighting/lamp_chance » de l'archétype.
const LAMP_CHANCE: Dictionary = {&"bedroom": 0.65, &"living": 0.5, &"study": 0.75, &"hall": 0.15, &"dining": 0.1}
## Chance d'un circuit principal (sauf param « lighting/main_chance ») : toutes les pièces.
const MAIN_CHANCE := 1.0
const UTILITY_ROOMS: Array[StringName] = [&"cellar", &"attic"]
## Pièce longue : deux luminaires au plafond sur le circuit.
const PAIR_LENGTH := 5.0
## Taille de lampadaire (emprise et hauteur).
const FLOOR_LAMP_SIZE := Vector3(0.36, 1.62, 0.36)

var ctx: HouseContext
var circuits: Array[LightCircuit] = []
var _rng: RandomNumberGenerator
var _brng: RandomNumberGenerator
var _fixtures: Array[LightFixture] = []
var _behaviours: Array[LightBehaviour] = []
var _switch_main: LightSwitchStyle
var _switch_utility: LightSwitchStyle
var _health: float = 1.0


func _init(p_ctx: HouseContext) -> void:
	ctx = p_ctx
	_rng = ctx.rng("lighting/plan")
	_brng = ctx.rng("lighting/behaviour")
	_fixtures = LightingRegistry.fixtures()
	_behaviours = LightingRegistry.behaviours()
	_switch_main = _pick_switch(false)
	_switch_utility = _pick_switch(true)
	if _switch_utility == null:
		_switch_utility = _switch_main
	_health = house_health(ctx)


## Santé de l'installation électrique (0 ruinée .. 1 saine) : histoire et délabrement.
static func house_health(c: HouseContext) -> float:
	return clampf(c.history.mod(&"light_working") * (1.0 - 0.75 * c.history.decay), 0.02, 1.0)


func _pick_switch(utility: bool) -> LightSwitchStyle:
	var pool: Array = []
	for s: LightSwitchStyle in LightingRegistry.switches():
		if s.accepts(ctx.style.era, ctx.style.id) and (not utility or s.utility):
			pool.append(s)
	if pool.is_empty() and not utility:
		pool = LightingRegistry.switches()
	return Archetype.pick(_rng, pool) as LightSwitchStyle


## Planifie les circuits d'un niveau.
func plan_level(fp: FloorPlan) -> void:
	var arrivals: Dictionary = _arrivals(fp)
	for room: HousePlan.Room in fp.rooms:
		var arch: RoomArchetype = ctx.archetype_of(room)
		var croom: StringName = arch.catalog_room if arch != null else &"any"
		var area: PlacementArea = FurnitureFeature.make_area(ctx, fp, room)
		var main_chance: float = float(arch.param("lighting/main_chance", MAIN_CHANCE)) if arch != null else MAIN_CHANCE
		if _rng.randf() < main_chance:
			_main_circuit(fp, room, croom, area, arrivals.get(room.id, null) as HousePlan.Opening)
		var lamp_chance: float = float(arch.param("lighting/lamp_chance", LAMP_CHANCE.get(croom, 0.0))) if arch != null else 0.0
		lamp_chance *= lerpf(0.6, 1.3, ctx.history.wealth)
		if room.type != HousePlan.RoomType.STAIRS and _rng.randf() < lamp_chance:
			_lamp_circuit(fp, room, croom, area)


# --- Circuit principal -------------------------------------------------------------------

func _main_circuit(fp: FloorPlan, room: HousePlan.Room, croom: StringName, area: PlacementArea, arrival: HousePlan.Opening) -> void:
	var region: SurfaceRegion = ctx.ceilings[room.uid]
	var clearance: float = region.y - fp.floor_y
	var stairs: bool = room.type == HousePlan.RoomType.STAIRS
	var pool: Array = _candidates(croom, clearance, stairs, false)
	if pool.is_empty():
		pool = _candidates(&"", clearance, stairs, false)
	var fx: LightFixture = Archetype.pick(_rng, pool) as LightFixture
	if fx == null or region.rects().is_empty():
		return
	var c := _new_circuit(fp, room, &"main")
	if fx.mount == LightFixture.Mount.WALL:
		_place_sconces(c, fx, fp, area)
		if c.fixtures.is_empty():
			# Pas de mur libre : un luminaire au plafond à la place.
			pool = _candidates(croom, clearance, stairs, false, LightFixture.Mount.CEILING)
			fx = Archetype.pick(_rng, pool) as LightFixture
			if fx == null:
				return
	if c.fixtures.is_empty():
		_place_ceiling(c, fx, fp, room, area, region, stairs)
	if c.fixtures.is_empty():
		return
	if not fx.own_switch:
		c.wall_switch = _place_switch(fp, room, area, arrival, croom)
		if c.wall_switch == null:
			return
	_finish(c, croom)


## Luminaires acceptés (mount_only >= 0 : ce montage seulement).
func _candidates(croom: StringName, clearance: float, stairs: bool, lamps: bool, mount_only: int = -1) -> Array:
	var out: Array = []
	for fx: LightFixture in _fixtures:
		if fx.is_lamp() != lamps or (mount_only >= 0 and fx.mount != mount_only):
			continue
		if stairs and (fx.mount != LightFixture.Mount.CEILING or not fx.model.begins_with("proc:") or fx.kind == &"tube"):
			continue
		var h: float = LightingModels.hang_height(fx, fx.drop.x) if fx.mount == LightFixture.Mount.CEILING else 0.0
		if fx.accepts(croom, ctx.style.id, ctx.history.wealth, clearance, h):
			out.append(fx)
	return out


func _place_ceiling(c: LightCircuit, fx: LightFixture, fp: FloorPlan, room: HousePlan.Room, area: PlacementArea,
		region: SurfaceRegion, stairs: bool) -> void:
	var inner: Rect2 = area.inner
	var long_x: bool = inner.size.x >= inner.size.y
	var length: float = inner.size.x if long_x else inner.size.y
	var pts: Array[Vector2] = [inner.get_center()]
	if fx.allow_pair and length > PAIR_LENGTH:
		var a: Vector2 = inner.position + (Vector2(inner.size.x * 0.25, inner.size.y * 0.5) if long_x else Vector2(inner.size.x * 0.5, inner.size.y * 0.25))
		var b: Vector2 = inner.position + (Vector2(inner.size.x * 0.75, inner.size.y * 0.5) if long_x else Vector2(inner.size.x * 0.5, inner.size.y * 0.75))
		pts = [a, b]
	var clearance: float = region.y - fp.floor_y
	var base_h: float = LightingModels.hang_height(fx, 0.0)
	var max_drop: float = maxf(clearance - fx.min_clearance - base_h, 0.0)
	var drop: float = minf(_rng.randf_range(fx.drop.x, fx.drop.y), max_drop)
	if stairs:
		drop = minf(drop, 0.2)
	var yaw: float = (0.0 if long_x else PI * 0.5) if fx.kind == &"tube" else _rng.randf_range(-PI, PI)
	for p0: Vector2 in pts:
		var p: Vector2 = _on_ceiling(region, p0)
		if is_nan(p.x):
			continue
		var f := LightCircuit.Fixture.new()
		f.arch = fx
		f.drop = drop
		f.xf = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, region.y, p.y))
		_finish_fixture(f)
		c.fixtures.append(f)
		var h: float = LightingModels.hang_height(fx, drop)
		ctx.reservations.reserve(fp.index, room.id, AABB(Vector3(p.x - 0.3, region.y - h, p.y - 0.3), Vector3(0.6, h, 0.6)), &"lighting", &"light")


## Point du plafond (hors trous) le plus proche de p ; NAN si aucun.
func _on_ceiling(region: SurfaceRegion, p: Vector2) -> Vector2:
	if region.has_point(p) and _hole_margin(region, p) > 0.35:
		return p
	var best := Vector2(NAN, NAN)
	var best_d: float = INF
	for r: Rect2 in region.rects():
		if r.size.x < 0.8 or r.size.y < 0.8:
			continue
		var q: Vector2 = r.get_center()
		var d: float = q.distance_to(p)
		if d < best_d:
			best_d = d
			best = q
	return best


static func _hole_margin(region: SurfaceRegion, p: Vector2) -> float:
	var m: float = INF
	for h: Rect2 in region.holes:
		var dx: float = maxf(maxf(h.position.x - p.x, p.x - h.end.x), 0.0)
		var dz: float = maxf(maxf(h.position.y - p.y, p.y - h.end.y), 0.0)
		m = minf(m, Vector2(dx, dz).length())
	return m


func _place_sconces(c: LightCircuit, fx: LightFixture, fp: FloorPlan, area: PlacementArea) -> void:
	var side: int = area.longest_free_side(_rng)
	var rr: Vector2 = area.side_range(side)
	var length: float = rr.y - rr.x
	var us: Array[float] = [(rr.x + rr.y) * 0.5]
	if fx.allow_pair and length > 3.2:
		us = [rr.x + length * 0.3, rr.x + length * 0.7]
	var h: float = _rng.randf_range(fx.mount_height.x, fx.mount_height.y)
	var size := Vector3(0.3, 0.4, 0.25)
	var n2: Vector2 = PlacementArea.side_normal(side)
	var n := Vector3(n2.x, 0.0, n2.y)
	for u: float in us:
		if not area.can_mount(side, u, size):
			continue
		var p: Vector2 = area.wall_point(side, u, 0.0)
		var f := LightCircuit.Fixture.new()
		f.arch = fx
		f.xf = Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), Vector3(p.x, fp.floor_y + h, p.y))
		_finish_fixture(f)
		c.fixtures.append(f)
		var pl := Placement.new()
		pl.mounted = true
		pl.side = side
		pl.u = u
		pl.mount_height = h
		area.commit(pl, size, false)
		var strip: Rect2 = area.zone(side, u - 0.25, u + 0.25, 0.5)
		ctx.reservations.reserve_rect(fp.index, c.room, strip, fp.floor_y, fp.floor_y + h + 0.3, &"lighting", &"light")


# --- Interrupteur mural ------------------------------------------------------------------

## Interrupteur près de la porte d'arrivée (côté poignée, sinon côté gonds), sinon d'une autre
## ouverture de la pièce. null si aucun emplacement libre.
func _place_switch(fp: FloorPlan, room: HousePlan.Room, area: PlacementArea, arrival: HousePlan.Opening, croom: StringName) -> LightCircuit.Switch:
	var style: LightSwitchStyle = _switch_utility if UTILITY_ROOMS.has(croom) else _switch_main
	var order: Array[HousePlan.Opening] = []
	if arrival != null:
		order.append(arrival)
	for o: HousePlan.Opening in fp.openings:
		if o.is_door() and o != arrival and (o.room_a == room.id or o.room_b == room.id):
			order.append(o)
	for o: HousePlan.Opening in order:
		var w: HouseWall = _wall_of(fp.index, o)
		if w == null:
			continue
		var side: int = -1
		for s: int in 2:
			if w.room_at(s, o.center) == room.id:
				side = s
		if side < 0:
			continue
		for d: float in [-o.hinge, o.hinge]:
			var u: float = o.center + d * (o.width * 0.5 + TRIM + SWITCH_GAP)
			if not _switch_spot_ok(fp, w, side, u, room, area):
				continue
			var sw := LightCircuit.Switch.new()
			sw.style = style
			sw.opening = o
			var n: Vector3 = w.normal(side)
			var pos: Vector3 = w.point(u, w.face_p(side), fp.floor_y + SWITCH_Y)
			sw.xf = Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), pos)
			if style.conduit_chance > 0.0 and _rng.randf() < style.conduit_chance:
				sw.conduit_top = ctx.ceilings[room.uid].y
			var foot: Vector2 = Vector2(pos.x, pos.z) + Vector2(n.x, n.z) * 0.17
			var half := Vector2(0.17, 0.17)
			ctx.reservations.reserve_rect(fp.index, room.id, Rect2(foot - half, half * 2.0), fp.floor_y, fp.floor_y + 1.3, &"lighting", &"switch")
			return sw
	return null


func _switch_spot_ok(fp: FloorPlan, w: HouseWall, side: int, u: float, room: HousePlan.Room, area: PlacementArea) -> bool:
	var rr: Vector2 = Vector2(area.inner.position.x, area.inner.end.x) if w.along_x() else Vector2(area.inner.position.y, area.inner.end.y)
	if u - 0.07 < rr.x or u + 0.07 > rr.y:
		return false
	if w.room_at(side, u - 0.06) != room.id or w.room_at(side, u + 0.06) != room.id:
		return false
	for o: HousePlan.Opening in w.openings:
		if o.u1() + TRIM > u - 0.06 and o.u0() - TRIM < u + 0.06:
			return false
	var p: Vector3 = w.point(u, w.face_p(side), fp.floor_y + SWITCH_Y)
	var probe := AABB(p - Vector3(0.1, 0.1, 0.1), Vector3(0.2, 0.2, 0.2))
	var kinds: Array[StringName] = [&"switch", &"light"]
	return ctx.reservations.query(fp.index, probe, kinds).is_empty()


func _wall_of(level: int, o: HousePlan.Opening) -> HouseWall:
	for w: HouseWall in ctx.walls_of(level):
		if w.openings.has(o):
			return w
	return null


## Ouverture par laquelle on arrive dans chaque pièce (parcours en largeur depuis l'entrée, ou
## depuis la cage d'escalier aux autres niveaux) : id de pièce -> Opening.
func _arrivals(fp: FloorPlan) -> Dictionary:
	var out: Dictionary = {}
	var start: int = fp.entrance_room if fp.kind == FloorPlan.Kind.GROUND else fp.stair_room
	if start < 0 or start >= fp.rooms.size():
		start = 0
	if fp.kind == FloorPlan.Kind.GROUND:
		var fd: HousePlan.Opening = fp.front_door()
		if fd != null:
			out[start] = fd
	var seen: Dictionary = {start: true}
	var queue: Array[int] = [start]
	while not queue.is_empty():
		var r: int = queue.pop_front()
		for o: HousePlan.Opening in fp.openings:
			if not o.is_door():
				continue
			var other: int = -2
			if o.room_a == r:
				other = o.room_b
			elif o.room_b == r:
				other = o.room_a
			if other < 0 or seen.has(other):
				continue
			seen[other] = true
			out[other] = o
			queue.append(other)
	return out


# --- Lampes ------------------------------------------------------------------------------

func _lamp_circuit(fp: FloorPlan, room: HousePlan.Room, croom: StringName, area: PlacementArea) -> void:
	var fx: LightFixture = Archetype.pick(_rng, _candidates(croom, 99.0, false, true)) as LightFixture
	if fx == null:
		return
	var c := _new_circuit(fp, room, &"lamp")
	var f := LightCircuit.Fixture.new()
	f.arch = fx
	if fx.mount == LightFixture.Mount.FLOOR:
		var p: Placement = InCornerRule.new().find(area, FLOOR_LAMP_SIZE, true, _rng)
		if p == null:
			return
		area.commit(p, FLOOR_LAMP_SIZE, true)
		f.xf = Transform3D(Basis(Vector3.UP, _rng.randf_range(-PI, PI)), Vector3(p.center.x, fp.floor_y, p.center.y))
		ctx.reservations.reserve_rect(fp.index, room.id, p.foot.grow(0.05), fp.floor_y, fp.floor_y + FLOOR_LAMP_SIZE.y, &"lighting", &"light")
	else:
		# Lampe posée : sa place sur un meuble est résolue après le mobilier (resolve_lamps).
		f.placed = false
	_finish_fixture(f)
	c.fixtures.append(f)
	_finish(c, croom)


## Pose les lampes sur les plateaux du mobilier (ctx.surfaces). À appeler après tous les plan().
## Préfère les tables de chevet, bureaux, commodes. Les lampes sans plateau restent non posées.
static func resolve_lamps(c: HouseContext, list: Array[LightCircuit]) -> void:
	const PREFER: PackedStringArray = ["nightstand", "desk", "table", "drawers", "cabinet", "storage"]
	for lc: LightCircuit in list:
		for f: LightCircuit.Fixture in lc.fixtures:
			if f.placed or f.arch.mount != LightFixture.Mount.SURFACE:
				continue
			var rng: RandomNumberGenerator = c.rng("lighting/lamp/%d" % lc.id)
			var fp: FloorPlan = c.plan.levels[lc.level]
			var best: HouseSurface = null
			var best_score: float = -INF
			for s: HouseSurface in c.surfaces:
				if s.level != lc.level or s.room != lc.room or s.rect.size.x < 0.3 or s.rect.size.y < 0.3:
					continue
				if s.y - fp.floor_y > 1.25 or s.y - fp.floor_y < 0.35:
					continue
				var score: float = rng.randf() * 0.5
				for k: int in PREFER.size():
					if String(s.owner).contains(PREFER[k]):
						score += float(PREFER.size() - k)
						break
				if score > best_score:
					best_score = score
					best = s
			if best == null:
				continue
			var r: Rect2 = best.rect.grow(-0.14)
			if r.size.x < 0.0 or r.size.y < 0.0:
				r = Rect2(best.rect.get_center(), Vector2.ZERO)
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			f.xf = Transform3D(Basis(Vector3.UP, rng.randf_range(-PI, PI)), Vector3(p.x, best.y, p.y))
			f.placed = true
			_finish_fixture(f)
			c.reservations.reserve(lc.level, lc.room, AABB(Vector3(p.x - 0.17, best.y, p.y - 0.17), Vector3(0.34, 0.5, 0.34)), &"lighting", &"light")


# --- Commun ------------------------------------------------------------------------------

func _new_circuit(fp: FloorPlan, room: HousePlan.Room, role: StringName) -> LightCircuit:
	var c := LightCircuit.new()
	c.level = fp.index
	c.room = room.id
	c.room_uid = room.uid
	c.role = role
	return c


## Position de la source et variante de l'ampoule d'un luminaire posé.
static func _finish_fixture(f: LightCircuit.Fixture) -> void:
	var fx: LightFixture = f.arch
	var local: Vector3 = fx.light_offset
	if is_nan(local.x):
		local = LightingModels.procedural_light(StringName(fx.model.substr(5)), f.drop) if fx.model.begins_with("proc:") \
				else LightingModels.catalog_light(fx)
	f.light_pos = f.xf * local


## Comportement, variante d'ampoule, graine ; ajoute le circuit.
func _finish(c: LightCircuit, croom: StringName) -> void:
	c.id = circuits.size()
	c.circuit_seed = ctx.seed_for("lighting/circuit/%d" % c.id)
	var fp: FloorPlan = ctx.plan.levels[c.level]
	var wet: float = ctx.wetness_at(c.level, fp.rooms[c.room].rect.get_center())
	var health: float = _health * (1.0 - 0.35 * wet) * (0.85 if UTILITY_ROOMS.has(croom) else 1.0)
	var kind: StringName = c.fixtures[0].arch.kind
	c.behaviour = Archetype.pick(_brng, _behaviours, func(a: Archetype) -> float: return (a as LightBehaviour).weight_for(health, kind)) as LightBehaviour
	if c.behaviour == null:
		c.behaviour = _behaviours[0]
	for f: LightCircuit.Fixture in c.fixtures:
		var warm: float = _rng.randf_range(-0.06, 0.06)
		f.color = Color(f.arch.color.r, clampf(f.arch.color.g + warm * 0.6, 0.0, 1.0), clampf(f.arch.color.b + warm, 0.0, 1.0))
		f.energy = f.arch.energy * _rng.randf_range(0.85, 1.15)
	circuits.append(c)
