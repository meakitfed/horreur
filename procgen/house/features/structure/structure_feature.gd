extends HouseFeature
## Structure : murs (HouseWall) avec leurs ouvertures et segments, régions de sol et de plafond
## par pièce (trémies percées), pans de toit, portes (côté des gonds, sens d'ouverture),
## réservations de base (dégagement des portes, devant des fenêtres, cage d'escalier) et zones
## mouillées (pièces humides, sous-sol, inondation).

const DOOR_CLEAR := 1.0
const EAVE := 0.4


func id() -> StringName:
	return &"structure"


func plan(ctx: HouseContext) -> void:
	var p: HousePlan = ctx.plan
	var rng: RandomNumberGenerator = ctx.rng("structure/plan")
	for fp: FloorPlan in p.levels:
		for o: HousePlan.Opening in fp.openings:
			o.level = fp.index
			if o.is_door():
				_orient_door(fp, o, rng)
				ctx.doors.append(o)
			else:
				ctx.windows.append(o)
		for wl: HousePlan.WallLine in fp.walls:
			var w := HouseWall.new()
			w.level = fp.index
			w.fp = fp
			w.line = wl
			w.openings = _openings_on(fp, wl)
			w.build_segments()
			ctx.walls.append(w)
		_regions(ctx, fp)
		_reserve(ctx, fp)
	_roofs(ctx)
	_wet(ctx)


func _openings_on(fp: FloorPlan, wl: HousePlan.WallLine) -> Array[HousePlan.Opening]:
	var out: Array[HousePlan.Opening] = []
	for o: HousePlan.Opening in fp.openings:
		if o.along_x != wl.along_x or absf(o.line - wl.line) > HousePlan.EPS:
			continue
		if o.center < wl.a or o.center > wl.b:
			continue
		var ext_opening: bool = o.room_b < 0
		if ext_opening != wl.exterior:
			continue
		if ext_opening and not is_equal_approx(o.outward, wl.outward):
			continue
		out.append(o)
	return out


## Sens d'ouverture : vers l'intérieur pour une porte extérieure ; sinon vers la pièce qui n'est
## pas un lieu de passage. Gonds du côté du coin de pièce le plus proche (le battant se rabat
## contre le mur), au hasard à égalité.
func _orient_door(fp: FloorPlan, o: HousePlan.Opening, rng: RandomNumberGenerator) -> void:
	var into: int = o.room_a
	if o.room_b >= 0:
		var passage: Array = [HousePlan.RoomType.HALL, HousePlan.RoomType.CORRIDOR, HousePlan.RoomType.STAIRS]
		var a_pass: bool = passage.has(fp.rooms[o.room_a].type)
		var b_pass: bool = passage.has(fp.rooms[o.room_b].type)
		if a_pass and not b_pass:
			into = o.room_b
		elif a_pass == b_pass and rng.randf() < 0.5:
			into = o.room_b
	o.room_swing = into
	var r: Rect2 = fp.rooms[into].rect
	var c: float = r.get_center().y if o.along_x else r.get_center().x
	o.swing = 1.0 if c > o.line else -1.0
	var lo: float = r.position.x if o.along_x else r.position.y
	var hi: float = r.end.x if o.along_x else r.end.y
	var d_lo: float = o.u0() - lo
	var d_hi: float = hi - o.u1()
	if absf(d_lo - d_hi) < 0.3:
		o.hinge = -1.0 if rng.randf() < 0.5 else 1.0
	else:
		o.hinge = -1.0 if d_lo < d_hi else 1.0


## Sol et plafond de chaque pièce (Room.uid), percés de la trémie de l'escalier.
func _regions(ctx: HouseContext, fp: FloorPlan) -> void:
	var p: HousePlan = ctx.plan
	var above: FloorPlan = p.levels[fp.index + 1] if fp.index + 1 < p.levels.size() else null
	for room: HousePlan.Room in fp.rooms:
		var f := SurfaceRegion.new()
		f.kind = SurfaceRegion.Kind.FLOOR
		f.level = fp.index
		f.room_uid = room.uid
		f.y = fp.floor_y
		f.base = [room.rect]
		f.material = ctx.palette.room_floors[room.uid]
		f.surface = ctx.palette.room_surfaces[room.uid]
		if room.id == fp.stair_room and fp.hole.has_area():
			f.add_hole(fp.hole)
		var c := SurfaceRegion.new()
		c.kind = SurfaceRegion.Kind.CEILING
		c.level = fp.index
		c.room_uid = room.uid
		c.y = fp.ceiling_y()
		c.base = [room.rect]
		c.material = ctx.palette.foundation if fp.kind == FloorPlan.Kind.BASEMENT else ctx.palette.ceiling
		if above != null and room.id == fp.stair_room and above.hole.has_area():
			c.add_hole(above.hole)
		while ctx.floors.size() <= room.uid:
			ctx.floors.append(null)
			ctx.ceilings.append(null)
		ctx.floors[room.uid] = f
		ctx.ceilings[room.uid] = c


## Réservations de base d'un niveau : dégagement des portes, devant des fenêtres, cage.
func _reserve(ctx: HouseContext, fp: FloorPlan) -> void:
	var res: HouseReservations = ctx.reservations
	for o: HousePlan.Opening in fp.openings:
		for rid: int in [o.room_a, o.room_b]:
			if rid < 0:
				continue
			var r: Rect2 = fp.rooms[rid].rect
			var c: float = r.get_center().y if o.along_x else r.get_center().x
			var s: float = 1.0 if c > o.line else -1.0
			var depth: float = DOOR_CLEAR if o.is_door() else 0.5
			var u0: float = o.u0() - (0.2 if o.is_door() else 0.1)
			var u1: float = o.u1() + (0.2 if o.is_door() else 0.1)
			var a: float = o.line
			var b: float = o.line + s * depth
			var rect := Rect2(u0, minf(a, b), u1 - u0, absf(b - a)) if o.along_x else Rect2(minf(a, b), u0, absf(b - a), u1 - u0)
			var y0: float = fp.floor_y + (0.0 if o.is_door() else o.bottom)
			res.reserve_rect(fp.index, rid, rect, y0, fp.floor_y + o.top, &"structure", &"door_clearance" if o.is_door() else &"window")
	if fp.stair_room >= 0:
		res.reserve_rect(fp.index, fp.stair_room, ctx.plan.cage, fp.floor_y, fp.ceiling_y(), &"structure", &"stairs")


## Deux pans par bloc de toit : x le long du faîtage, y depuis le faîtage vers l'égout.
func _roofs(ctx: HouseContext) -> void:
	var p: HousePlan = ctx.plan
	for i: int in p.roofs.size():
		var rb: HousePlan.RoofBlock = p.roofs[i]
		var r: Rect2 = rb.rect
		var half: float = (r.size.y if rb.ridge_along_x else r.size.x) * 0.5
		var lo: float = r.position.x if rb.ridge_along_x else r.position.y
		var hi: float = r.end.x if rb.ridge_along_x else r.end.y
		for side: float in [-1.0, 1.0]:
			var s := SurfaceRegion.new()
			s.kind = SurfaceRegion.Kind.ROOF
			s.level = p.levels.size() - 1
			s.roof_block = i
			s.roof_side = side
			s.half = half
			s.eave = EAVE
			s.material = ctx.palette.roof
			s.base = [Rect2(lo - 1.0 - rb.extension, 0.0, hi - lo + 2.0 + rb.extension * 2.0, half + EAVE)]
			ctx.roofs.append(s)


## Zones mouillées : pièces humides (archétype), sous-sol, inondation (histoire).
func _wet(ctx: HouseContext) -> void:
	var wet_mult: float = ctx.history.mod(&"wet")
	for fp: FloorPlan in ctx.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			var arch: RoomArchetype = ctx.archetype_of(room)
			var w: float = arch.wet if arch != null else 0.0
			if fp.kind == FloorPlan.Kind.BASEMENT:
				w = maxf(w, 0.5)
			if w > 0.0:
				ctx.wet_zones.append(WetZone.make(fp.index, room.rect, clampf(w * wet_mult, 0.0, 1.0), &"basement" if fp.kind == FloorPlan.Kind.BASEMENT else &"room"))
	var flood: float = ctx.history.value(&"flood_level")
	if flood > 0.0 and ctx.plan.basement != HousePlan.Basement.NONE:
		for r: Rect2 in ctx.plan.levels[0].footprint:
			ctx.wet_zones.append(WetZone.make(0, r, 1.0, &"flood"))
