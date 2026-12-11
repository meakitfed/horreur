extends DecorLayer
## Tableaux, dans les pièces où le décor en prévoit (salon, salle à manger, entrée, couloir,
## chambre, bureau ; exceptionnellement ailleurs) : toiles du catalogue dans des cadres variés
## (baguette simple, moulurés, dorés écaillés) ou gravures encadrées du catalogue.
## Accrochage réaliste : centre à hauteur d'yeux, rangées alignées (centres ou bas), centrées
## au-dessus d'un meuble bas (bas du cadre à 15-25 cm du dessus) ; jamais sur une ouverture, un
## interrupteur, un luminaire, ni caché par un meuble haut.
## États (pondérés par le délabrement, l'histoire de la maison et celle de la pièce) : droit,
## penché, décroché posé au sol contre le mur, tombé face contre terre, verre brisé (éclats au
## sol), disparu (marque plus claire au mur et clou) ; parfois une marque reste au-dessus d'un
## tableau décroché.

const STATES: Array[StringName] = [&"straight", &"tilted", &"leaning", &"fallen", &"broken", &"missing"]
const EYE := 1.5


class Spec:
	## Tableau du catalogue (toile) ou gravure encadrée du catalogue (modèle).
	var art: StringName
	var model: StringName
	var w: float = 0.0
	var h: float = 0.0
	var b: float = 0.0
	var style: String = "simple"
	var wood: String = ""
	var glass: bool = false
	## Taille hors tout (largeur, hauteur, profondeur), dos au mur.
	var size := Vector3.ZERO


func id() -> StringName:
	return &"paintings"


func plan_room(job: DecorJob) -> void:
	var decor: RoomDecor = job.decor
	if decor.painting_chance <= 0.0:
		return
	var rng: RandomNumberGenerator = job.rng_for(id())
	var m: float = job.mult(&"painting")
	var chance: float = decor.painting_chance * minf(m, 1.0) * lerpf(0.75, 1.25, job.ctx.history.wealth)
	if rng.randf() >= chance:
		return
	var slots: int = rng.randi_range(decor.paintings.x, decor.paintings.y)
	if m > 1.0:
		slots = int(round(slots * m))
	var placed: int = 0
	for attempt: int in 12:
		if placed >= slots or job.full():
			break
		var n: int = rng.randi_range(1, mini(3, slots - placed))
		var anchor: Dictionary = _furniture_anchor(job, rng) if rng.randf() < 0.6 else {}
		placed += _row(job, rng, n, anchor)


## Meuble bas contre un mur, au-dessus duquel accrocher : {prop, side} ou vide.
func _furniture_anchor(job: DecorJob, rng: RandomNumberGenerator) -> Dictionary:
	var found: Array[Dictionary] = []
	var inner: Rect2 = job.area.inner
	for p: HouseProp in job.props:
		if p.room != job.room.id or not p.solid or p.box.position.y > job.fp.floor_y + 0.03:
			continue
		var h: float = p.box.size.y
		if h < 0.35 or h > 1.25:
			continue
		var gaps: Array[float] = [p.foot.position.y - inner.position.y, inner.end.y - p.foot.end.y,
				p.foot.position.x - inner.position.x, inner.end.x - p.foot.end.x]
		for side: int in 4:
			var width: float = p.foot.size.x if side < 2 else p.foot.size.y
			if gaps[side] < 0.2 and width >= 0.45:
				found.append({"prop": p, "side": side})
	if found.is_empty():
		return {}
	return found[rng.randi_range(0, found.size() - 1)]


## Une rangée de n tableaux (au-dessus d'un meuble ou sur un mur libre) ; renvoie le nombre posé.
func _row(job: DecorJob, rng: RandomNumberGenerator, n: int, anchor: Dictionary) -> int:
	var fp: FloorPlan = job.fp
	var area: PlacementArea = job.area
	var corridor: bool = job.room.type == HousePlan.RoomType.CORRIDOR
	var side: int
	var u_mid: float
	var max_span: float
	var bottom_min: float
	if not anchor.is_empty():
		var p: HouseProp = anchor["prop"]
		side = anchor["side"]
		u_mid = p.foot.get_center().x if side < 2 else p.foot.get_center().y
		max_span = (p.foot.size.x if side < 2 else p.foot.size.y) * 1.15
		bottom_min = p.box.end.y - fp.floor_y + rng.randf_range(0.15, 0.25)
	else:
		side = rng.randi_range(0, 3)
		var rr: Vector2 = area.side_range(side)
		u_mid = rng.randf_range(rr.x + 0.4, rr.y - 0.4)
		max_span = (rr.y - rr.x) - 0.3
		bottom_min = 0.95
	var top_max: float = fp.ceiling_y() - fp.floor_y - 0.15
	if top_max - bottom_min < 0.25 or max_span < 0.3:
		return 0
	var gap: float = rng.randf_range(0.4, 0.9) if corridor else rng.randf_range(0.08, 0.25)
	var specs: Array[Spec] = []
	var span: float = 0.0
	var tallest: float = 0.0
	for i: int in n:
		var each_w: float = (max_span - gap * (n - 1)) / n
		var each_h: float = top_max - bottom_min
		if i > 0:
			each_h = minf(each_h, specs[0].size.y * 1.35)
		var s: Spec = _spec(job, rng, each_w, each_h)
		if s == null:
			break
		specs.append(s)
		span += s.size.x
		tallest = maxf(tallest, s.size.y)
	if specs.is_empty():
		return 0
	span += gap * (specs.size() - 1)
	# Hauteur : centres alignés à hauteur d'yeux, ou bas alignés.
	var cy: float = maxf(EYE + rng.randf_range(-0.07, 0.08), bottom_min + tallest * 0.5)
	cy = minf(cy, top_max - tallest * 0.5)
	if cy - tallest * 0.5 < bottom_min - 0.001:
		return 0
	var align_bottom: bool = specs.size() > 1 and rng.randf() < 0.3
	var bottom: float = cy - tallest * 0.5
	var us: Array[float] = []
	var hs: Array[float] = []
	var u: float = u_mid - span * 0.5
	for s: Spec in specs:
		us.append(u + s.size.x * 0.5)
		hs.append(bottom + s.size.y * 0.5 if align_bottom else cy)
		u += s.size.x + gap
	for i: int in specs.size():
		if not _can_hang(job, side, us[i], hs[i], specs[i], 0.0):
			# Le groupe ne tient pas : le premier seul, centré.
			if specs.size() > 1 and _can_hang(job, side, u_mid, cy, specs[0], 0.0):
				_hang(job, rng, specs[0], side, u_mid, cy)
				return 1
			return 0
	for i: int in specs.size():
		_hang(job, rng, specs[i], side, us[i], hs[i])
	return specs.size()


## Choisit une œuvre (et son cadre) qui tient dans max_w x max_h hors tout.
func _spec(job: DecorJob, rng: RandomNumberGenerator, max_w: float, max_h: float) -> Spec:
	var ctx: HouseContext = job.ctx
	var room_tag := PackedStringArray(["room:" + String(job.catalog_room)])
	var print_chance: float = 0.2 if ctx.style.catalog_styles.has("bourgeois") else 0.4
	if rng.randf() < print_chance:
		var weights: Dictionary = {}
		for e: AssetEntry in ctx.catalog.query(&"frame", PackedStringArray(["place:wall"]), room_tag, PackedStringArray(["budget:heavy"])):
			if e.size.x <= max_w and e.size.y <= max_h and ctx.usage.count(e.id) == 0:
				weights[e.id] = e.weight * job._style_factor(e)
		var key: StringName = job.pick(rng, weights, false)
		if key != &"":
			var s := Spec.new()
			s.model = key
			s.size = ctx.catalog.get_entry(key).size
			return s
	var prefs: PackedStringArray = job.story.painting_art if job.story != null and not job.story.painting_art.is_empty() else job.decor.painting_art
	var arts: Dictionary = {}
	for e: AssetEntry in ctx.catalog.query(&"painting", PackedStringArray(), room_tag):
		if e.size.x + 0.1 > max_w or e.size.y + 0.1 > max_h or ctx.usage.count(e.id) > 0:
			continue
		var w: float = e.weight
		for a: String in prefs:
			if e.has_tag("art:" + a):
				w *= 3.0
		# Préférence de la maison plus marquée : d'une maison à l'autre, d'autres œuvres.
		arts[e.id] = w * job.bias(e.id) * job.bias(e.id)
	var art: StringName = job.pick(rng, arts, false)
	if art == &"":
		return null
	var e2: AssetEntry = ctx.catalog.get_entry(art)
	var s := Spec.new()
	s.art = art
	s.w = snappedf(e2.size.x, 0.01)
	s.h = snappedf(e2.size.y, 0.01)
	var old: bool = e2.has_tag("era:old")
	var modest: bool = not ctx.style.catalog_styles.has("bourgeois")
	var ws := PackedFloat32Array([0.05 if old else 0.3, 0.45, (0.55 if old else 0.3) * (0.4 if modest else 1.0)])
	s.style = ["simple", "moulded", "gilt"][Archetype.pick_index(rng, ws)]
	var scale: float = sqrt(s.w * s.h)
	match s.style:
		"simple":
			s.b = rng.randf_range(0.022, 0.04)
		"moulded":
			s.b = rng.randf_range(0.045, 0.07) + scale * 0.03
		_:
			s.b = rng.randf_range(0.06, 0.09) + scale * 0.04
	s.b = snappedf(s.b, 0.01)
	while s.w + s.b * 2.0 > max_w or s.h + s.b * 2.0 > max_h:
		s.b -= 0.01
		if s.b < 0.02:
			return null
	var woods: PackedStringArray = DecorMeshes.wood_ids()
	s.wood = woods[rng.randi_range(0, woods.size() - 1)]
	s.glass = s.style == "simple" and rng.randf() < 0.7
	s.size = Vector3(s.w + s.b * 2.0, s.h + s.b * 2.0, DecorMeshes.frame_depth(s.style))
	return s


func _hung_xf(job: DecorJob, side: int, u: float, cy: float, s: Spec, tilt: float) -> Transform3D:
	var wp: Vector2 = job.area.wall_point(side, u, 0.003)
	var base := Transform3D(Basis(Vector3.UP, PlacementArea.side_yaw(side)), Vector3(wp.x, job.fp.floor_y + cy, wp.y))
	var pivot := Vector3(0.0, s.size.y * 0.5 + 0.04, 0.0)
	return base * Transform3D(Basis.IDENTITY, pivot) * Transform3D(Basis(Vector3.BACK, tilt), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)


func _box(xf: Transform3D, s: Spec) -> AABB:
	return xf * AABB(Vector3(-s.size.x * 0.5, -s.size.y * 0.5, 0.0), s.size)


func _can_hang(job: DecorJob, side: int, u: float, cy: float, s: Spec, tilt: float) -> bool:
	if not job.area.can_mount(side, u, s.size):
		return false
	var box: AABB = _box(_hung_xf(job, side, u, cy, s, tilt), s)
	return box.end.y < job.fp.ceiling_y() - 0.1 and job.wall_free(box) and job.fits(box, null)


func _state(job: DecorJob, rng: RandomNumberGenerator, s: Spec) -> StringName:
	var d: float = job.ctx.history.decay
	var t: float = job.topple()
	var keep: float = job.ctx.history.mod(&"decor_keep")
	var base: Array[float] = [1.6 - d, 0.3 + 0.9 * d, 0.3 * d * t, 0.22 * d * t, 0.3 * d if s.glass else 0.0, 0.15 * d / keep]
	var ws := PackedFloat32Array()
	for i: int in STATES.size():
		var k: float = 1.0
		if job.story != null:
			k = float(job.story.painting_states.get(String(STATES[i]), 1.0))
		ws.append(maxf(base[i], 0.0) * k)
	return STATES[Archetype.pick_index(rng, ws)]


func _hang(job: DecorJob, rng: RandomNumberGenerator, s: Spec, side: int, u: float, cy: float) -> void:
	job.usage.mark(s.art if s.art != &"" else s.model)
	var state: StringName = _state(job, rng, s)
	if state == &"leaning" or state == &"fallen":
		if _on_floor(job, rng, s, side, u, state == &"fallen"):
			if rng.randf() < 0.5:
				_mark(job, s, side, u, cy)
			return
		state = &"tilted"
	if state == &"missing":
		_mark(job, s, side, u, cy)
		return
	var tilt: float = rng.randf_range(-0.006, 0.006)
	if state == &"tilted" or (state == &"broken" and rng.randf() < 0.5):
		tilt = rng.randf_range(0.035, 0.14) * (1.0 if rng.randf() < 0.5 else -1.0)
		if not _can_hang(job, side, u, cy, s, tilt):
			tilt = 0.0
	var xf: Transform3D = _hung_xf(job, side, u, cy, s, tilt)
	_emit(job, s, xf, _box(xf, s), state == &"broken", rng)
	var p := Placement.new()
	p.mounted = true
	p.side = side
	p.u = u
	job.area.commit(p, s.size, false)
	if state == &"broken":
		_shards(job, rng, side, u)


## Tableau décroché : posé au sol contre le mur (face vers la pièce) ou tombé face contre terre.
func _on_floor(job: DecorJob, rng: RandomNumberGenerator, s: Spec, side: int, u: float, face_down: bool) -> bool:
	var area: PlacementArea = job.area
	var rr: Vector2 = area.side_range(side)
	for attempt: int in 10:
		var p := Placement.new()
		p.side = side
		p.yaw = PlacementArea.side_yaw(side)
		var uu: float = clampf(u + rng.randf_range(-0.7, 0.7), rr.x + s.size.x * 0.5 + 0.05, rr.y - s.size.x * 0.5 - 0.05)
		p.u = uu
		if face_down:
			p.topple = LyingRule.topple_basis(1)
			p.yaw += rng.randf_range(-0.5, 0.5)
			p.center = area.wall_point(side, uu, s.size.y * 0.5 + rng.randf_range(0.1, 0.5))
		else:
			var a: float = rng.randf_range(0.1, 0.2)
			p.topple = Basis(Vector3.RIGHT, -a)
			var depth: float = s.size.y * sin(a) + s.size.z * cos(a)
			p.center = area.wall_point(side, uu, depth * 0.5 + 0.012)
		if not area.can_place(p, s.size, false) or not job.validate(p, &"", s.size, Basis.IDENTITY):
			continue
		var box: AABB = job.placed_box(p, s.size, Basis.IDENTITY)
		var xf: Transform3D = job.placed_xf(p, s.size, Basis.IDENTITY) * Transform3D(Basis.IDENTITY, Vector3(0.0, s.size.y * 0.5, -s.size.z * 0.5))
		var items: Array[DecorItem] = _emit(job, s, xf, box, face_down and s.glass, rng)
		items[0].base_y = p.base_y
		items[0].rest = p.center
		area.commit(p, s.size, false)
		if face_down and s.glass:
			_shards(job, rng, side, uu)
		return true
	return false


## Objets d'un tableau (cadre ou gravure, toile, vitre) ; le premier porte la boîte.
func _emit(job: DecorJob, s: Spec, xf: Transform3D, box: AABB, broken: bool, rng: RandomNumberGenerator) -> Array[DecorItem]:
	var out: Array[DecorItem] = []
	if s.model != &"":
		out.append(_item(job, s.model, xf, box, false))
	else:
		var key := StringName("@frame|%s|%d|%d|%d|%s" % [s.style, roundi(s.w * 100.0), roundi(s.h * 100.0), roundi(s.b * 100.0), s.wood])
		out.append(_item(job, key, xf, box, false))
		var cz: float = DecorMeshes.canvas_z(s.style)
		out.append(_item(job, StringName("@canvas|" + String(s.art)), xf * Transform3D(Basis.from_scale(Vector3(s.w, s.h, 1.0)), Vector3(0.0, 0.0, cz)), box, true))
		if s.glass:
			var v: int = rng.randi_range(0, 3) if broken else -1
			out.append(_item(job, StringName("@glass|%d" % v), xf * Transform3D(Basis.from_scale(Vector3(s.w, s.h, 1.0)), Vector3(0.0, 0.0, cz + 0.006)), box, true))
	return out


func _item(job: DecorJob, key: StringName, xf: Transform3D, box: AABB, part: bool) -> DecorItem:
	var it := DecorItem.new()
	it.key = key
	it.xf = xf
	it.box = box
	it.level = job.fp.index
	it.room = job.room.id
	it.layer = &"painting"
	it.part = part
	it.visible = 30.0
	job.add(it)
	if part:
		job.item_count -= 1
	return it


## Marque plus claire là où le tableau était accroché, et son clou.
func _mark(job: DecorJob, s: Spec, side: int, u: float, cy: float) -> void:
	var fp: FloorPlan = job.fp
	var wp: Vector2 = job.area.wall_point(side, u, 0.0)
	var d := DecorPlan.DecalSpec.new()
	d.texture = "gen:mark"
	d.xf = DecorJob.wall_decal_xf(side, Vector3(wp.x, fp.floor_y + cy, wp.y))
	d.size = Vector3(s.size.x, 0.1, s.size.y)
	d.color = Color(1.0, 1.0, 1.0, 0.9)
	d.level = fp.index
	d.room = job.room.id
	d.visible = 25.0
	job.out.decals.append(d)
	var np: Vector2 = job.area.wall_point(side, u, 0.0)
	var xf := Transform3D(Basis(Vector3.UP, PlacementArea.side_yaw(side)), Vector3(np.x, fp.floor_y + cy + s.size.y * 0.5 + 0.04, np.y))
	var box: AABB = xf * AABB(Vector3(-0.004, -0.004, 0.0), Vector3(0.008, 0.008, 0.02))
	if job.fits(box, null):
		_item(job, &"@nail|0", xf, box, false).visible = 15.0
	var p := Placement.new()
	p.mounted = true
	p.side = side
	p.u = u
	job.area.commit(p, s.size, false)


## Éclats de verre au sol, sous le mur.
func _shards(job: DecorJob, rng: RandomNumberGenerator, side: int, u: float) -> void:
	var size := Vector3(0.1, 0.004, 0.08)
	for i: int in rng.randi_range(3, 7):
		var p := Placement.new()
		p.center = job.area.wall_point(side, u + rng.randf_range(-0.5, 0.5), rng.randf_range(0.1, 0.8))
		p.yaw = rng.randf_range(-PI, PI)
		if job.area.can_place(p, size, false) and job.validate(p, &"", size, Basis.IDENTITY):
			job.commit(&"@shard|0", p, size, Basis.IDENTITY, false, &"painting").visible = 12.0
