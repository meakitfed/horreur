class_name DecorJob
extends RefCounted
## Décor d'une pièce en cours de plan : contexte, aire de placement (avec les meubles déjà posés),
## décor et histoire tirés, anti-répétition de la pièce, objets posés. Les couches (DecorLayer)
## s'en servent pour tirer et poser des objets sans flotter ni s'interpénétrer :
## - posé sur un meuble : le dessus réel du meuble (DecorSupport) doit être plat sous toute
##   l'empreinte, l'objet est posé à cette hauteur ;
## - au sol : dans l'aire (portes dégagées, trous évités, passage gardé pour les objets solides),
##   à plat sur un tapis ou à côté, jamais à cheval ;
## - toujours : la boîte de l'objet ne touche aucun meuble (sauf son support), aucun autre objet,
##   ni le plafond ; un objet au mur ne couvre ni ouverture, ni interrupteur, ni luminaire.

## Budget par pièce : objets (hors poussière) et triangles des modèles du catalogue.
const MAX_ITEMS := 45
const MAX_TRIANGLES := 250000
## Un même modèle du catalogue au plus autant de fois par maison.
const MAX_REPEAT := 4
## Épaisseur des tapis.
const RUG_T := 0.007
## Réservations qui ne gênent pas un objet au mur (zones au sol).
## Réservations de l'éclairage : jamais rien dessus.
const LIGHT_KINDS: Array[StringName] = [&"switch", &"light"]
const FLOOR_KINDS: Array[StringName] = [&"door_clearance", &"window", &"stairs", &"furniture", &"hole"]

var ctx: HouseContext
var fp: FloorPlan
var room: HousePlan.Room
var arch: RoomArchetype
var catalog_room: StringName = &"any"
var decor: RoomDecor
var story: DecorStory
var area: PlacementArea
var usage: AssetUsage
var out: DecorPlan
## Meubles du niveau qui touchent la pièce.
var props: Array[HouseProp] = []
## Meuble porteur de chaque plateau de l'aire (même indice que area.surfaces).
var surface_props: Array[HouseProp] = []
## Tapis posés (empreintes alignées).
var rugs: Array[Rect2] = []
var item_count: int = 0
var triangles: int = 0


func _init(p_ctx: HouseContext, p_fp: FloorPlan, p_room: HousePlan.Room, p_out: DecorPlan) -> void:
	ctx = p_ctx
	fp = p_fp
	room = p_room
	out = p_out
	arch = ctx.archetype_of(room)
	if arch != null:
		catalog_room = arch.catalog_room
	usage = ctx.usage.child(0.12)
	area = FurnitureFeature.make_area(ctx, fp, room)
	# Trous de dégâts dans les murs : rien n'y est accroché.
	for w: HouseWall in ctx.walls_of(fp.index):
		for o: HousePlan.Opening in w.openings:
			if o.kind == HousePlan.Kind.BREACH and (o.room_a == room.id or o.room_b == room.id):
				var side: int = FurnitureFeature.side_of(room.rect, o)
				if side >= 0:
					(area.wall_openings[side] as Array).append(Vector2(o.u0(), o.u1()))
	var zone: Rect2 = room.rect.grow(0.6)
	for p: HouseProp in ctx.props:
		if p.level != fp.index or not p.foot.intersects(zone):
			continue
		props.append(p)
		if p.room != room.id:
			continue
		if p.box.position.y <= fp.floor_y + 0.03:
			if p.solid:
				area.solids.append(p.foot)
				if p.box.size.y > area.tall_height:
					area.tall.append(p.foot)
			else:
				area.softs.append(p.foot)
		elif p.box.position.y > fp.floor_y + 1.0:
			area.softs.append(p.foot)
		else:
			area.elevated.append(p.foot)
			area.elevated_y.append(p.box.position.y)
	for s: HouseSurface in ctx.surfaces:
		if s.level != fp.index or s.room != room.id:
			continue
		var owner: HouseProp = null
		for p: HouseProp in props:
			if p.model == s.owner and p.room == room.id and p.foot.grow(0.05).encloses(s.rect):
				owner = p
				break
		area.add_surface(s.rect, s.y, s.owner)
		surface_props.append(owner)


## Aléatoire propre à une couche et à cette pièce.
func rng_for(layer: StringName) -> RandomNumberGenerator:
	return ctx.rng("decor/%s/%d" % [layer, room.uid])


## Multiplicateur de l'histoire de la pièce pour une clé (surface, floor, painting, topple...).
func mult(key: StringName) -> float:
	return story.mult(key) if story != null else 1.0


func topple() -> float:
	return ctx.history.mod(&"topple") * mult(&"topple")


func full() -> bool:
	return item_count >= MAX_ITEMS or triangles >= MAX_TRIANGLES


## Préférence propre à la maison pour un asset (0,2 .. 1) : deux maisons du monde ne favorisent
## pas les mêmes variantes, sans dépendre de l'ordre de génération des maisons.
func bias(key: StringName) -> float:
	var h: float = float(ctx.seed_for("decor/bias/" + String(key)) % 10007) / 10006.0
	return lerpf(0.2, 1.0, h * h)


# --- Tirage -----------------------------------------------------------------------------------

## Clés candidates d'une règle (catalogue et procédural) et leurs poids de base.
func candidates(rule: DecorRule) -> Dictionary:
	var out_d: Dictionary = {}
	var none := PackedStringArray(["budget:heavy", "light:emitter"])
	none.append_array(rule.tags_none)
	var all := PackedStringArray(["place:" + String(rule.place)])
	var rooms := PackedStringArray() if rule.any_room else PackedStringArray(["room:" + String(catalog_room)])
	for cat: String in rule.categories:
		for e: AssetEntry in ctx.catalog.query(StringName(cat), all, rooms, none):
			if not rule.tags_any.is_empty():
				var ok: bool = false
				for t: String in rule.tags_any:
					ok = ok or e.has_tag(t)
				if not ok:
					continue
			out_d[e.id] = e.weight * _style_factor(e)
	for m: String in rule.models:
		if m.begins_with("@"):
			var vs: PackedStringArray = DecorMeshes.variants(m)
			for k: String in vs:
				out_d[StringName(k)] = 3.0 / float(vs.size())
		else:
			out_d[StringName(m)] = 1.0
	return out_d


func _style_factor(e: AssetEntry) -> float:
	var styles: PackedStringArray = e.tag_values("style")
	if styles.is_empty():
		return 1.0
	for st: String in ctx.style.catalog_styles:
		if styles.has(st):
			return 2.0
	return 0.6


## Tirage pondéré (poids x anti-répétition pièce et maison x préférence de la maison) ; marque
## l'usage (sauf mark faux : l'appelant marque s'il pose). Un seul rng.randf().
func pick(rng: RandomNumberGenerator, weights: Dictionary, mark: bool = true) -> StringName:
	var r: float = rng.randf()
	var names := PackedStringArray()
	for k: Variant in weights.keys():
		names.append(str(k))
	if names.is_empty():
		return &""
	names.sort()
	var ws := PackedFloat64Array()
	var total: float = 0.0
	for n: String in names:
		var k := StringName(n)
		var w: float = float(weights[k]) * usage.factor(k) * bias(k)
		# Un même modèle du catalogue au plus MAX_REPEAT fois par maison.
		if not n.begins_with("@") and ctx.usage.count(k) >= MAX_REPEAT:
			w = 0.0
		ws.append(w)
		total += w
	if total <= 0.0:
		return &""
	var chosen := StringName(names[names.size() - 1])
	var target: float = r * total
	for i: int in names.size():
		target -= ws[i]
		if target < 0.0:
			chosen = StringName(names[i])
			break
	if mark:
		usage.mark(chosen)
	return chosen


# --- Règles -----------------------------------------------------------------------------------

## Applique une règle de décor (et ses enfants) ; renvoie le nombre d'objets posés.
func apply(rule: DecorRule, rng: RandomNumberGenerator, anchor: Placement = null) -> int:
	var m: float = mult(rule.layer)
	if rule.layer == &"surface" or rule.layer == &"wall":
		m *= ctx.history.mod(&"decor_keep")
	var chance: float = clampf(rule.chance * minf(m, 1.0), 0.0, 1.0)
	if rng.randf() >= chance:
		return 0
	var n: int = rng.randi_range(rule.count.x, rule.count.y)
	if m > 1.0:
		n = int(round(n * m))
	var weights: Dictionary = candidates(rule)
	var placed: int = 0
	var ref: Placement = anchor
	for i: int in n:
		if full():
			break
		var key: StringName = pick(rng, weights)
		if key == &"":
			break
		var p: Placement = place_key(key, rule, rng, ref)
		if p == null:
			continue
		placed += 1
		for child: DecorRule in rule.children:
			placed += apply(child, rng, p)
		if rule.chain:
			ref = p
	return placed


## Pose un objet de clé key selon la règle (couché parfois) ; null si aucune place.
func place_key(key: StringName, rule: DecorRule, rng: RandomNumberGenerator, anchor: Placement) -> Placement:
	var size: Vector3 = DecorMeshes.size_of(key)
	if size == Vector3.ZERO:
		return null
	var topple_b := Basis.IDENTITY
	var mounted_rule: bool = rule.place == &"wall"
	if not mounted_rule:
		if rng.randf() < clampf(rule.lying_chance * topple(), 0.0, 0.95):
			var k: int = rng.randi_range(0, 3)
			# Objet haut et étroit (bouteille, vase) : sur le flanc.
			if size.y > maxf(size.x, size.z) * 1.3:
				k = 2 + (k % 2)
			topple_b = LyingRule.topple_basis(k)
		elif not rule.placement is DecorLeanWallRule:
			topple_b = rest_basis(size)
	var e: AssetEntry = ctx.catalog.get_entry(key)
	var solid: bool = e != null and e.collision != AssetEntry.Collision.NONE and maxf(size.x, maxf(size.y, size.z)) >= rule.solid_min
	var p: Placement = find(rule.placement, key, size, topple_b, solid, rng, anchor)
	if p == null and rule.fallback != null:
		p = find(rule.fallback, key, size, topple_b, solid, rng, anchor)
	if p == null:
		return null
	commit(key, p, size, topple_b, solid and is_nan(p.base_y) and not p.mounted, rule.layer)
	if e != null:
		triangles += e.triangles
	return p


## Base de repos stable : un objet mince posé debout (marteau, scie) est couché sur sa face large.
static func rest_basis(size: Vector3) -> Basis:
	var thin: float = minf(size.x, size.z)
	if thin < 0.05 and size.y > thin * 3.0 and size.y > 0.12:
		if size.z <= size.x:
			return Basis(Vector3.RIGHT, PI * 0.5)
		return Basis(Vector3.BACK, PI * 0.5)
	return Basis.IDENTITY


## Essaie les candidates d'une règle de pose ; la première valide (aire + vérifications du décor).
func find(rule: PlacementRule, key: StringName, size: Vector3, topple_b: Basis, solid: bool,
		rng: RandomNumberGenerator, anchor: Placement) -> Placement:
	if rule == null:
		return null
	var eff: Vector3 = PlacementArea.rotated_size(size, topple_b)
	var state: Dictionary = {}
	for attempt: int in rule.attempts:
		var p: Placement = rule.candidate(area, eff, rng, anchor, attempt, state)
		if state.get("stop", false):
			return null
		if p == null:
			continue
		if not area.can_place(p, eff, solid and not p.mounted):
			continue
		if validate(p, key, size, topple_b):
			return p
	return null


## Vérifie une pose et règle sa hauteur (dessus réel du meuble, tapis).
func validate(p: Placement, _key: StringName, size: Vector3, topple_b: Basis) -> bool:
	var eff: Vector3 = PlacementArea.rotated_size(size, topple_b)
	if p.mounted:
		var box: AABB = mounted_box(p, size)
		return wall_free(box) and fits(box, null)
	var foot: Rect2 = area.footprint(p, eff)
	var support: HouseProp = null
	if not is_nan(p.base_y):
		var k: int = surface_at(p.center, p.base_y)
		if k < 0:
			return false
		support = surface_props[k]
		if not area.surfaces[k].encloses(foot):
			return false
		var h: float = support_height(support, foot)
		if is_nan(h):
			return false
		p.base_y = h
	else:
		var on_rug: int = 0
		for r: Rect2 in rugs:
			if r.grow(-0.03).encloses(foot):
				on_rug = 1
			elif r.intersects(foot):
				return false
		p.base_y = fp.floor_y + (RUG_T if on_rug == 1 else 0.0)
	return fits(placed_box(p, size, topple_b), support)


## Plateau qui contient c, de hauteur nominale la plus proche de y (à 0,25 m près).
func surface_at(c: Vector2, y: float) -> int:
	var best: int = -1
	var best_d: float = 0.25
	for k: int in area.surfaces.size():
		var d: float = absf(area.surface_heights[k] - y)
		if d < best_d and area.surfaces[k].has_point(c):
			best = k
			best_d = d
	return best


## Hauteur du dessus réel du meuble sous l'empreinte (9 points), NAN si pas plat ou rien dessous.
func support_height(prop: HouseProp, foot: Rect2) -> float:
	if prop == null:
		return NAN
	var map: DecorSupport = DecorSupport.of(prop.model)
	if map == null:
		return NAN
	var inv: Transform3D = prop.xf.affine_inverse()
	var r: Rect2 = foot.grow(-0.01)
	var lo: float = INF
	var hi: float = -INF
	for j: int in 3:
		for i: int in 3:
			var q := Vector2(r.position.x + r.size.x * i * 0.5, r.position.y + r.size.y * j * 0.5)
			var l: Vector3 = inv * Vector3(q.x, prop.xf.origin.y, q.y)
			var h: float = map.height_at(Vector2(l.x, l.z))
			if h <= DecorSupport.NONE:
				return NAN
			lo = minf(lo, h)
			hi = maxf(hi, h)
	if hi - lo > 0.012:
		return NAN
	return prop.xf.origin.y + hi


## Boîte (repère de la maison) d'un objet posé : bas à p.base_y, centré sur p.center.
func placed_box(p: Placement, size: Vector3, topple_b: Basis) -> AABB:
	var basis: Basis = Basis(Vector3.UP, p.yaw) * p.topple * topple_b
	var box: AABB = Transform3D(basis, Vector3.ZERO) * AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
	var c: Vector3 = box.get_center()
	var origin := Vector3(p.center.x - c.x, p.base_y - box.position.y, p.center.y - c.z)
	return AABB(box.position + origin, box.size)


func placed_xf(p: Placement, size: Vector3, topple_b: Basis) -> Transform3D:
	var basis: Basis = Basis(Vector3.UP, p.yaw) * p.topple * topple_b
	var box: AABB = Transform3D(basis, Vector3.ZERO) * AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
	var c: Vector3 = box.get_center()
	return Transform3D(basis, Vector3(p.center.x - c.x, p.base_y - box.position.y, p.center.y - c.z))


## Objet accroché (ancre au dos centré) : transformation et boîte.
func mounted_xf(p: Placement) -> Transform3D:
	var basis := Basis(Vector3.UP, p.yaw) * Basis(Vector3.BACK, p.tilt)
	return Transform3D(basis, Vector3(p.center.x, fp.floor_y + p.mount_height, p.center.y))


func mounted_box(p: Placement, size: Vector3) -> AABB:
	return mounted_xf(p) * AABB(Vector3(-size.x * 0.5, -size.y * 0.5, 0.0), size)


## La boîte ne touche ni meuble (sauf le support), ni objet du décor, ni le plafond.
func fits(box: AABB, support: HouseProp) -> bool:
	var b: AABB = shrink(box, 0.004)
	if b.end.y > fp.ceiling_y() - 0.02 or b.position.y < fp.floor_y - 0.01:
		return false
	for p: HouseProp in props:
		if p != support and p.box.intersects(b):
			return false
	# Interrupteurs, appliques, lampes posées (feature éclairage) : rien dessus ni devant.
	if not ctx.reservations.query(fp.index, b.grow(0.02), LIGHT_KINDS).is_empty():
		return false
	for it: DecorItem in out.items:
		if it.level == fp.index and it.box.intersects(b):
			return false
	return true


## Boîte rétrécie de s (au plus d'un quart de sa plus petite dimension).
static func shrink(box: AABB, s: float) -> AABB:
	var a: AABB = box.abs()
	return a.grow(-minf(s, a.size[a.get_shortest_axis_index()] * 0.25))


## Rien au mur qui gêne (interrupteur, luminaire, autre réservation murale) et pas de meuble
## haut juste devant (objet caché).
func wall_free(box: AABB) -> bool:
	for e: HouseReservations.Entry in ctx.reservations.query(fp.index, box.grow(0.03)):
		if not FLOOR_KINDS.has(e.kind):
			return false
	var front: AABB = box.expand(box.get_center() + _inward(box) * 0.5)
	for p: HouseProp in props:
		if p.room == room.id and p.box.intersects(shrink(front, 0.01)) and p.box.end.y > box.position.y + 0.05:
			return false
	return true


func _inward(box: AABB) -> Vector3:
	var c := Vector2(box.get_center().x, box.get_center().z)
	var best: int = 0
	var best_d: float = INF
	for side: int in 4:
		var rr: Vector2 = area.side_range(side)
		var w: Vector2 = area.wall_point(side, clampf(c.x if side < 2 else c.y, rr.x, rr.y), 0.0)
		var d: float = w.distance_to(c)
		if d < best_d:
			best_d = d
			best = side
	var n: Vector2 = PlacementArea.side_normal(best)
	return Vector3(n.x, 0.0, n.y)


## Enregistre une pose acceptée : aire, objet du plan.
func commit(key: StringName, p: Placement, size: Vector3, topple_b: Basis, solid: bool, layer: StringName) -> DecorItem:
	var it := DecorItem.new()
	it.key = key
	it.level = fp.index
	it.room = room.id
	it.layer = layer
	it.solid = solid
	if p.mounted:
		area.commit(p, size, false)
		it.xf = mounted_xf(p)
		it.box = mounted_box(p, size)
	else:
		area.commit(p, PlacementArea.rotated_size(size, topple_b), solid)
		it.xf = placed_xf(p, size, topple_b)
		it.box = placed_box(p, size, topple_b)
		it.base_y = p.base_y
		it.rest = p.center
	add(it)
	return it


## Ajoute un objet déjà calculé (tableaux, textiles...).
func add(it: DecorItem) -> void:
	out.items.append(it)
	if it.layer != &"dust":
		item_count += 1


## Decal plaqué sur la face side d'un mur : Y local vers la pièce (projection dans le mur),
## Z local vers le bas (haut de la texture en haut).
static func wall_decal_xf(side: int, pos: Vector3) -> Transform3D:
	var n2: Vector2 = PlacementArea.side_normal(side)
	var y := Vector3(n2.x, 0.0, n2.y)
	var z := Vector3.DOWN
	return Transform3D(Basis(y.cross(z), y, z), pos)
