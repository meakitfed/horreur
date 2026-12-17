class_name HouseBuilder
extends RefCounted
## Maille la structure d'une maison à partir du HouseContext (après les dégâts) : murs percés
## (ouvertures et trous), embrasures, plinthes, sols et plafonds (régions moins leurs trous),
## escaliers et garde-corps, perrons, toits à deux pans (pans moins leurs trous), collisions.
## Deux maillages : l'extérieur (façades, toits, perrons, en matériaux mouillables par la météo)
## et l'intérieur (pièces, escaliers), qui n'est plus dessiné au-delà de INTERIOR_VISIBLE.
## Escaliers : marches visibles, et pour les pieds une rampe de collision invisible ; la volée la
## plus basse est un bloc plein, les suivantes une dalle inclinée (on passe dessous).

const WALL_BOTTOM := -0.25 ## bas des murs posés sur le terrain (repère de la maison, terrain à 0)
const PLINTH_H := 0.28 ## soubassement en béton au-dessus du plancher du rez-de-chaussée
const BASEBOARD_H := 0.1
const BASEBOARD_D := 0.016
const EAVE := 0.4
const GABLE_OVERHANG := 0.3
const ROOF_T := 0.14
const RAIL_H := 1.0 ## hauteur des garde-corps
const RAIL_T := 0.06
const RAMP_T := 0.2 ## épaisseur des rampes de collision
## Au-delà (m), l'intérieur n'est plus dessiné (seulement visible par les fenêtres, de nuit).
const INTERIOR_VISIBLE := 60.0
## Part de la météo sur un sol sous un trou de toit.
const EXPOSED_FLOOR := 0.75

var ctx: HouseContext
var plan: HousePlan
var pal: HousePalette
var root: Node3D

var _ext := HouseMeshBatch.new()
var _int := HouseMeshBatch.new()
var _wall_body: StaticBody3D
var _rail_body: StaticBody3D
var _fp: FloorPlan ## niveau en cours
var _below: FloorPlan ## niveau du dessous (null pour le plus bas)


func _init(p_ctx: HouseContext, p_root: Node3D) -> void:
	ctx = p_ctx
	plan = ctx.plan
	pal = ctx.palette
	root = p_root


func build() -> void:
	_wall_body = _body("WallCollision", &"stone")
	_rail_body = _body("RailCollision", &"wood")
	for fp: FloorPlan in plan.levels:
		_fp = fp
		_below = plan.levels[fp.index - 1] if fp.index > 0 else null
		for w: HouseWall in ctx.walls_of(fp.index):
			_build_wall(w)
		_build_floor()
		_build_ceiling()
		await ctx.step()
	for f: HousePlan.Flight in plan.flights:
		_build_flight(f)
	for fp: FloorPlan in plan.levels:
		if fp.hole.has_area():
			_build_guards(fp)
	_build_stoops()
	for slope: SurfaceRegion in ctx.roofs:
		_build_slope(slope)
	for i: int in plan.roofs.size():
		_build_roof_ends(plan.roofs[i])
	# Tangentes et tableaux sur le WorkerThreadPool, maillages sur le thread principal.
	await HouseMeshBatch.bake_many([_ext, _int] as Array[HouseMeshBatch], ctx)
	HouseMeshBatch.add_instance(root, "Exterior", _ext, true, 0.0)
	HouseMeshBatch.add_instance(root, "Interior", _int, true, INTERIOR_VISIBLE)


func _body(node_name: String, surface: StringName) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.set_meta(&"surface", surface)
	root.add_child(body)
	return body


func _add_hull(body: StaticBody3D, pts: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)


func _room_wall(id: int) -> Material:
	return pal.room_walls[_fp.rooms[id].uid]


# ---------------------------------------------------------------------------
# Murs
# ---------------------------------------------------------------------------

## Point local à partir de (le long du mur, en travers, hauteur).
func _pt(wl: HousePlan.WallLine, u: float, p: float, y: float) -> Vector3:
	return Vector3(u, y, p) if wl.along_x else Vector3(p, y, u)


func _plan_pt(wl: HousePlan.WallLine, u: float, p: float) -> Vector2:
	return Vector2(u, p) if wl.along_x else Vector2(p, u)


func _v0(o: HousePlan.Opening) -> float:
	return _fp.floor_y if o.is_door() else _fp.floor_y + o.bottom


func _v1(o: HousePlan.Opening) -> float:
	return _fp.floor_y + o.top


## Bas du mur à la position u : les cloisons s'arrêtent dans la dalle ; au rez-de-chaussée, un
## mur extérieur descend dans le terrain, sauf au-dessus du sous-sol (il s'arrête sous le plancher).
func _bottom(wl: HousePlan.WallLine, u: float) -> float:
	if not wl.exterior:
		return _fp.slab_bottom() + 0.05
	if _fp.kind != FloorPlan.Kind.GROUND:
		return _fp.slab_bottom()
	if _below != null and _below.is_inside(_plan_pt(wl, u, wl.line - wl.outward * 0.1)):
		return _fp.slab_bottom()
	return WALL_BOTTOM


## Portions verticales pleines d'une tranche [u0, u1] du mur.
func _spans(ops: Array[HousePlan.Opening], u0: float, u1: float, bottom: float, h: float) -> Array[Vector2]:
	var spans: Array[Vector2] = [Vector2(bottom, h)]
	for o: HousePlan.Opening in ops:
		if o.u0() > u0 + 0.001 or o.u1() < u1 - 0.001:
			continue
		var cut := Vector2(_v0(o), _v1(o))
		var next: Array[Vector2] = []
		for s: Vector2 in spans:
			if cut.y <= s.x or cut.x >= s.y:
				next.append(s)
				continue
			if cut.x > s.x:
				next.append(Vector2(s.x, cut.x))
			if cut.y < s.y:
				next.append(Vector2(cut.y, s.y))
		spans = next
	return spans


func _wall_mat_at(q: Vector2) -> Material:
	var id: int = _fp.room_at(q)
	return _facade_mat() if id < 0 else _room_wall(id)


func _facade_mat() -> Material:
	return pal.foundation_wet if _fp.kind == FloorPlan.Kind.BASEMENT else pal.exterior_wet


## Revêtement d'une face de mur en u : celui du segment s'il est imposé, sinon celui de la pièce.
func _face_mat(w: HouseWall, side: int, u: float, room_id: int) -> Material:
	var seg: HouseWall.WallSegment = w.segment_at(side, u)
	if seg != null and seg.material != null:
		return seg.material
	return _facade_mat() if room_id < 0 else _room_wall(room_id)


func _build_wall(w: HouseWall) -> void:
	var wl: HousePlan.WallLine = w.line
	var ops: Array[HousePlan.Opening] = w.openings
	var h: float = _fp.ceiling_y()
	var ua: Vector3 = w.u_axis()
	var pa: Vector3 = w.p_axis()

	# Découpes le long du mur : bords des ouvertures, bords des segments de revêtement (pièces,
	# dégâts), et bords du niveau du dessous (le bas du mur change).
	var cuts: Array[float] = [wl.a, wl.b]
	var op_cuts: Array[float] = [wl.a, wl.b]
	for o: HousePlan.Opening in ops:
		for u: float in [o.u0(), o.u1()]:
			cuts.append(u)
			op_cuts.append(u)
	for u: float in w.segment_cuts():
		if u > wl.a + 0.001 and u < wl.b - 0.001:
			cuts.append(u)
	if wl.exterior and _below != null and _fp.kind == FloorPlan.Kind.GROUND:
		for room: HousePlan.Room in _below.rooms:
			var r: Rect2 = room.rect
			for u: float in ([r.position.x, r.end.x] if wl.along_x else [r.position.y, r.end.y]):
				if u > wl.a + 0.001 and u < wl.b - 0.001:
					cuts.append(u)
					op_cuts.append(u)
	cuts = _sorted_unique(cuts)
	op_cuts = _sorted_unique(op_cuts)

	var plinth_top: float = _fp.floor_y + PLINTH_H
	for i: int in cuts.size() - 1:
		var u0: float = cuts[i]
		var u1: float = cuts[i + 1]
		var um: float = (u0 + u1) * 0.5
		var bottom: float = _bottom(wl, um)
		var spans: Array[Vector2] = _spans(ops, u0, u1, bottom, h)
		for side: int in 2:
			var p: float = wl.p0 if side == 0 else wl.p1
			var sgn: float = -1.0 if side == 0 else 1.0
			var n: Vector3 = pa * sgn
			var room_id: int = _fp.room_at(_plan_pt(wl, um, p + sgn * 0.05))
			var mat: Material = _face_mat(w, side, um, room_id)
			for s: Vector2 in spans:
				if room_id < 0:
					match _fp.kind:
						FloorPlan.Kind.BASEMENT:
							# Sous-sol : béton, seulement la partie hors de terre (ou presque).
							var y0: float = maxf(s.x, WALL_BOTTOM)
							if s.y > y0:
								_face(_ext, mat, wl, u0, u1, p, y0, s.y, n)
						FloorPlan.Kind.GROUND:
							# Façade : soubassement en béton puis enduit.
							if s.x < plinth_top:
								_face(_ext, pal.foundation_wet, wl, u0, u1, p, s.x, minf(s.y, plinth_top), n)
							if s.y > plinth_top:
								_face(_ext, mat, wl, u0, u1, p, maxf(s.x, plinth_top), s.y, n)
						_:
							_face(_ext, mat, wl, u0, u1, p, s.x, s.y, n)
				else:
					var y0: float = maxf(s.x, _fp.floor_y)
					if s.y <= y0:
						continue
					_face(_int, mat, wl, u0, u1, p, y0, s.y, n)
					if s.x <= _fp.floor_y + 0.001:
						var lo: Vector3 = _pt(wl, u0, p, _fp.floor_y)
						var hi: Vector3 = _pt(wl, u1, p + sgn * BASEBOARD_D, _fp.floor_y + BASEBOARD_H)
						_int.box(pal.trim, lo.min(hi), lo.max(hi))

	# Bouts et dessus.
	for end: int in 2:
		var u: float = wl.a if end == 0 else wl.b
		var sgn: float = -1.0 if end == 0 else 1.0
		var q: Vector2 = _plan_pt(wl, u + sgn * 0.05, (wl.p0 + wl.p1) * 0.5)
		var mat: Material = _wall_mat_at(q)
		var y_end: float = _bottom(wl, u - sgn * 0.01)
		(_ext if _fp.room_at(q) < 0 else _int).quad(mat, _pt(wl, u, wl.p0, y_end), _pt(wl, u, wl.p1, y_end),
			_pt(wl, u, wl.p1, h), _pt(wl, u, wl.p0, h), ua * sgn)
	(_ext if wl.exterior else _int).quad(_facade_mat() if wl.exterior else pal.ceiling, _pt(wl, wl.a, wl.p0, h), _pt(wl, wl.b, wl.p0, h),
		_pt(wl, wl.b, wl.p1, h), _pt(wl, wl.a, wl.p1, h), Vector3.UP)

	for o: HousePlan.Opening in ops:
		_build_opening(w, o)

	# Collisions : une boîte par portion pleine entre deux bords d'ouverture.
	for i: int in op_cuts.size() - 1:
		var u0: float = op_cuts[i]
		var u1: float = op_cuts[i + 1]
		for s: Vector2 in _spans(ops, u0, u1, _bottom(wl, (u0 + u1) * 0.5), h):
			var lo: Vector3 = _pt(wl, u0, wl.p0, s.x)
			var hi: Vector3 = _pt(wl, u1, wl.p1, s.y)
			_add_box_shape(_wall_body, lo.min(hi), lo.max(hi))


func _face(batch: HouseMeshBatch, mat: Material, wl: HousePlan.WallLine, u0: float, u1: float, p: float, y0: float, y1: float, n: Vector3) -> void:
	batch.quad(mat, _pt(wl, u0, p, y0), _pt(wl, u1, p, y0), _pt(wl, u1, p, y1), _pt(wl, u0, p, y1), n)


## Embrasure d'une ouverture (les huisseries sont faites par la feature ouvertures) : bois pour
## les portes, enduit pour les passages, les fenêtres et les trous.
func _build_opening(w: HouseWall, o: HousePlan.Opening) -> void:
	var wl: HousePlan.WallLine = w.line
	var ua: Vector3 = w.u_axis()
	var u0: float = o.u0()
	var u1: float = o.u1()
	var v0: float = _v0(o)
	var v1: float = _v1(o)
	var side_mat: Array[Material] = []
	var side_room: Array[int] = []
	for side: int in 2:
		var id: int = w.room_at(side, o.center)
		side_room.append(id)
		side_mat.append(_face_mat(w, side, o.center, id))
	var reveal: Material = pal.trim
	if o.kind == HousePlan.Kind.ARCH or o.kind == HousePlan.Kind.BREACH:
		reveal = side_mat[0]
	elif o.kind == HousePlan.Kind.WINDOW:
		reveal = side_mat[0] if side_room[0] >= 0 else side_mat[1]
	var batch: HouseMeshBatch = _ext if (side_room[0] < 0 or side_room[1] < 0) else _int
	batch.quad(reveal, _pt(wl, u0, wl.p0, v0), _pt(wl, u0, wl.p1, v0), _pt(wl, u0, wl.p1, v1), _pt(wl, u0, wl.p0, v1), ua)
	batch.quad(reveal, _pt(wl, u1, wl.p0, v0), _pt(wl, u1, wl.p1, v0), _pt(wl, u1, wl.p1, v1), _pt(wl, u1, wl.p0, v1), -ua)
	if v1 < _fp.ceiling_y() - 0.001:
		batch.quad(reveal, _pt(wl, u0, wl.p0, v1), _pt(wl, u1, wl.p0, v1), _pt(wl, u1, wl.p1, v1), _pt(wl, u0, wl.p1, v1), Vector3.DOWN)
	if v0 > _fp.floor_y + 0.001:
		batch.quad(reveal, _pt(wl, u0, wl.p0, v0), _pt(wl, u1, wl.p0, v0), _pt(wl, u1, wl.p1, v0), _pt(wl, u0, wl.p1, v0), Vector3.UP)


# ---------------------------------------------------------------------------
# Sols, plafonds
# ---------------------------------------------------------------------------

## Planchers : dessus visible et dalle de collision de chaque rectangle plein de la région du sol
## de chaque pièce ; chants des trous (trémie de l'escalier, trous de dégâts).
func _build_floor() -> void:
	var y: float = _fp.floor_y
	var y0: float = _fp.slab_bottom()
	for room: HousePlan.Room in _fp.rooms:
		var region: SurfaceRegion = ctx.floors[room.uid]
		var mat: Material = region.material if region.material != null else pal.room_floors[room.uid]
		if region.exposed:
			mat = HouseMaterials.weathered(mat, HouseMaterials.Wet.GROUND, EXPOSED_FLOOR)
		var body := StaticBody3D.new()
		body.name = "Floor%d_%d" % [_fp.index, room.id]
		body.set_meta(&"surface", region.surface)
		root.add_child(body)
		for r: Rect2 in region.rects():
			_int.quad(mat, Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
				Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y), Vector3.UP)
			_add_box_shape(body, Vector3(r.position.x, y0, r.position.y), Vector3(r.end.x, y, r.end.y))
		for h: Rect2 in region.holes:
			_hole_edges(h, y0, y)


## Chants d'un trou dans une dalle, de y0 à y1.
func _hole_edges(h: Rect2, y0: float, y1: float) -> void:
	_int.quad(pal.trim, Vector3(h.position.x, y0, h.position.y), Vector3(h.end.x, y0, h.position.y),
		Vector3(h.end.x, y1, h.position.y), Vector3(h.position.x, y1, h.position.y), Vector3.BACK)
	_int.quad(pal.trim, Vector3(h.position.x, y0, h.end.y), Vector3(h.end.x, y0, h.end.y),
		Vector3(h.end.x, y1, h.end.y), Vector3(h.position.x, y1, h.end.y), Vector3.FORWARD)
	_int.quad(pal.trim, Vector3(h.position.x, y0, h.position.y), Vector3(h.position.x, y0, h.end.y),
		Vector3(h.position.x, y1, h.end.y), Vector3(h.position.x, y1, h.position.y), Vector3.RIGHT)
	_int.quad(pal.trim, Vector3(h.end.x, y0, h.position.y), Vector3(h.end.x, y0, h.end.y),
		Vector3(h.end.x, y1, h.end.y), Vector3(h.end.x, y1, h.position.y), Vector3.LEFT)


func _build_ceiling() -> void:
	var h: float = _fp.ceiling_y()
	for room: HousePlan.Room in _fp.rooms:
		var region: SurfaceRegion = ctx.ceilings[room.uid]
		var mat: Material = region.material if region.material != null else pal.ceiling
		for r: Rect2 in region.rects():
			_int.quad(mat, Vector3(r.position.x, h, r.position.y), Vector3(r.end.x, h, r.position.y),
				Vector3(r.end.x, h, r.end.y), Vector3(r.position.x, h, r.end.y), Vector3.DOWN)


# ---------------------------------------------------------------------------
# Escaliers
# ---------------------------------------------------------------------------

## Côté passage de la volée : z du bord de la volée et sens vers le passage.
func _passage_edge() -> Vector2:
	var f: Rect2 = plan.flight
	if f.get_center().y < plan.cage.get_center().y:
		return Vector2(f.end.y, 1.0)
	return Vector2(f.position.y, -1.0)


## Une volée droite : n contremarches, n - 1 marches dans l'emprise, la dernière contremarche
## est le chant de la trémie. Rampe de collision du bas de la première marche au palier d'arrivée.
func _build_flight(f: HousePlan.Flight) -> void:
	var fr: Rect2 = plan.flight
	var up: float = plan.flight_up
	var xb: float = plan.flight_bottom_x()
	var xt: float = plan.flight_top_x()
	var rise_total: float = f.y1 - f.y0
	var n: int = maxi(2, ceili(rise_total / HousePlan.RISER_MAX))
	var rise: float = rise_total / n
	var tread: float = fr.size.x / (n - 1)
	var solid: bool = f.lower == 0
	var basement: bool = plan.levels[f.lower].kind == FloorPlan.Kind.BASEMENT
	var mat: Material = pal.foundation if basement else pal.trim
	var z0: float = fr.position.y
	var z1: float = fr.end.y
	for k: int in range(1, n):
		var xa: float = xb + up * (k - 1) * tread
		var xc: float = xb + up * k * tread
		var top: float = f.y0 + k * rise
		var bottom: float = f.y0 if solid else top - rise - 0.08
		_int.box(mat, Vector3(minf(xa, xc), bottom, z0), Vector3(maxf(xa, xc), top, z1))
	var body := _body("Stairs%d" % f.lower, &"stone" if basement else &"wood")
	body.set_meta(&"steps", PackedFloat32Array([xb, up, tread, f.y0, rise, n - 1]))  # vraies marches (GroundProbe)
	var a := Vector3(xb, f.y0, fr.get_center().y)
	var b := Vector3(xt, f.y1, fr.get_center().y)
	if solid:
		# Bloc plein : on ne peut pas passer sous la volée.
		var pts := PackedVector3Array([
			Vector3(xb, f.y0 - 0.05, z0), Vector3(xb, f.y0 - 0.05, z1),
			Vector3(xt, f.y0 - 0.05, z0), Vector3(xt, f.y0 - 0.05, z1),
			Vector3(xt, f.y1, z0), Vector3(xt, f.y1, z1)])
		_add_hull(body, pts)
	else:
		_add_slab_shape(body, a, b, fr.size.y, RAMP_T, 0.0)
		var dn := Vector3(0.0, -RAMP_T, 0.0)  # sous-face, vue d'en dessous
		_int.quad(mat, Vector3(xb, f.y0, z0) + dn, Vector3(xt, f.y1, z0) + dn, Vector3(xt, f.y1, z1) + dn, Vector3(xb, f.y0, z1) + dn, Vector3.DOWN)
	# Main courante côté passage : barreaux, lisse inclinée et collision.
	var edge: Vector2 = _passage_edge()
	var zr: float = edge.x + edge.y * RAIL_T * 0.5
	for k: int in range(1, n):
		var x: float = xb + up * (k - 0.5) * tread
		var y: float = f.y0 + k * rise
		_int.box(pal.trim, Vector3(x - 0.02, y, zr - 0.02), Vector3(x + 0.02, y + RAIL_H - 0.05, zr + 0.02))
	for x: float in [xb, xt]:
		var y: float = f.y0 if x == xb else f.y1
		_int.box(pal.trim, Vector3(x - 0.04, y, zr - 0.04), Vector3(x + 0.04, y + RAIL_H + 0.05, zr + 0.04))
	var ra := Vector3(xb, f.y0 + RAIL_H, zr)
	var rb := Vector3(xt, f.y1 + RAIL_H, zr)
	_int.box_xf(pal.trim, _slope_xf(ra, rb, Vector3.ZERO), Vector3(ra.distance_to(rb), 0.05, 0.07))
	# Prisme à bouts verticaux (une boîte inclinée coupe le navmesh de la volée).
	var pts := PackedVector3Array()
	for z: float in [zr - RAIL_T * 0.5, zr + RAIL_T * 0.5]:
		pts.append_array([Vector3(xb, f.y0, z), Vector3(xt, f.y1, z), Vector3(xt, f.y1 + RAIL_H, z), Vector3(xb, f.y0 + RAIL_H, z)])
	_add_hull(_rail_body, pts)


## Garde-corps autour d'une trémie : le long du passage, et au bout du bas de la volée au dernier
## niveau (ailleurs, la volée suivante part de ce bout).
func _build_guards(fp: FloorPlan) -> void:
	var fr: Rect2 = plan.flight
	var y: float = fp.floor_y
	var edge: Vector2 = _passage_edge()
	var z: float = edge.x + edge.y * RAIL_T * 0.5
	_guard(Vector3(fr.position.x, y, z), Vector3(fr.end.x, y, z))
	if fp.index == plan.levels.size() - 1:
		var xb: float = plan.flight_bottom_x()
		var x: float = xb - plan.flight_up * RAIL_T * 0.5
		_guard(Vector3(x, y, fr.position.y), Vector3(x, y, fr.end.y))


## Garde-corps droit de a à b (au sol) : poteaux, barreaux, lisses, et sa boîte de collision.
func _guard(a: Vector3, b: Vector3) -> void:
	var along: Vector3 = (b - a).normalized()
	var length: float = a.distance_to(b)
	var across: Vector3 = Vector3(-along.z, 0.0, along.x)
	var count: int = maxi(1, ceili(length / 0.14))
	for i: int in count + 1:
		var p: Vector3 = a + along * (length * i / count)
		var w: float = 0.04 if i == 0 or i == count else 0.018
		_int.box(pal.trim, p - Vector3(w, 0.0, w), p + Vector3(w, RAIL_H, w))
	for h: float in [RAIL_H, 0.1]:
		var c: Vector3 = (a + b) * 0.5 + Vector3(0.0, h, 0.0)
		_int.box_xf(pal.trim, Transform3D(Basis(along, Vector3.UP, across), c), Vector3(length, 0.05, 0.07))
	var lo: Vector3 = a.min(b) - Vector3(absf(across.x), 0.0, absf(across.z)) * RAIL_T * 0.5
	var hi: Vector3 = a.max(b) + Vector3(absf(across.x), 0.0, absf(across.z)) * RAIL_T * 0.5 + Vector3(0.0, RAIL_H, 0.0)
	_add_box_shape(_rail_body, lo, hi)


## Perron devant chaque porte extérieure d'un rez-de-chaussée surélevé : palier et marches en
## béton, collision par un palier et une rampe.
func _build_stoops() -> void:
	var n: int = plan.stoop_steps()
	if n == 0:
		return
	var g: FloorPlan = plan.ground()
	var y: float = g.floor_y
	var rise: float = y / n
	var body := _body("StoopCollision", &"stone")
	for o: HousePlan.Opening in g.openings:
		if o.kind != HousePlan.Kind.FRONT_DOOR and o.kind != HousePlan.Kind.BACK_DOOR:
			continue
		var half: float = o.width * 0.5 + HousePlan.STOOP_MARGIN
		var s: float = o.outward
		# Point (le long du mur, distance au mur vers l'extérieur, hauteur).
		var pt: Callable = func(u: float, d: float, h: float) -> Vector3:
			return Vector3(o.center + u, h, o.line + s * d) if o.along_x else Vector3(o.line + s * d, h, o.center + u)
		var top: float = HousePlan.STOOP_TOP
		for k: int in range(n, 0, -1):
			var depth: float = top + (n - k) * HousePlan.STOOP_TREAD
			var lo: Vector3 = pt.call(-half, 0.0, WALL_BOTTOM)
			var hi: Vector3 = pt.call(half, depth, k * rise)
			_ext.box(pal.stoop_wet, lo.min(hi), lo.max(hi))
		var plo: Vector3 = pt.call(-half, 0.0, WALL_BOTTOM)
		var phi: Vector3 = pt.call(half, top, y)
		_add_box_shape(body, plo.min(phi), plo.max(phi))
		var ra: Vector3 = pt.call(0.0, top, y)
		var rb: Vector3 = pt.call(0.0, plan.stoop_depth(), 0.0)
		_add_slab_shape(body, rb, ra, half * 2.0, RAMP_T, 0.0)


## Repère d'une pièce inclinée de a vers b : x le long de la pente, y perpendiculaire (vers le haut),
## origine au milieu de [a, b] décalée de offset.
func _slope_xf(a: Vector3, b: Vector3, offset: Vector3) -> Transform3D:
	var x: Vector3 = (b - a).normalized()
	var y: Vector3 = (Vector3.UP - x * x.y).normalized()
	var z: Vector3 = x.cross(y)
	return Transform3D(Basis(x, y, z), (a + b) * 0.5 + offset)


## Dalle de collision inclinée dont la face du dessus passe par a et b (lift décale cette face
## le long de la normale : négatif = la dalle monte au-dessus de la ligne, pour une main courante).
func _add_slab_shape(body: StaticBody3D, a: Vector3, b: Vector3, width: float, thickness: float, lift: float) -> void:
	var xf: Transform3D = _slope_xf(a, b, Vector3.ZERO)
	var t: float = absf(thickness)
	var shift: float = -thickness * 0.5 + lift
	xf.origin += xf.basis.y * shift
	var shape := BoxShape3D.new()
	shape.size = Vector3(a.distance_to(b) + 0.05, t, width)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	body.add_child(cs)


# ---------------------------------------------------------------------------
# Toits
# ---------------------------------------------------------------------------

## Étendue du bloc le long du faîtage (avec débords ou prolongement dans la barre principale) :
## [début, fin, pignon au début (1/0), pignon à la fin (1/0)].
func _ridge_span(rb: HousePlan.RoofBlock) -> Array[float]:
	var r: Rect2 = rb.rect
	var r_lo: float = (r.position.x if rb.ridge_along_x else r.position.y) - GABLE_OVERHANG
	var r_hi: float = (r.end.x if rb.ridge_along_x else r.end.y) + GABLE_OVERHANG
	var gable_lo: float = 1.0
	var gable_hi: float = 1.0
	if rb.attached_side < 0.0:
		r_lo = (r.position.x if rb.ridge_along_x else r.position.y) - rb.extension
		gable_lo = 0.0
	elif rb.attached_side > 0.0:
		r_hi = (r.end.x if rb.ridge_along_x else r.end.y) + rb.extension
		gable_hi = 0.0
	return [r_lo, r_hi, gable_lo, gable_hi]


## Un pan de toit : morceaux le long du faîtage (l'avant-toit est supprimé là où une aile est
## accolée, sinon il descendrait sous le plafond de l'aile), intersectés avec la région du pan.
func _build_slope(slope: SurfaceRegion) -> void:
	var rb: HousePlan.RoofBlock = plan.roofs[slope.roof_block]
	var span: Array[float] = _ridge_span(rb)
	for piece: Vector3 in _roof_pieces(rb, slope.roof_side, span[0], span[1]):
		_slope(rb, slope, piece.x, piece.y, piece.z)


## Faîtière et pignons d'un bloc de toit.
func _build_roof_ends(rb: HousePlan.RoofBlock) -> void:
	var r: Rect2 = rb.rect
	var k: float = rb.slope
	var half: float = (r.size.y if rb.ridge_along_x else r.size.x) * 0.5
	var span: Array[float] = _ridge_span(rb)
	var center: Vector2 = r.get_center()
	var c_across: float = center.y if rb.ridge_along_x else center.x
	var ridge_y: float = rb.base_y + half * k + ROOF_T / cos(atan(k))
	var ridge_lo: Vector3 = _roof_pt(rb, span[0], c_across, ridge_y - 0.06)
	var ridge_hi: Vector3 = _roof_pt(rb, span[1], c_across, ridge_y + 0.06)
	var cap_w: Vector3 = Vector3(0.0, 0.0, 0.14) if rb.ridge_along_x else Vector3(0.14, 0.0, 0.0)
	_ext.box(pal.trim, ridge_lo.min(ridge_hi) - cap_w, ridge_lo.max(ridge_hi) + cap_w)
	var h: float = rb.base_y
	for end: int in 2:
		if span[2 + end] == 0.0:
			continue
		var r_wall: float = (r.position.x if rb.ridge_along_x else r.position.y) if end == 0 else (r.end.x if rb.ridge_along_x else r.end.y)
		var sgn: float = -1.0 if end == 0 else 1.0
		var r_in: float = r_wall - sgn * HousePlan.EXT_T
		var n_out: Vector3 = (Vector3.RIGHT if rb.ridge_along_x else Vector3.BACK) * sgn
		for rr: float in [r_wall, r_in]:
			var a: Vector3 = _roof_pt(rb, rr, c_across - half, h)
			var b: Vector3 = _roof_pt(rb, rr, c_across + half, h)
			var c: Vector3 = _roof_pt(rb, rr, c_across, h + half * k)
			if rr == r_wall:
				_ext.tri(pal.exterior_wet, a, b, c, n_out)
			else:
				_int.tri(pal.exterior, a, b, c, -n_out)


## Morceaux de pente : Vector3(r_from, r_to, d_from).
func _roof_pieces(rb: HousePlan.RoofBlock, side: float, r_lo: float, r_hi: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not rb.ridge_along_x or plan.roofs.size() < 2 or rb != plan.roofs[0]:
		out.append(Vector3(r_lo, r_hi, -EAVE))
		return out
	var wing: HousePlan.RoofBlock = plan.roofs[1]
	# Aile plus basse (étage sur la barre seulement) : l'avant-toit de la barre passe au-dessus.
	var wing_side: float = 1.0 if wing.rect.position.y >= rb.rect.end.y - HousePlan.EPS else -1.0
	if not is_equal_approx(side, wing_side) or not is_equal_approx(wing.base_y, rb.base_y):
		out.append(Vector3(r_lo, r_hi, -EAVE))
		return out
	var w0: float = wing.rect.position.x
	var w1: float = wing.rect.end.x
	if w0 > r_lo + 0.01:
		out.append(Vector3(r_lo, w0, -EAVE))
	out.append(Vector3(maxf(w0, r_lo), minf(w1, r_hi), 0.05))
	if w1 < r_hi - 0.01:
		out.append(Vector3(w1, r_hi, -EAVE))
	return out


func _roof_pt(rb: HousePlan.RoofBlock, along: float, across: float, y: float) -> Vector3:
	return Vector3(along, y, across) if rb.ridge_along_x else Vector3(across, y, along)


## Morceau [r0, r1] d'un pan, d'égout à d0 (débord négatif) ; l'aile prolongée dans la barre
## principale n'a pas d'avant-toit sur ce prolongement.
func _slope(rb: HousePlan.RoofBlock, slope: SurfaceRegion, r0: float, r1: float, d0: float) -> void:
	var segments: Array[Vector3] = [Vector3(r0, r1, d0)]
	if rb.attached_side != 0.0 and d0 < 0.0:
		var r_rect_lo: float = rb.rect.position.y if not rb.ridge_along_x else rb.rect.position.x
		var r_rect_hi: float = rb.rect.end.y if not rb.ridge_along_x else rb.rect.end.x
		segments.clear()
		if rb.attached_side < 0.0:
			segments.append(Vector3(r0, r_rect_lo, 0.05))
			segments.append(Vector3(r_rect_lo, r1, d0))
		else:
			segments.append(Vector3(r0, r_rect_hi, d0))
			segments.append(Vector3(r_rect_hi, r1, 0.05))
	for seg: Vector3 in segments:
		if seg.y - seg.x < 0.001:
			continue
		# Repère du pan : x le long du faîtage, t distance depuis le faîtage.
		var piece := Rect2(seg.x, 0.0, seg.y - seg.x, slope.half - seg.z)
		for r: Rect2 in slope.rects():
			var q: Rect2 = r.intersection(piece)
			if q.size.x > 0.001 and q.size.y > 0.001:
				_slope_rect(rb, slope, q)


## Rectangle plein d'un pan : dessus (tuiles), sous-face, et chants sur ses quatre bords sauf au
## faîtage (égout, rives, bords des trous).
func _slope_rect(rb: HousePlan.RoofBlock, slope: SurfaceRegion, q: Rect2) -> void:
	var k: float = rb.slope
	var a: float = atan(k)
	var up := Vector3(0.0, ROOF_T / cos(a), 0.0)
	var across_dir: Vector3 = (Vector3.BACK if rb.ridge_along_x else Vector3.RIGHT) * slope.roof_side
	var along: Vector3 = Vector3.RIGHT if rb.ridge_along_x else Vector3.BACK
	var n_top: Vector3 = (Vector3.UP * cos(a) + across_dir * sin(a)).normalized()
	var x0: float = q.position.x
	var x1: float = q.end.x
	var t0: float = q.position.y
	var t1: float = q.end.y
	var e0: Vector3 = ctx.roof_point(slope, x0, t1)
	var e1: Vector3 = ctx.roof_point(slope, x1, t1)
	var r0p: Vector3 = ctx.roof_point(slope, x0, t0)
	var r1p: Vector3 = ctx.roof_point(slope, x1, t0)
	_ext.quad(pal.roof_wet, e0 + up, e1 + up, r1p + up, r0p + up, n_top)
	_ext.quad(pal.soffit, e0, e1, r1p, r0p, -n_top)
	_ext.quad(pal.soffit, e0, e1, e1 + up, e0 + up, across_dir)
	_ext.quad(pal.soffit, e0, r0p, r0p + up, e0 + up, -along)
	_ext.quad(pal.soffit, e1, r1p, r1p + up, e1 + up, along)
	if t0 > 0.001:
		_ext.quad(pal.soffit, r0p, r1p, r1p + up, r0p + up, -across_dir)


# ---------------------------------------------------------------------------
# Utilitaires
# ---------------------------------------------------------------------------

func _add_box_shape(body: StaticBody3D, lo: Vector3, hi: Vector3) -> void:
	var size: Vector3 = hi - lo
	if size.x < 0.005 or size.y < 0.005 or size.z < 0.005:
		return
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = (lo + hi) * 0.5
	body.add_child(cs)


static func _sorted_unique(values: Array[float]) -> Array[float]:
	values.sort()
	var out: Array[float] = []
	for v: float in values:
		if out.is_empty() or v - out[out.size() - 1] > 0.001:
			out.append(v)
	return out
