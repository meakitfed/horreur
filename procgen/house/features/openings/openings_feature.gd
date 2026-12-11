extends HouseFeature
## Ouvertures : portes, fenêtres et leurs huisseries, posées dans les trous des murs (la
## géométrie perce les murs et fait les embrasures ; les trous de dégâts, Kind.BREACH, n'ont rien).
##
## plan(ctx) : modèle (DoorArchetype, WindowArchetype, OpeningsStyle : archetypes/openings/,
## registre OpeningsRegistry) et état de chaque ouverture, bois et peintures de la maison,
## réservations (porte arrachée posée au sol, volets intérieurs, rideaux) ; publié dans
## ctx.data(&"openings") (OpeningsData).
## build(ctx, out) : battants HouseDoor (corps cinématiques interactifs, capteurs de passage) et
## leur dessin (un MultiMesh par variante, qui suit le battant) ; lointain extérieur simplifié
## (dormants, appuis, volets, planches, vitres) fusionné, affiché au-delà de FAR_BEGIN.
## build_detail(ctx, out) : haute définition streamée, sans collision : huisseries et seuils,
## chambranles moulurés, encadrements, fenêtres complètes, carreaux (sales, fêlés, cassés), volets,
## rideaux et tringles, planches clouées, battant arraché au sol. Maillages partagés entre toutes
## les maisons (OpeningMesh.cached) et instanciés par variante (MultiMesh).
## Données d'entrée : ctx.doors (gonds hinge, sens swing/room_swing, poignée handle_u()),
## ctx.windows (boarded, glass), ctx.walls, ctx.style, ctx.history (délabrement), ctx.palette.

## Distances (m) : le lointain simplifié s'affiche au-delà de FAR_BEGIN, la haute définition
## extérieure en deçà (fondu croisé sur MARGIN) ; détail intérieur et battants intérieurs.
const FAR_BEGIN := 26.0
const MARGIN := 4.0
const INTERIOR_VISIBLE := 45.0
const LEAF_VISIBLE := 30.0
const EXT_LEAF_VISIBLE := 60.0
## Hauteurs de fenêtre arrondies (au-dessus) pour partager les maillages.
const H_STEP := 0.04
const SHUTTER_GAP := 0.012
const WET_ROOMS: Array = [HousePlan.RoomType.BATHROOM, HousePlan.RoomType.KITCHEN]


func id() -> StringName:
	return &"openings"


# =============================================================================================
# plan
# =============================================================================================

func plan(ctx: HouseContext) -> void:
	var data := OpeningsData.new()
	var rng: RandomNumberGenerator = ctx.rng("openings/house")
	var decay: float = ctx.history.decay if ctx.history != null else 0.5
	var style_id: StringName = ctx.style.id if ctx.style != null else &"default"
	data.style = OpeningsRegistry.style_for(style_id)
	var st: OpeningsStyle = data.style
	# Bois et peintures de la maison.
	var wood_id: StringName = StringName(st.woods[_pick_w(rng, st.woods.size(), st.wood_weights)])
	var door_paint: Color = st.paints[rng.randi_range(0, st.paints.size() - 1)]
	var win_paint: Color = st.paints[rng.randi_range(0, st.paints.size() - 1)]
	var painted: bool = rng.randf() < st.paint_chance
	var win_painted: bool = rng.randf() < maxf(st.paint_chance, 0.7)
	var chip: float = clampf(decay * rng.randf_range(0.55, 1.0), 0.0, 0.9)
	var grime: float = 0.2 + decay * 0.6
	door_paint.a = 1.0 if painted else 0.0
	win_paint.a = 1.0 if win_painted else 0.0
	data.door_wood = OpeningMaterials.wood(wood_id, Color.WHITE, door_paint, chip, grime, 0.0)
	data.trim_wood = OpeningMaterials.wood(wood_id, Color.WHITE, door_paint if painted or rng.randf() < 0.5 else Color(0.8, 0.78, 0.72, 1.0), chip * 0.8, grime * 0.8, 0.0)
	data.window_wood = OpeningMaterials.wood(wood_id, Color.WHITE, win_paint, clampf(chip * 1.2, 0.0, 0.9), grime, 0.0)
	data.casing_profile = StringName(st.casing_profiles[rng.randi_range(0, st.casing_profiles.size() - 1)])
	data.casing_w = snappedf(rng.randf_range(st.casing_width.x, st.casing_width.y), 0.005)
	data.stone_surround = rng.randf() < st.stone_surround
	data.metal = OpeningMaterials.iron(clampf(0.2 + decay, 0.0, 1.0)) if rng.randf() < 0.7 else OpeningMaterials.brass(decay)
	var house_arch: DoorArchetype = _pick_door(rng, &"interior", style_id)
	var by_opening: Dictionary = {}
	for w: HouseWall in ctx.walls:
		for o: HousePlan.Opening in w.openings:
			by_opening[o] = w
	# Portes.
	for i: int in ctx.doors.size():
		var o: HousePlan.Opening = ctx.doors[i]
		if not o.has_leaf() or not by_opening.has(o):
			continue
		var r: RandomNumberGenerator = ctx.rng("openings/door/%d" % i)
		var info := OpeningsData.DoorInfo.new()
		info.opening = o
		info.wall = by_opening[o]
		info.role = _role(ctx, o)
		info.arch = house_arch if info.role == &"interior" and house_arch != null and r.randf() < 0.8 else _pick_door(r, info.role, style_id)
		if info.arch == null:
			continue
		_plan_door(ctx, data, info, r, decay, wood_id, door_paint, chip, grime)
		data.doors.append(info)
		await ctx.step()
	_clear_passages(data)
	# Fenêtres.
	var claimed: Dictionary = {} ## HouseWall -> Array[Vector2] (façade occupée par des volets)
	for i: int in ctx.windows.size():
		var o: HousePlan.Opening = ctx.windows[i]
		if o.kind != HousePlan.Kind.WINDOW or not by_opening.has(o):
			continue
		var r: RandomNumberGenerator = ctx.rng("openings/window/%d" % i)
		var info := OpeningsData.WindowInfo.new()
		info.opening = o
		info.wall = by_opening[o]
		_plan_window(ctx, data, info, r, decay, style_id, claimed)
		if info.arch != null:
			data.windows.append(info)
	ctx.publish(&"openings", data)


## Un battant ouvert, entrebâillé ou dégondé ne doit pas barrer le passage d'une autre porte
## ni son abord (0,9 m de part et d'autre du mur ; deux portes en angle) : on le referme par pas de 5° jusqu'à libérer le passage (fermé, il
## se pousse) ; un battant dégondé gênant devient simplement fermé.
func _clear_passages(data: OpeningsData) -> void:
	for info: OpeningsData.DoorInfo in data.doors:
		if not info.has_leaf_body():
			continue
		var degonde: bool = info.state == OpeningsData.DoorState.OFF_HINGE
		var a: float = deg_to_rad(86.0) if degonde else info.angle
		while a > 0.001 and _leaf_blocks(data, info, a):
			if degonde:
				info.state = OpeningsData.DoorState.CLOSED
				degonde = false
			a = maxf(a - deg_to_rad(5.0), 0.0)
		if not degonde:
			info.angle = a
			if a <= 0.001 and info.state != OpeningsData.DoorState.OFF_HINGE:
				info.state = OpeningsData.DoorState.CLOSED


func _leaf_blocks(data: OpeningsData, info: OpeningsData.DoorInfo, a: float) -> bool:
	var o: HousePlan.Opening = info.opening
	var d: Vector3 = info.wall.u_axis() * -o.hinge
	var dir: Vector3 = Basis(Vector3.UP, info.turn_sign * a) * d
	var piv: Vector3 = info.closed_xf.origin
	for other: OpeningsData.DoorInfo in data.doors:
		var o2: HousePlan.Opening = other.opening
		if other == info or o2.level != o.level:
			continue
		var w2: HouseWall = other.wall
		var p0: float = minf(w2.face_p(0), w2.face_p(1)) - 0.9
		var p1: float = maxf(w2.face_p(0), w2.face_p(1)) + 0.9
		var k: float = 0.1
		while k <= info.leaf_size.x:
			var q: Vector3 = piv + dir * k
			var u: float = q.x if w2.along_x() else q.z
			var pp: float = q.z if w2.along_x() else q.x
			if u > o2.u0() and u < o2.u1() and pp > p0 and pp < p1:
				return true
			k += 0.05
	return false


func _role(ctx: HouseContext, o: HousePlan.Opening) -> StringName:
	match o.kind:
		HousePlan.Kind.FRONT_DOOR:
			return &"front"
		HousePlan.Kind.BACK_DOOR:
			return &"back"
	var fp: FloorPlan = ctx.level(o.level)
	if fp.kind == FloorPlan.Kind.BASEMENT:
		return &"cellar"
	for rid: int in [o.room_a, o.room_b]:
		if rid < 0:
			continue
		var rm: HousePlan.Room = fp.rooms[rid]
		if rm.type == HousePlan.RoomType.STORAGE and rm.rect.get_area() < 3.2:
			return &"closet"
	return &"interior"


func _pick_door(rng: RandomNumberGenerator, role: StringName, style_id: StringName) -> DoorArchetype:
	var pool: Array = []
	for a: DoorArchetype in OpeningsRegistry.doors():
		if a.accepts(role, style_id):
			pool.append(a)
	if pool.is_empty():
		for a: DoorArchetype in OpeningsRegistry.doors():
			if a.roles.has(String(role)):
				pool.append(a)
	if pool.is_empty():
		pool.append_array(OpeningsRegistry.doors())
	return Archetype.pick(rng, pool) as DoorArchetype


func _plan_door(ctx: HouseContext, data: OpeningsData, info: OpeningsData.DoorInfo, r: RandomNumberGenerator, decay: float, wood_id: StringName,
		paint: Color, chip: float, grime: float) -> void:
	var o: HousePlan.Opening = info.opening
	var w: HouseWall = info.wall
	var a: DoorArchetype = info.arch
	var fp: FloorPlan = ctx.level(o.level)
	# Matériau du battant : bois du modèle s'il en impose un, sinon celui de la maison.
	var wid: StringName = wood_id
	if not a.woods.is_empty():
		wid = StringName(a.woods[r.randi_range(0, a.woods.size() - 1)])
	var p: Color = paint
	if r.randf() > a.paint_mult:
		p.a = 0.0
	var wet: float = 0.0
	for rid: int in [o.room_a, o.room_b]:
		if rid >= 0:
			wet = maxf(wet, ctx.wetness_at(o.level, fp.rooms[rid].rect.get_center()))
			if WET_ROOMS.has(fp.rooms[rid].type):
				wet = maxf(wet, 0.4)
	if info.role == &"front" or info.role == &"back":
		wet = maxf(wet, 0.5)
	info.swell = clampf(decay * r.randf_range(0.3, 1.0) + wet * 0.5, 0.0, 1.0)
	# Usure par paliers (écaillage de la maison, gonflement 0 / 0,5 / 1) : les battants d'une
	# maison partagent leurs maillages.
	info.swell = snappedf(info.swell, 0.5)
	info.wood = OpeningMaterials.wood(wid, Color.WHITE, p, chip, grime, info.swell)
	info.variant = r.randi_range(0, 2) if a.leaf == &"planks" else 0
	info.sound_seed = ctx.seed_for("openings/door_sound/%d" % data.doors.size())
	# Pose du battant.
	var s_dir: Vector3 = w.p_axis() * o.swing
	var d: Vector3 = w.u_axis() * -o.hinge
	info.hand = 1.0 if d.cross(Vector3.UP).dot(s_dir) > 0.0 else -1.0
	info.turn_sign = 1.0 if Vector3.UP.cross(d).dot(s_dir) > 0.0 else -1.0
	var lw: float = o.width - 2.0 * FrameModels.LINING - 0.006
	var lh: float = o.top - FrameModels.LINING - 0.004 - 0.008
	info.leaf_size = Vector3(lw, lh, a.thickness)
	var u_h: float = o.center + o.hinge * (o.width * 0.5 - FrameModels.LINING - 0.003)
	var swing_side: int = 1 if o.swing > 0.0 else 0
	var p_piv: float = w.face_p(swing_side) - o.swing * FrameModels.LEAF_INSET
	var x_axis: Vector3 = d * info.hand
	info.closed_xf = Transform3D(Basis(x_axis, Vector3.UP, x_axis.cross(Vector3.UP)), w.point(u_h, p_piv, fp.floor_y + 0.008))
	# État.
	var weights: PackedFloat32Array = a.state_weights.duplicate()
	while weights.size() < 6:
		weights.append(0.0)
	var broken: float = (0.3 + 1.7 * decay) * ctx.history.mod(&"doors_broken")
	for k: int in [OpeningsData.DoorState.OFF_HINGE, OpeningsData.DoorState.TORN, OpeningsData.DoorState.ABSENT]:
		weights[k] *= broken
	weights[OpeningsData.DoorState.OPEN] *= 0.7 + decay * 0.6
	info.state = Archetype.pick_index(r, weights)
	match info.state:
		OpeningsData.DoorState.OPEN:
			info.angle = deg_to_rad(r.randf_range(70.0, 92.0))
		OpeningsData.DoorState.AJAR:
			info.angle = deg_to_rad(r.randf_range(8.0, 35.0))
		OpeningsData.DoorState.OFF_HINGE:
			info.fixed_xf = _off_hinge_xf(info, r)
		OpeningsData.DoorState.TORN:
			if not _place_torn(ctx, info, r):
				info.state = OpeningsData.DoorState.ABSENT


## Battant sorti du gond du haut : ouvert, penché hors de son plan à l'opposé du passage, un peu
## affaissé et relevé pour que le coin libre frôle le sol.
func _off_hinge_xf(info: OpeningsData.DoorInfo, r: RandomNumberGenerator) -> Transform3D:
	var a: float = deg_to_rad(r.randf_range(74.0, 88.0))
	var open_xf: Transform3D = Transform3D(Basis(Vector3.UP, info.turn_sign * a) * info.closed_xf.basis, info.closed_xf.origin)
	var lw: float = info.leaf_size.x
	var lh: float = info.leaf_size.y
	# Côté du passage : le milieu de l'ouverture fermée, vu du battant ouvert.
	var mid: Vector3 = info.closed_xf * Vector3(info.hand * lw * 0.5, 0.0, 0.0)
	var lean_sign: float = -signf((mid - open_xf.origin).dot(open_xf.basis.z))
	if lean_sign == 0.0:
		lean_sign = 1.0
	var lean: float = deg_to_rad(r.randf_range(3.0, 6.0)) * lean_sign
	var droop: float = deg_to_rad(r.randf_range(1.5, 3.0))
	var pivot := Vector3(0.0, 0.25, 0.0)
	# Rotations locales autour du gond du bas : penché (axe x), affaissé (axe z, bout libre vers le bas).
	var rot := Basis(Vector3.RIGHT, -lean) * Basis(Vector3.BACK, -droop * info.hand)
	var local := Transform3D(Basis.IDENTITY, pivot) * Transform3D(rot, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)
	var lift: float = lw * sin(droop) + 0.01
	var xf: Transform3D = open_xf * local
	xf.origin.y += lift
	return xf


## Battant arraché, posé à plat au sol dans une pièce voisine (pose réservée) ; faux si rien ne va.
func _place_torn(ctx: HouseContext, info: OpeningsData.DoorInfo, r: RandomNumberGenerator) -> bool:
	var o: HousePlan.Opening = info.opening
	var fp: FloorPlan = ctx.level(o.level)
	var rid: int = o.room_swing if o.room_swing >= 0 else o.room_a
	if rid < 0:
		return false
	var room: HousePlan.Room = fp.rooms[rid]
	var inner: Rect2 = room.rect.grow(-0.2)
	var lw: float = info.leaf_size.x
	var lh: float = info.leaf_size.y
	var lt: float = info.leaf_size.z
	var region: SurfaceRegion = ctx.floors[room.uid]
	for attempt: int in 10:
		var yaw: float = r.randf_range(-PI, PI)
		var a := Vector3(cos(yaw), 0.0, sin(yaw))
		var b: Vector3 = Vector3.UP.cross(a)
		var c := Vector2(r.randf_range(inner.position.x, inner.end.x), r.randf_range(inner.position.y, inner.end.y))
		var origin := Vector3(c.x, fp.floor_y + lt + 0.003, c.y) - a * lw * 0.5 - b * lh * 0.5
		var corners: Array[Vector2] = []
		for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var q: Vector3 = origin + a * lw * k.x + b * lh * k.y
			corners.append(Vector2(q.x, q.z))
		var rect := Rect2(corners[0], Vector2.ZERO)
		var ok: bool = true
		for q: Vector2 in corners:
			rect = rect.expand(q)
			if not inner.has_point(q):
				ok = false
		if not ok:
			continue
		for h: Rect2 in region.holes:
			if h.intersects(rect):
				ok = false
		var box := AABB(Vector3(rect.position.x, fp.floor_y, rect.position.y), Vector3(rect.size.x, 0.1, rect.size.y))
		if not ok or not ctx.reservations.is_free(o.level, box, [&"door_clearance", &"window"]):
			continue
		info.fixed_xf = Transform3D(Basis(a, b, Vector3.UP), origin)
		ctx.reservations.reserve(o.level, rid, box, id(), &"torn_door")
		return true
	return false


func _plan_window(ctx: HouseContext, data: OpeningsData, info: OpeningsData.WindowInfo, r: RandomNumberGenerator, decay: float, style_id: StringName,
		claimed: Dictionary) -> void:
	var o: HousePlan.Opening = info.opening
	var w: HouseWall = info.wall
	var fp: FloorPlan = ctx.level(o.level)
	var st: OpeningsStyle = data.style
	var height: float = o.top - o.bottom
	info.kind = &"window"
	if fp.kind == FloorPlan.Kind.BASEMENT or height < 0.45:
		info.kind = &"vent"
	elif o.width <= 0.65:
		info.kind = &"small"
	var pool: Array = []
	for a: WindowArchetype in OpeningsRegistry.windows():
		if a.accepts(info.kind, style_id, o.width):
			pool.append(a)
	if pool.is_empty():
		for a: WindowArchetype in OpeningsRegistry.windows():
			if a.kinds.has(String(info.kind)):
				pool.append(a)
	info.arch = Archetype.pick(r, pool) as WindowArchetype
	if info.arch == null:
		return
	var a: WindowArchetype = info.arch
	info.t = w.line.p1 - w.line.p0
	info.mesh_h = ceilf((height - 0.001) / H_STEP) * H_STEP
	var side_out: int = OpeningsData.outside_side(w, o)
	info.xf = OpeningsData.face_xf(w, o, side_out, fp.floor_y + o.bottom)
	info.dirt = clampf(0.25 + decay * 0.6 + r.randf_range(-0.1, 0.1), 0.0, 1.0)
	# Carreaux.
	var n: int = WindowModels.layout(a, o.width, info.mesh_h, info.t).panes.size()
	for k: int in n:
		var x: float = r.randf()
		var state: int = OpeningsData.PANE_INTACT
		if o.boarded:
			state = OpeningsData.PANE_MISSING if x < 0.45 else (OpeningsData.PANE_SHARDS if x < 0.8 else r.randi_range(1, 3))
		elif o.glass:
			if x < 0.04 * (0.5 + decay):
				state = OpeningsData.PANE_SHARDS
			elif x < 0.16 * (0.5 + decay):
				state = r.randi_range(1, 3)
		else:
			state = OpeningsData.PANE_MISSING if x < 0.5 else (OpeningsData.PANE_SHARDS if x < 0.92 else r.randi_range(1, 3))
		info.pane_states.append(state)
	info.boards = r.randi_range(2, 4) if o.boarded and height > 0.5 else (1 if o.boarded else 0)
	# Volets extérieurs : la place est prise sur la façade (pas sur une autre ouverture ni sur
	# les volets d'une fenêtre voisine).
	if info.kind != &"vent" and r.randf() < st.shutter_chance * a.shutter_mult and not st.shutter_types.is_empty():
		info.shutter = StringName(st.shutter_types[_pick_w(r, st.shutter_types.size(), st.shutter_weights)])
		var sw: float = o.width * 0.5 + SHUTTER_GAP
		var free: Array[bool] = []
		for s: int in 2:
			var span := Vector2(o.u0() - sw - 0.04, o.u0()) if s == 0 else Vector2(o.u1(), o.u1() + sw + 0.04)
			free.append(_facade_free(w, o, span, claimed))
		for s: int in 2:
			var weights := PackedFloat32Array([0.6, 0.12, 0.12, 0.08 * (0.3 + decay), 0.04 + 0.2 * decay])
			if o.boarded:
				weights[OpeningsData.Shutter.CLOSED] = 0.0
			var state: int = Archetype.pick_index(r, weights)
			if not free[s] and state != OpeningsData.Shutter.CLOSED:
				state = OpeningsData.Shutter.CLOSED if not o.boarded and r.randf() < 0.4 else OpeningsData.Shutter.MISSING
			info.shutter_states[s] = state
			match state:
				OpeningsData.Shutter.OPEN:
					info.shutter_angles[s] = deg_to_rad(r.randf_range(172.0, 178.0))
				OpeningsData.Shutter.HALF:
					info.shutter_angles[s] = deg_to_rad(r.randf_range(100.0, 150.0))
				OpeningsData.Shutter.HANGING:
					info.shutter_angles[s] = deg_to_rad(r.randf_range(150.0, 172.0))
					info.shutter_tilt = deg_to_rad(r.randf_range(6.0, 16.0))
				_:
					info.shutter_angles[s] = 0.0
			if state == OpeningsData.Shutter.OPEN or state == OpeningsData.Shutter.HALF or state == OpeningsData.Shutter.HANGING:
				var span := Vector2(o.u0() - sw - 0.04, o.u0()) if s == 0 else Vector2(o.u1(), o.u1() + sw + 0.04)
				if not claimed.has(w):
					claimed[w] = []
				(claimed[w] as Array).append(span)
	var room_id: int = o.room_a
	var room: HousePlan.Room = fp.rooms[room_id] if room_id >= 0 else null
	var side_in: int = 1 - side_out
	var y0: float = fp.floor_y
	# Volets intérieurs (repliés contre le mur de part et d'autre) : place sur la face intérieure.
	if room != null and info.kind == &"window" and r.randf() < st.interior_shutter_chance * a.interior_shutter_mult:
		var sw: float = o.width * 0.5 + 0.01
		var r_lo: float = (room.rect.position.x if w.along_x() else room.rect.position.y) + 0.2
		var r_hi: float = (room.rect.end.x if w.along_x() else room.rect.end.y) - 0.2
		if o.u0() - sw >= r_lo and o.u1() + sw <= r_hi and _face_free(w, o, o.u0() - sw - 0.05, o.u1() + sw + 0.05):
			info.inner_shutters = true
			info.inner_open = r.randf() < 0.8
			_reserve_face(ctx, w, o, side_in, room_id, o.u0() - sw, o.u1() + sw, 0.08, y0 + o.bottom, y0 + o.top, &"window_shutter")
	# Rideaux.
	if room != null and info.kind != &"vent" and r.randf() < st.curtain_chance * a.curtain_mult * (1.0 - 0.4 * decay) and not st.fabrics.is_empty():
		var fab: StringName = StringName(st.fabrics[r.randi_range(0, st.fabrics.size() - 1)])
		var k: float = lerpf(1.0, 0.6, decay) * r.randf_range(0.85, 1.0)
		info.curtain = HouseMaterials.resolve("cat:" + String(fab), Color(k, k * 0.98, k * 0.94))
		info.curtain_long = info.kind == &"window" and r.randf() < st.long_curtain_chance
		info.curtain_state = Archetype.pick_index(r, PackedFloat32Array([0.5, 0.35, 0.1 + 0.25 * decay]))
		var bottom: float = y0 + 0.0 if info.curtain_long else y0 + o.bottom - 0.2
		_reserve_face(ctx, w, o, side_in, room_id, o.u0() - 0.3, o.u1() + 0.3, 0.16, bottom, fp.ceiling_y(), &"curtain")


## Façade libre sur span (le long du mur) : dans le mur, hors des autres ouvertures et volets.
func _facade_free(w: HouseWall, o: HousePlan.Opening, span: Vector2, claimed: Dictionary) -> bool:
	if span.x < w.line.a + HousePlan.EXT_T + 0.05 or span.y > w.line.b - HousePlan.EXT_T - 0.05:
		return false
	for other: HousePlan.Opening in w.openings:
		if other == o:
			continue
		if other.u1() + 0.08 > span.x and other.u0() - 0.08 < span.y:
			return false
	for c: Variant in claimed.get(w, []):
		var v: Vector2 = c
		if v.y > span.x and v.x < span.y:
			return false
	return true


func _face_free(w: HouseWall, o: HousePlan.Opening, u0: float, u1: float) -> bool:
	for other: HousePlan.Opening in w.openings:
		if other != o and other.u1() > u0 and other.u0() < u1:
			return false
	return true


## Réserve une bande au sol devant la face side du mur (profondeur depth), de u0 à u1.
func _reserve_face(ctx: HouseContext, w: HouseWall, o: HousePlan.Opening, side: int, room_id: int, u0: float, u1: float,
		depth: float, y0: float, y1: float, kind: StringName) -> void:
	var p: float = w.face_p(side)
	var q: float = p + HouseWall.face_sign(side) * depth
	var a: Vector2 = w.plan_point(u0, minf(p, q))
	var b: Vector2 = w.plan_point(u1, maxf(p, q))
	var rect := Rect2(a.min(b), (a - b).abs())
	ctx.reservations.reserve_rect(o.level, room_id, rect, y0, y1, id(), kind)


static func _pick_w(rng: RandomNumberGenerator, n: int, weights: PackedFloat32Array) -> int:
	var ws := PackedFloat32Array()
	for i: int in n:
		ws.append(weights[i] if i < weights.size() else 1.0)
	return maxi(Archetype.pick_index(rng, ws), 0)


# =============================================================================================
# build : battants (corps, interaction, dessin) et lointain extérieur
# =============================================================================================

func build(ctx: HouseContext, out: Node3D) -> void:
	var data: OpeningsData = OpeningsData.of(ctx)
	if data == null:
		return
	for i: int in data.doors.size():
		var info: OpeningsData.DoorInfo = data.doors[i]
		if not info.has_leaf_body():
			continue
		var door := HouseDoor.new()
		door.name = "Door%d" % i
		door.setup(info.closed_xf, info.turn_sign, info.leaf_size, info.hand, info.angle, info.sound_seed)
		if info.state == OpeningsData.DoorState.OFF_HINGE:
			door.setup_fixed(info.fixed_xf)
		out.add_child(door)
		var sensor: Area3D = door.make_sensor()
		if sensor != null:
			out.add_child(sensor)
		info.door = door
		await ctx.step()
	# Battants extérieurs : dessinés en permanence (vus de la rue) ; les intérieurs le sont par
	# le détail.
	await _draw_leaves(ctx, data, out, true, EXT_LEAF_VISIBLE)
	await _build_far(ctx, data, out)


## Dessin des battants (un MultiMesh par variante, lié aux corps HouseDoor qui le font suivre).
## exterior : portes d'entrée et de derrière, sinon les autres.
func _draw_leaves(ctx: HouseContext, data: OpeningsData, out: Node3D, exterior: bool, visible_end: float) -> void:
	var groups: Dictionary = {} ## clé -> [mesh, Array[HouseDoor]]
	for info: OpeningsData.DoorInfo in data.doors:
		if info.door == null or (info.role == &"front" or info.role == &"back") != exterior:
			continue
		var spec: DoorModels.LeafSpec = _leaf_spec(data, info)
		var key: String = spec.key()
		if not groups.has(key):
			groups[key] = [DoorModels.leaf(spec), [] as Array[HouseDoor]]
			await ctx.step()
		(groups[key][1] as Array[HouseDoor]).append(info.door)
	var k: int = 0
	for key: String in groups:
		var g: Array = groups[key]
		var doors: Array[HouseDoor] = g[1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g[0]
		mm.instance_count = doors.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Leaves%d" % k
		mmi.multimesh = mm
		_range(mmi, visible_end, 0.0)
		out.add_child(mmi)
		for j: int in doors.size():
			doors[j].bind_visual(mm, j, mmi)
		k += 1


func _leaf_spec(data: OpeningsData, info: OpeningsData.DoorInfo) -> DoorModels.LeafSpec:
	var spec := DoorModels.LeafSpec.new()
	spec.arch = info.arch
	spec.w = info.leaf_size.x
	spec.h = info.leaf_size.y
	spec.t = info.leaf_size.z
	spec.hand = info.hand
	spec.wood = info.wood
	spec.metal = OpeningMaterials.brass(0.6) if info.arch.brass else data.metal
	spec.glass = OpeningMaterials.glass(0.4 + 0.4 * info.swell, 0) if not info.arch.glazed_rows.is_empty() else null
	spec.swell = info.swell
	spec.variant = info.variant
	return spec


## Lointain extérieur simplifié (fusionné) : dormants et croisillons, appuis, vitres, volets,
## planches, chambranles des portes extérieures. Caché en deçà de FAR_BEGIN (la haute définition
## du détail prend le relais).
func _build_far(ctx: HouseContext, data: OpeningsData, out: Node3D) -> void:
	var pal: HousePalette = ctx.palette
	var ext := HouseMeshBatch.new()
	var glass: HouseMeshBatch = ext ## Une seule instance par maison (2 surfaces : bois, verre).
	for info: OpeningsData.WindowInfo in data.windows:
		var o: HousePlan.Opening = info.opening
		var a: WindowArchetype = info.arch
		var w: float = o.width
		var h: float = o.top - o.bottom
		var xf: Transform3D = info.xf
		var l: WindowModels.Layout = WindowModels.layout(a, w, h, info.t)
		var zc: float = (l.zf0 + l.zf1) * 0.5
		_fbox(ext, pal.trim, xf, Vector3(-w * 0.5 - 0.05, -0.07, l.zf1 - 0.01), Vector3(w * 0.5 + 0.05, 0.0, 0.05))
		if a.leaves > 0:
			var fw: float = a.frame_w + a.sash_w
			_fbox(ext, pal.trim, xf, Vector3(-w * 0.5, 0, l.zf0), Vector3(-w * 0.5 + fw, h, l.zf1))
			_fbox(ext, pal.trim, xf, Vector3(w * 0.5 - fw, 0, l.zf0), Vector3(w * 0.5, h, l.zf1))
			_fbox(ext, pal.trim, xf, Vector3(-w * 0.5, h - fw, l.zf0), Vector3(w * 0.5, h, l.zf1))
			_fbox(ext, pal.trim, xf, Vector3(-w * 0.5, 0, l.zf0), Vector3(w * 0.5, fw * 1.2, l.zf1))
			if a.leaves == 2:
				_fbox(ext, pal.trim, xf, Vector3(-0.05, 0, l.zf0), Vector3(0.05, h, l.zf1))
			var any_glass: bool = false
			for s: int in info.pane_states:
				any_glass = any_glass or s < OpeningsData.PANE_SHARDS
			if any_glass:
				var g0: Vector3 = xf * Vector3(-w * 0.5, 0, zc)
				var g1: Vector3 = xf * Vector3(w * 0.5, 0, zc)
				var g2: Vector3 = xf * Vector3(w * 0.5, h, zc)
				var g3: Vector3 = xf * Vector3(-w * 0.5, h, zc)
				glass.quad(pal.glass, g0, g1, g2, g3, xf.basis.z)
		elif a.bars > 0:
			for i: int in a.bars:
				var x: float = lerpf(-w * 0.5, w * 0.5, (i + 1.0) / (a.bars + 1.0))
				_fbox(ext, pal.trim, xf, Vector3(x - 0.01, 0, -info.t * 0.5 - 0.01), Vector3(x + 0.01, h, -info.t * 0.5 + 0.01))
		for s: int in 2:
			var xs: Transform3D = _shutter_xf(data, info, s)
			if xs == Transform3D.IDENTITY:
				continue
			ext.box_xf(pal.trim, xs * Transform3D(Basis.IDENTITY, Vector3(_shutter_hand(s) * (w * 0.5 + SHUTTER_GAP) * 0.5, (h + 0.02) * 0.5, 0.0)),
				Vector3(w * 0.5 + SHUTTER_GAP, h + 0.02, WindowModels.SHUTTER_T))
		for b: Transform3D in _board_xfs(ctx, info):
			ext.box_xf(pal.trim, b, Vector3(w + 0.3, 0.14, 0.025))
	for info: OpeningsData.DoorInfo in data.doors:
		if info.role != &"front" and info.role != &"back":
			continue
		var o: HousePlan.Opening = info.opening
		var side: int = OpeningsData.outside_side(info.wall, o)
		var xf: Transform3D = OpeningsData.face_xf(info.wall, o, side, ctx.level(o.level).floor_y)
		var cw: float = data.casing_w
		var hw: float = o.width * 0.5
		_fbox(ext, pal.trim, xf, Vector3(-hw - cw, 0, 0), Vector3(-hw, o.top + cw, 0.02))
		_fbox(ext, pal.trim, xf, Vector3(hw, 0, 0), Vector3(hw + cw, o.top + cw, 0.02))
		_fbox(ext, pal.trim, xf, Vector3(-hw, o.top, 0), Vector3(hw, o.top + cw, 0.02))
	await HouseMeshBatch.bake_many([ext] as Array[HouseMeshBatch], ctx)
	var e: MeshInstance3D = HouseMeshBatch.add_instance(out, "FarExterior", ext, true, 0.0)
	if e != null:
		_range(e, 0.0, FAR_BEGIN)


func _fbox(batch: HouseMeshBatch, mat: Material, xf: Transform3D, lo: Vector3, hi: Vector3) -> void:
	batch.box_xf(mat, xf * Transform3D(Basis.IDENTITY, (lo + hi) * 0.5), (hi - lo).abs())


## Plage de visibilité (fondu) : end > 0 : jusqu'à end ; begin > 0 : à partir de begin.
static func _range(gi: GeometryInstance3D, end: float, begin: float) -> void:
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if end > 0.0:
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = MARGIN
	if begin > 0.0:
		gi.visibility_range_begin = begin
		gi.visibility_range_begin_margin = MARGIN


# --- Poses partagées (lointain et détail) ------------------------------------------------------

static func _shutter_hand(s: int) -> float:
	return 1.0 if s == 0 else -1.0


## Pose d'un volet extérieur (repère de la maison) ; IDENTITY s'il n'y en a pas.
func _shutter_xf(data: OpeningsData, info: OpeningsData.WindowInfo, s: int) -> Transform3D:
	if info.shutter == &"" or info.shutter_states[s] == OpeningsData.Shutter.MISSING:
		return Transform3D.IDENTITY
	var w: float = info.opening.width
	var hand: float = _shutter_hand(s)
	var zp: float = WindowModels.SHUTTER_T * 0.5 + 0.004 + (0.024 if data.stone_surround else 0.0)
	var a: float = info.shutter_angles[s]
	# Volet gauche (s = 0) : fermé vers +x, s'ouvre vers +z puis contre la façade (-x).
	var dir := Vector3(hand * cos(a), 0.0, sin(a))
	var x_axis: Vector3 = dir * hand
	var b := Basis(x_axis, Vector3.UP, x_axis.cross(Vector3.UP))
	var local := Transform3D(b, Vector3(-hand * (w * 0.5 + SHUTTER_GAP), 0.004, zp))
	if info.shutter_states[s] == OpeningsData.Shutter.HANGING:
		# Un gond lâché : pivote autour du gond du haut, le bout libre tombe.
		var top := Vector3(0.0, info.opening.top - info.opening.bottom - 0.12, 0.0)
		local = local * Transform3D(Basis.IDENTITY, top) * Transform3D(Basis(Vector3.BACK, -info.shutter_tilt * hand), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -top)
	return info.xf * local


## Planches clouées (repère de la maison) : centre et inclinaison (déterministe).
func _board_xfs(ctx: HouseContext, info: OpeningsData.WindowInfo) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if info.boards <= 0:
		return out
	var o: HousePlan.Opening = info.opening
	var r: RandomNumberGenerator = ctx.rng("openings/boards/%d_%d" % [o.level, int(o.center * 100.0 + o.line * 1000.0)])
	var h: float = o.top - o.bottom
	var zb: float = 0.016 + (0.045 if info.shutter != &"" else 0.0)
	for k: int in info.boards:
		var t: float = (float(k) + 0.5) / float(info.boards)
		var y: float = lerpf(0.12, h - 0.12, t) + r.randf_range(-0.05, 0.05)
		if info.boards == 1:
			y = h * 0.5
		var tilt: float = r.randf_range(-0.22, 0.22)
		out.append(info.xf * Transform3D(Basis(Vector3.BACK, tilt), Vector3(r.randf_range(-0.05, 0.05), y, zb + k * 0.002)))
	return out


# =============================================================================================
# build_detail : haute définition (sans collision)
# =============================================================================================

## Liste de dessin : clé -> [maillage, transformations, fin de visibilité, ombres].
class DrawList:
	var items: Dictionary = {}

	func add(key: String, mesh: Mesh, xf: Transform3D, end: float, shadows: bool = true) -> void:
		if not items.has(key):
			items[key] = [mesh, [] as Array[Transform3D], end, shadows]
		(items[key][1] as Array[Transform3D]).append(xf)


func build_detail(ctx: HouseContext, out: Node3D) -> void:
	var data: OpeningsData = OpeningsData.of(ctx)
	if data == null:
		return
	var dl := DrawList.new()
	var pal: HousePalette = ctx.palette
	for info: OpeningsData.DoorInfo in data.doors:
		_detail_door(ctx, data, info, dl, pal)
		await ctx.step()
	for info: OpeningsData.WindowInfo in data.windows:
		_detail_window(ctx, data, info, dl, pal)
		await ctx.step()
	await _draw_leaves(ctx, data, out, false, LEAF_VISIBLE)
	await _merge(ctx, dl, out)


## Fusionne les maillages partagés de la liste en un maillage par plage de visibilité (une
## surface par matériau) : quelques nœuds et draw calls par maison, au lieu d'un par variante.
func _merge(ctx: HouseContext, dl: DrawList, out: Node3D) -> void:
	var groups: Dictionary = {} ## "fin|ombres" -> [Dictionary Material -> SurfaceTool, Array[Material], fin, ombres]
	var n: int = 0
	for key: String in dl.items:
		var it: Array = dl.items[key]
		var mesh: Mesh = it[0]
		var xfs: Array[Transform3D] = it[1]
		var gk: String = "%.1f|%s" % [it[2], it[3]]
		if not groups.has(gk):
			groups[gk] = [{}, [] as Array[Material], it[2], it[3]]
		var g: Array = groups[gk]
		var tools: Dictionary = g[0]
		for xf: Transform3D in xfs:
			for si: int in mesh.get_surface_count():
				var mat: Material = mesh.surface_get_material(si)
				if not tools.has(mat):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					tools[mat] = st
					(g[1] as Array[Material]).append(mat)
				(tools[mat] as SurfaceTool).append_from(mesh, si, xf)
		n += 1
		if n % 6 == 0:
			await ctx.step()
	var k: int = 0
	for gk: String in groups:
		var g: Array = groups[gk]
		var tools: Dictionary = g[0]
		var am := ArrayMesh.new()
		for mat: Material in (g[1] as Array[Material]):
			(tools[mat] as SurfaceTool).commit(am)
			am.surface_set_material(am.get_surface_count() - 1, mat)
		var mi := MeshInstance3D.new()
		mi.name = "Merged%d" % k
		mi.mesh = am
		if not g[3]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_range(mi, g[2], 0.0)
		out.add_child(mi)
		k += 1
		await ctx.step()


func _detail_door(ctx: HouseContext, data: OpeningsData, info: OpeningsData.DoorInfo, dl: DrawList, pal: HousePalette) -> void:
	var o: HousePlan.Opening = info.opening
	var w: HouseWall = info.wall
	var fp: FloorPlan = ctx.level(o.level)
	var t: float = w.line.p1 - w.line.p0
	var exterior: bool = info.role == &"front" or info.role == &"back"
	var end_in: float = FAR_BEGIN if exterior else INTERIOR_VISIBLE
	# Huisserie et seuil dans l'embrasure.
	var thr: StringName = info.arch.threshold
	if thr == &"none" and info.role == &"interior" and int(o.center * 20.0) % 3 == 0:
		thr = &"wood"
	var lining: ArrayMesh = FrameModels.lining(o.width, o.top, t, o.swing, info.leaf_size.z, thr, data.trim_wood, pal.foundation_wet)
	dl.add("lin|%d" % lining.get_instance_id(), lining, OpeningsData.through_xf(w, o, fp.floor_y), end_in)
	# Chambranles sur chaque face (encadrement de pierre dehors si le style en a).
	for side: int in 2:
		var room: int = w.room_at(side, o.center)
		var xf: Transform3D = OpeningsData.face_xf(w, o, side, fp.floor_y)
		if room < 0 and data.stone_surround:
			var sm: ArrayMesh = FrameModels.surround(o.width, o.top, 0.14, pal.foundation_wet)
			dl.add("sur|%d" % sm.get_instance_id(), sm, xf, FAR_BEGIN)
			continue
		var cm: ArrayMesh = FrameModels.casing(data.casing_profile, o.width, o.top, _casing_w(ctx, data, w, o, side), data.trim_wood)
		dl.add("cas|%d" % cm.get_instance_id(), cm, xf, FAR_BEGIN if room < 0 else INTERIOR_VISIBLE)
	if info.state == OpeningsData.DoorState.TORN:
		var leaf: ArrayMesh = DoorModels.leaf(_torn_spec(data, info))
		dl.add("torn|%d" % leaf.get_instance_id(), leaf, info.fixed_xf, INTERIOR_VISIBLE)


## Largeur du chambranle d'une porte sur la face side : celle de la maison, réduite si un
## interrupteur (réservation &"switch" de la feature lighting) est posé tout contre.
func _casing_w(ctx: HouseContext, data: OpeningsData, w: HouseWall, o: HousePlan.Opening, side: int) -> float:
	var cw: float = data.casing_w
	var fp: FloorPlan = ctx.level(o.level)
	var p: float = w.face_p(side) + HouseWall.face_sign(side) * 0.1
	var a: Vector3 = w.point(o.u0() - cw - 0.3, p, fp.floor_y + 1.0)
	var b: Vector3 = w.point(o.u1() + cw + 0.3, p, fp.floor_y + 1.2)
	var probe := AABB(a.min(b), (b - a).abs()).grow(0.05)
	for e: HouseReservations.Entry in ctx.reservations.query(o.level, probe, [&"switch"] as Array[StringName]):
		var c: Vector3 = e.box.get_center()
		var u: float = c.x if w.along_x() else c.z
		# La plaque (≈ 8 cm) est centrée 17 cm devant le mur, au milieu de la réservation.
		var gap: float = absf(u - o.center) - o.width * 0.5 - 0.05
		cw = minf(cw, maxf(gap, 0.045))
	return snappedf(cw, 0.005)


func _torn_spec(data: OpeningsData, info: OpeningsData.DoorInfo) -> DoorModels.LeafSpec:
	var spec: DoorModels.LeafSpec = _leaf_spec(data, info)
	spec.hand = 1.0
	return spec


func _detail_window(ctx: HouseContext, data: OpeningsData, info: OpeningsData.WindowInfo, dl: DrawList, pal: HousePalette) -> void:
	var o: HousePlan.Opening = info.opening
	var a: WindowArchetype = info.arch
	var w: float = o.width
	var h: float = info.mesh_h
	var xf: Transform3D = info.xf
	var fp: FloorPlan = ctx.level(o.level)
	var spec := WindowModels.WinSpec.new()
	spec.arch = a
	spec.w = w
	spec.h = h
	spec.t = info.t
	spec.wood = data.window_wood
	spec.metal = data.metal
	spec.stone = pal.foundation_wet
	spec.sill_wood = data.trim_wood
	var frame: ArrayMesh = WindowModels.frame(spec)
	dl.add("win|%d" % frame.get_instance_id(), frame, xf, FAR_BEGIN)
	# Carreaux : un quad unité par carreau, matériau selon son état.
	var l: WindowModels.Layout = WindowModels.layout(a, w, h, info.t)
	for i: int in mini(l.panes.size(), info.pane_states.size()):
		var r: Rect2 = l.panes[i]
		var s: int = info.pane_states[i]
		if s == OpeningsData.PANE_MISSING:
			continue
		var pxf: Transform3D = xf * Transform3D(Basis.from_scale(Vector3(r.size.x, r.size.y, 1.0)), Vector3(r.position.x, r.position.y, l.glass_z))
		var gm: Material = OpeningMaterials.glass(info.dirt, s if s < OpeningsData.PANE_SHARDS else 0)
		var mesh: ArrayMesh = WindowModels.shards(gm, i % 3) if s == OpeningsData.PANE_SHARDS else WindowModels.pane(gm)
		dl.add("pane|%d" % mesh.get_instance_id(), mesh, pxf, FAR_BEGIN, false)
	var t: float = info.t
	var side_out: int = OpeningsData.outside_side(info.wall, o)
	# Chambranle intérieur.
	if a.casing:
		var ixf: Transform3D = OpeningsData.face_xf(info.wall, o, 1 - side_out, fp.floor_y + o.bottom)
		var cm: ArrayMesh = FrameModels.casing(data.casing_profile, w, h, data.casing_w * 0.9, data.trim_wood)
		dl.add("cas|%d" % cm.get_instance_id(), cm, ixf, INTERIOR_VISIBLE)
	if data.stone_surround and info.kind != &"vent":
		var sm: ArrayMesh = FrameModels.surround(w, h, 0.12, pal.foundation_wet)
		dl.add("sur|%d" % sm.get_instance_id(), sm, xf, FAR_BEGIN)
	# Volets extérieurs.
	for s: int in 2:
		var sxf: Transform3D = _shutter_xf(data, info, s)
		if sxf == Transform3D.IDENTITY:
			continue
		var sm: ArrayMesh = WindowModels.shutter(info.shutter, w * 0.5 + SHUTTER_GAP, o.top - o.bottom + 0.016, data.window_wood, data.metal, _shutter_hand(s))
		dl.add("sh|%d" % sm.get_instance_id(), sm, sxf, FAR_BEGIN)
	# Volets intérieurs (repliés contre le mur ou fermés).
	if info.inner_shutters:
		for s: int in 2:
			var hand: float = _shutter_hand(s)
			var ang: float = deg_to_rad(176.0) if info.inner_open else 0.0
			var dir := Vector3(hand * cos(ang), 0.0, -sin(ang))
			var x_axis: Vector3 = dir * hand
			var b := Basis(x_axis, Vector3.UP, x_axis.cross(Vector3.UP))
			var local := Transform3D(b, Vector3(-hand * (w * 0.5), 0.006, -t - 0.045))
			var sm: ArrayMesh = WindowModels.shutter(&"panel", w * 0.5 + 0.005, o.top - o.bottom - 0.012, data.window_wood, data.metal, hand)
			dl.add("sh|%d" % sm.get_instance_id(), sm, xf * local, INTERIOR_VISIBLE)
	# Rideaux et tringle.
	if info.curtain != null:
		var top_room: float = fp.ceiling_y() - (fp.floor_y + o.bottom) - 0.05
		var y_rod: float = minf(o.top - o.bottom + 0.17, top_room)
		var z: float = -t - 0.1
		var rod_len: float = snappedf(w + 0.5, 0.05)
		var rod_mat: Material = data.metal
		var rod: ArrayMesh = WindowModels.rod(rod_len, rod_mat)
		dl.add("rod|%d" % rod.get_instance_id(), rod, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y_rod, z)), INTERIOR_VISIBLE)
		var bottom: float = -o.bottom + 0.015 if info.curtain_long else -0.16
		var ch: float = snappedf(y_rod - 0.02 - bottom, 0.05)
		var x_l: float = -rod_len * 0.5 + 0.03
		var x_r: float = rod_len * 0.5 - 0.03
		var variant: int = int(absf(o.center) * 10.0) % 3
		match info.curtain_state:
			OpeningsData.Curtain.OPEN:
				var cw: float = 0.3
				var cm: ArrayMesh = WindowModels.curtain(info.curtain, cw, ch, 0, variant)
				dl.add("cur|%d" % cm.get_instance_id(), cm, xf * Transform3D(Basis.IDENTITY, Vector3(x_l, y_rod - 0.02, z)), INTERIOR_VISIBLE)
				dl.add("cur|%d" % cm.get_instance_id(), cm, xf * Transform3D(Basis.IDENTITY, Vector3(x_r - cw, y_rod - 0.02, z)), INTERIOR_VISIBLE)
			_:
				var half: float = snappedf(rod_len * 0.5 - 0.02, 0.05)
				var cm: ArrayMesh = WindowModels.curtain(info.curtain, half, ch, 1, variant)
				dl.add("cur|%d" % cm.get_instance_id(), cm, xf * Transform3D(Basis.IDENTITY, Vector3(x_l, y_rod - 0.02, z)), INTERIOR_VISIBLE)
				if info.curtain_state == OpeningsData.Curtain.TORN:
					# Déchiré : l'autre pan pend d'un seul crochet, en lambeaux.
					var tm: ArrayMesh = WindowModels.curtain(info.curtain, half, ch * 0.85, 2, variant)
					var anchor := Vector3(x_r - half, y_rod - 0.02, z - 0.01)
					dl.add("cur|%d" % tm.get_instance_id(), tm, xf * Transform3D(Basis(Vector3.BACK, 0.22), anchor), INTERIOR_VISIBLE)
				else:
					dl.add("cur|%d" % cm.get_instance_id(), cm, xf * Transform3D(Basis.IDENTITY, Vector3(x_r - half, y_rod - 0.02, z - 0.012)), INTERIOR_VISIBLE)
	# Planches clouées.
	var boards: Array[Transform3D] = _board_xfs(ctx, info)
	if not boards.is_empty():
		var bw: Material = OpeningMaterials.wood(&"weathered_brown_planks", Color.WHITE, Color(0, 0, 0, 0), 0.0, 0.6, 0.0)
		var bm: ArrayMesh = WindowModels.board(snappedf(w + 0.3, 0.05), 0.14, bw, OpeningMaterials.iron(1.0))
		for b: Transform3D in boards:
			dl.add("board|%d" % bm.get_instance_id(), bm, b, FAR_BEGIN)
