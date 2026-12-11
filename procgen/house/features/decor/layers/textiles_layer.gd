extends DecorLayer
## Textiles : tapis (sous l'ensemble de meubles ou au milieu de la pièce, jamais dans le
## dégagement d'une porte ni sur un trou) et rideaux aux fenêtres (sur tringle, ouverts, tirés,
## déchirés ou décrochés et tombés au sol). Tissus et tapis du catalogue (anti-répétition).

const ROD_DEPTH := 0.13
const PLEAT_DEPTH := 0.1


func id() -> StringName:
	return &"textiles"


func plan_room(job: DecorJob) -> void:
	var rng: RandomNumberGenerator = job.rng_for(id())
	if rng.randf() < clampf(job.decor.rug_chance * job.mult(&"rug"), 0.0, 1.0):
		_rug(job, rng)
	if rng.randf() < clampf(job.decor.curtain_chance * job.mult(&"curtain"), 0.0, 1.0):
		_curtains(job, rng)


func _rug(job: DecorJob, rng: RandomNumberGenerator) -> void:
	var weights: Dictionary = {}
	for e: AssetEntry in job.ctx.catalog.query(&"carpet", PackedStringArray(), PackedStringArray(["room:" + String(job.catalog_room)])):
		weights[StringName("@rug|" + String(e.id))] = job._style_factor(e)
	if weights.is_empty():
		for id_s: String in DecorMeshes.carpet_ids():
			weights[StringName("@rug|" + id_s)] = 1.0
	var area: PlacementArea = job.area
	var inner: Rect2 = area.inner.grow(-0.35)
	if inner.size.x < 1.0 or inner.size.y < 0.8:
		return
	# Centre : celui de l'ensemble des meubles solides, sinon de la pièce.
	var c: Vector2 = inner.get_center()
	if not area.solids.is_empty():
		var acc := Vector2.ZERO
		for s: Rect2 in area.solids:
			acc += s.get_center()
		c = c.lerp(acc / area.solids.size(), 0.5)
	var key: StringName = job.pick(rng, weights)
	for attempt: int in 12:
		var w: float = clampf(rng.randf_range(1.2, 2.6), 0.8, inner.size.x)
		var d: float = clampf(rng.randf_range(0.8, 1.8), 0.6, inner.size.y)
		var p: Vector2 = c + Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)) * float(attempt) * 0.3
		var r := Rect2(p - Vector2(w, d) * 0.5, Vector2(w, d))
		r.position = r.position.clamp(inner.position, inner.end - r.size)
		if not _rug_ok(job, r):
			continue
		var it := DecorItem.new()
		it.key = key
		var jitter: float = rng.randf_range(-0.03, 0.03)
		it.xf = Transform3D(Basis(Vector3.UP, jitter) * Basis.from_scale(Vector3(w, DecorJob.RUG_T, d)), Vector3(r.get_center().x, job.fp.floor_y, r.get_center().y))
		it.box = AABB(Vector3(r.position.x, job.fp.floor_y, r.position.y), Vector3(w, DecorJob.RUG_T, d)).grow(0.0)
		it.level = job.fp.index
		it.room = job.room.id
		it.layer = &"textile"
		it.base_y = job.fp.floor_y
		it.rest = r.get_center()
		it.visible = 30.0
		job.add(it)
		job.rugs.append(r.grow(-absf(jitter) * maxf(w, d)))
		return


func _rug_ok(job: DecorJob, r: Rect2) -> bool:
	for k: Rect2 in job.area.keepouts:
		if k.intersects(r):
			return false
	for it: DecorItem in job.out.items:
		if it.level == job.fp.index and not is_nan(it.base_y) and it.box.position.y < job.fp.floor_y + 0.05 \
				and Rect2(it.box.position.x, it.box.position.z, it.box.size.x, it.box.size.z).intersects(r):
			return false
	return true


func _curtains(job: DecorJob, rng: RandomNumberGenerator) -> void:
	var ctx: HouseContext = job.ctx
	var fp: FloorPlan = job.fp
	var weights: Dictionary = {}
	for e: AssetEntry in ctx.catalog.query(&"fabric", PackedStringArray(["use:curtain"])):
		weights[e.id] = job._style_factor(e) * (2.0 if e.has_tag("room:" + String(job.catalog_room)) or e.has_tag("room:any") else 0.5)
	var fabric: StringName = job.pick(rng, weights)
	if fabric == &"":
		return
	var closed_chance: float = clampf(0.2 * job.mult(&"curtain_closed"), 0.0, 1.0)
	var torn: bool = ctx.history.decay > 0.45 and rng.randf() < ctx.history.decay
	for o: HousePlan.Opening in fp.openings:
		if o.kind != HousePlan.Kind.WINDOW or (o.room_a != job.room.id and o.room_b != job.room.id):
			continue
		if o.top - o.bottom < 0.6:
			continue
		var side: int = FurnitureFeature.side_of(job.room.rect, o)
		if side < 0:
			continue
		_window(job, rng, o, side, StringName(fabric), rng.randf() < closed_chance, torn)


func _window(job: DecorJob, rng: RandomNumberGenerator, o: HousePlan.Opening, side: int, fabric: StringName, closed: bool, torn: bool) -> void:
	var fp: FloorPlan = job.fp
	var yaw: float = PlacementArea.side_yaw(side)
	var rod_y: float = minf(fp.floor_y + o.top + 0.07 + 0.08, fp.ceiling_y() - 0.05)
	var rod_len: float = o.width + 0.6
	var rc: Vector2 = job.area.wall_point(side, o.center, ROD_DEPTH)
	var rod_xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(rod_len, 0.018, 0.018)), Vector3(rc.x, rod_y, rc.y))
	var rod_box: AABB = rod_xf * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	if not job.fits(rod_box, null) or not job.wall_free(DecorJob.shrink(rod_box, 0.005)):
		return
	_add(job, &"@rod|0", rod_xf, rod_box, 30.0)
	var u0: float = o.u0()
	var u1: float = o.u1()
	var spans: Array[Vector2] = []
	if closed:
		spans = [Vector2(u0 - 0.12, o.center - 0.006), Vector2(o.center + 0.006, u1 + 0.12)]
	else:
		var w0: float = rng.randf_range(0.25, 0.4)
		var w1: float = rng.randf_range(0.25, 0.4)
		spans = [Vector2(u0 - w0 + 0.08, u0 + 0.08), Vector2(u1 - 0.08, u1 + w1 - 0.08)]
	var top: float = rod_y - 0.012
	var v: int = rng.randi_range(0, 2) * 2 + (1 if torn else 0)
	var key := StringName("@curtain|%d|%s" % [v, fabric])
	for span: Vector2 in spans:
		# Pan décroché (maison délabrée ou fouillée) : en tas au sol sous la fenêtre.
		if rng.randf() < 0.25 * job.ctx.history.decay * job.topple():
			_fallen(job, rng, side, (span.x + span.y) * 0.5, fabric)
			continue
		var w: float = span.y - span.x
		var mid: Vector2 = job.area.wall_point(side, (span.x + span.y) * 0.5, ROD_DEPTH)
		for bottom: float in [fp.floor_y + 0.02, fp.floor_y + o.bottom - 0.15]:
			var h: float = top - bottom
			if h < 0.4:
				continue
			var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(w, h, PLEAT_DEPTH)), Vector3(mid.x, top, mid.y))
			var box: AABB = xf * AABB(Vector3(-0.5, -1.0, -0.5), Vector3.ONE)
			if job.fits(box, null) and job.wall_free(DecorJob.shrink(box, 0.01)):
				_add(job, key, xf, box, 30.0)
				break


func _fallen(job: DecorJob, rng: RandomNumberGenerator, side: int, u: float, fabric: StringName) -> void:
	var key := StringName("@cloth|%d|%s" % [rng.randi_range(0, 3), fabric])
	var size: Vector3 = DecorMeshes.size_of(key)
	for attempt: int in 6:
		var p := Placement.new()
		p.center = job.area.wall_point(side, u + rng.randf_range(-0.2, 0.2), size.z * 0.5 + rng.randf_range(0.05, 0.3))
		p.yaw = rng.randf_range(-PI, PI)
		if job.area.can_place(p, size, false) and job.validate(p, key, size, Basis.IDENTITY):
			job.commit(key, p, size, Basis.IDENTITY, false, &"textile")
			return


func _add(job: DecorJob, key: StringName, xf: Transform3D, box: AABB, vis: float) -> void:
	var it := DecorItem.new()
	it.key = key
	it.xf = xf
	it.box = box
	it.level = job.fp.index
	it.room = job.room.id
	it.layer = &"textile"
	it.visible = vis
	job.add(it)
