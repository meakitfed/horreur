extends DamageKind
## Brèche traversante dans un mur (HouseWall.add_breach : le maillage et la collision du mur sont
## percés) : bords déchiquetés sur les deux faces, coupe du mur (enduit, lattis ou brique),
## lattes et montants cassés, gravats des deux côtés.
## Réglages :
## - from_floor (bool) : la brèche part du plancher (cloison partiellement effondrée, qu'on peut
##   traverser, et la créature aussi : c'est un passage du navmesh) ; sinon bas entre y0 (Vector2) ;
## - interior / exterior (bool) : murs permis (une brèche extérieure ne part jamais du plancher :
##   on ne sort pas par là ; jamais dans un mur enterré du sous-sol) ;
## - rubble (float) : quantité de gravats (morceaux par m² de brèche).

## Profondeur des zones dégagées devant une brèche (les meubles ne la bouchent pas).
const CLEAR := 0.9


func plan(p: DamagePlanner, arch: DamageArchetype, rng: RandomNumberGenerator, _hint: DamagePlanner.Hint) -> DamageSite:
	var from_floor: bool = param(arch, "from_floor", false)
	var y0: Vector2 = Vector2.ZERO if from_floor else param(arch, "y0", Vector2(0.55, 0.95))
	var spot: Array = p.wall_spot(arch, rng, arch.size(rng), param(arch, "interior", true),
		param(arch, "exterior", false) and not from_floor, false, y0)
	if spot.is_empty():
		return null
	var w: HouseWall = spot[0]
	var s := DamageSite.new()
	s.wall = w
	s.level = w.level
	s.rect = Rect2(spot[1], spot[3], float(spot[2]) - float(spot[1]), float(spot[4]) - float(spot[3]))
	s.data["from_floor"] = from_floor
	s.data["core"] = "brick" if w.exterior() else exposed_material(p.ctx, arch, rng, "use:wall", "cat:lath_exposed")
	return s


func apply(p: DamagePlanner, s: DamageSite) -> void:
	var w: HouseWall = s.wall
	w.add_breach(s.rect.position.x, s.rect.end.x, s.rect.position.y, s.rect.end.y)
	p.claim_wall(w, s.rect.position.x, s.rect.end.x)
	var fp: FloorPlan = w.fp
	for side: int in 2:
		var rid: int = w.room_at(side, s.rect.get_center().x)
		if rid < 0:
			continue
		var a: float = w.face_p(side)
		var b: float = a + HouseWall.face_sign(side) * CLEAR
		var lo: Vector2 = w.plan_point(s.rect.position.x - 0.1, minf(a, b))
		var hi: Vector2 = w.plan_point(s.rect.end.x + 0.1, maxf(a, b))
		var r := Rect2(lo.min(hi), (hi - lo).abs())
		p.ctx.reservations.reserve_rect(fp.index, rid, r, fp.floor_y, fp.floor_y + s.rect.end.y, &"damage", &"breach")


func detail(ctx: HouseContext, s: DamageSite, out: DamageKind.Out) -> void:
	var w: HouseWall = s.wall
	var fp: FloorPlan = w.fp
	var rng: RandomNumberGenerator = s.rng("detail")
	var from_floor: bool = s.data["from_floor"]
	var r := Rect2(s.rect.position + Vector2(0.0, fp.floor_y), s.rect.size)
	var c: Vector2 = r.get_center()
	var f0: DamageGeom.Frame = DamageGeom.wall_frame(w, 0)
	var f1: DamageGeom.Frame = DamageGeom.wall_frame(w, 1)
	var m0: Material = face_material(ctx, w, 0, c.x)
	var m1: Material = face_material(ctx, w, 1, c.x)
	var core: Material = DamageGeom.brick() if w.exterior() else HouseMaterials.resolve(str(s.data["core"]))
	var scale := PackedFloat32Array([0.0 if from_floor else 1.0, 1.0, 1.0, 1.0])
	var dmax: float = minf(0.2, minf(r.size.x, r.size.y) * 0.25)
	var j: Array[PackedVector2Array] = DamageGeom.jagged(r, rng, 0.015, dmax, 0.06, scale)
	var batch: DamageGeom = out.exterior if w.exterior() else out.interior
	batch.ring(m0, f0, j[0], j[1], 0.004)
	batch.ring(m1, f1, j[0], j[1], 0.004)
	var t: float = 0.02 / maxf(absf(w.line.p1 - w.line.p0), 0.05)
	batch.band([[m0, 0.0, t], [core, t, 1.0 - t], [m1, 1.0 - t, 1.0]], j[1], f0, 0.004, f1, 0.004, c)
	var mid_p: float = (w.line.p0 + w.line.p1) * 0.5
	if not w.exterior():
		# Montants (cassés si la cloison s'est effondrée) et lattes arrachées.
		var k: int = ceili((r.position.x - 0.05) / 0.4)
		while k * 0.4 + 0.05 < r.end.x - 0.05:
			var u: float = k * 0.4 + 0.05
			k += 1
			if from_floor:
				var top: Vector3 = w.point(u, mid_p, r.end.y + 0.02)
				var tip: Vector3 = top + (Vector3.DOWN + w.u_axis() * rng.randf_range(-0.3, 0.3)).normalized() * rng.randf_range(0.15, 0.5)
				batch.stick(DamageGeom.wood_dark(), top, tip, 0.05, 0.08, w.p_axis())
				batch.splinters(DamageGeom.wood_dark(), tip, tip - top, rng, 0.05)
				var foot: Vector3 = w.point(u, mid_p, fp.floor_y)
				var ftip: Vector3 = foot + Vector3.UP * rng.randf_range(0.08, 0.35)
				batch.stick(DamageGeom.wood_dark(), foot, ftip, 0.05, 0.08, w.p_axis())
			elif rng.randf() < 0.6:
				batch.stick(DamageGeom.wood_dark(), w.point(u, mid_p, r.position.y - 0.02), w.point(u, mid_p, r.end.y + 0.02), 0.05, 0.08, w.p_axis())
		for side: int in 2:
			var pl: float = w.face_p(side) - HouseWall.face_sign(side) * 0.018
			for i: int in rng.randi_range(3, 7):
				var y: float = rng.randf_range(r.position.y + 0.05, r.end.y - 0.05)
				var from_lo: bool = rng.randf() < 0.5
				var u_edge: float = r.position.x - 0.03 if from_lo else r.end.x + 0.03
				var l: float = rng.randf_range(0.06, minf(0.4, r.size.x * 0.45))
				var droop: float = rng.randf_range(-0.12, 0.05)
				var a: Vector3 = w.point(u_edge, pl, y)
				var b: Vector3 = a + (w.u_axis() * (1.0 if from_lo else -1.0) + Vector3.UP * droop).normalized() * l
				batch.stick(DamageGeom.lath(), a, b, 0.035, 0.008, w.p_axis())
	else:
		# Briques déchaussées au bord de la brèche.
		for i: int in rng.randi_range(3, 8):
			var k: int = rng.randi_range(0, j[1].size() - 1)
			var q: Vector2 = j[1][k].lerp(c, rng.randf_range(0.0, 0.08))
			var pos: Vector3 = w.point(q.x, mid_p + rng.randf_range(-0.06, 0.06), q.y)
			var basis := Basis(w.u_axis(), Vector3.UP, w.p_axis()).rotated(Vector3.UP, rng.randf_range(-0.3, 0.3))
			batch.box_xf(DamageGeom.brick(), Transform3D(basis, pos), Vector3(0.21, 0.06, 0.1))
	# Gravats au pied des deux faces.
	var per_m2: float = float(param(s.arch, "rubble", 10.0))
	var amount: int = roundi(r.get_area() * per_m2) + (6 if from_floor else 2)
	for side: int in 2:
		var rid: int = w.room_at(side, c.x)
		if rid < 0:
			continue
		var n: float = HouseWall.face_sign(side)
		var base: Vector2 = w.plan_point(c.x, w.face_p(side) + n * (0.35 if from_floor else 0.25))
		var radius := Vector2(r.size.x * 0.6, 0.35 if from_floor else 0.22)
		if not w.along_x():
			radius = Vector2(radius.y, radius.x)
		var mats: Array[Material] = [m0 if side == 0 else m1, DamageGeom.plaster(), core]
		out.interior.rubble(rng, base, fp.floor_y, radius, amount if from_floor else amount / 2, mats,
			DamageGeom.lath() if not w.exterior() else null, fp.rooms[rid].rect.grow(-0.15))
