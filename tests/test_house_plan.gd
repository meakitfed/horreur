extends TestCase
## Plans de maison sur 600 graines : toutes les pièces de tous les niveaux accessibles depuis
## l'entrée (portes et escaliers), porte d'entrée, emprise dans HousePlan.MAX_SIZE, niveaux
## inscrits dans le rez-de-chaussée, cage d'escalier alignée, pente des volées, types de pièces
## par niveau, distribution des tirages (sous-sol, étages, selon les styles), style déterministe,
## sous-sol refusé près de l'eau, proportions des pièces (hors couloir et escalier).

const COUNT := 600
## Rapport long/court maximal d'une pièce, et part maximale des pièces au-delà de 2.
const ASPECT_MAX := 2.5
const ELONGATED_SHARE := 0.1

var _rooms: int = 0
var _elongated: int = 0


func run(_tree: SceneTree) -> void:
	var shapes: Array[int] = [0, 0, 0]
	var basements: Array[int] = [0, 0, 0]
	var uppers: Array[int] = [0, 0, 0]
	var partial_upper: int = 0
	var max_attempts: int = 0
	var styles: Dictionary = {}
	var t0: int = Time.get_ticks_msec()
	for s: int in COUNT:
		var plan := HousePlan.new(s * 7919 + 13)
		styles[plan.style.id] = int(styles.get(plan.style.id, 0)) + 1
		check(plan.style == HouseArchetypes.style_for_seed(plan.house_seed), "style non déterministe : graine %d" % plan.house_seed)
		shapes[plan.shape] += 1
		basements[plan.basement] += 1
		uppers[plan.uppers] += 1
		max_attempts = maxi(max_attempts, plan.attempts)
		var d: String = plan.describe()
		var b: Rect2 = plan.bounds()
		check(plan.reachable().size() == plan.room_count(), "pièces inaccessibles : " + d)
		check(plan.front_door() != null, "pas de porte d'entrée : " + d)
		check(b.size.x <= HousePlan.MAX_SIZE.x + 0.01 and b.size.y <= HousePlan.MAX_SIZE.y + 0.01, "emprise trop grande : " + d)
		check(plan.attempts <= 40, "trop d'essais (%d) : %s" % [plan.attempts, d])
		check(plan.levels.size() == 1 + plan.uppers + (0 if plan.basement == HousePlan.Basement.NONE else 1), "niveaux : " + d)
		if plan.uppers > 0 and plan.top().footprint.size() < plan.blocks.size():
			partial_upper += 1
		_check_levels(plan, d)
		_check_stairs(plan, d)
	print("styles %s ; formes [rect, L, T] = %s ; sous-sol [aucun, partiel, total] = %s ; étages [0, 1, 2] = %s (étage partiel : %d) ; %d essais au plus ; %d ms" % [
		styles, shapes, basements, uppers, partial_upper, max_attempts, Time.get_ticks_msec() - t0])
	check(_elongated <= _rooms * ELONGATED_SHARE, "trop de pièces allongées (rapport >= 2) : %d sur %d" % [_elongated, _rooms])
	# Distribution : chaque tirage proche du mélange des poids des styles (marge large, 600 plans).
	var eb: Array[float] = _mix(func(st: HouseStyle) -> Array[float]: return HousePlan._weights(st.basement_weights, HousePlan.BASEMENT_WEIGHTS))
	var eu: Array[float] = _mix(func(st: HouseStyle) -> Array[float]: return HousePlan._weights(st.upper_weights, HousePlan.UPPER_WEIGHTS))
	for k: int in 3:
		check(absf(basements[k] - COUNT * eb[k]) < COUNT * eb[k] * 0.35 + 10.0, "sous-sol %s : %d plans pour ~%.0f attendus" % [HousePlan.BASEMENT_NAMES[k], basements[k], COUNT * eb[k]])
		check(absf(uppers[k] - COUNT * eu[k]) < COUNT * eu[k] * 0.35 + 10.0, "%d étage(s) : %d plans pour ~%.0f attendus" % [k, uppers[k], COUNT * eu[k]])
	# Chaque style est tiré, et le plan d'une graine a toujours le même style.
	for st: HouseStyle in HouseArchetypes.styles():
		check(styles.get(st.id, 0) > 0, "style %s jamais tiré" % st.id)
	check(partial_upper > 0, "aucun étage partiel sur une maison en L ou en T")
	# Eau trop proche : jamais de sous-sol ; déterminisme.
	for s: int in 40:
		var plan := HousePlan.new(s * 31 + 5, 0.5)
		check(plan.basement == HousePlan.Basement.NONE, "sous-sol malgré l'eau : " + plan.describe())
		check(HousePlan.new(s * 31 + 5, 0.5).describe() == plan.describe(), "plan non déterministe : graine %d" % plan.house_seed)


func _check_levels(plan: HousePlan, d: String) -> void:
	for fp: FloorPlan in plan.levels:
		for room: HousePlan.Room in fp.rooms:
			# Niveau inscrit dans l'emprise du rez-de-chaussée.
			var r: Rect2 = room.rect.grow(-0.05)
			for p: Vector2 in [r.position, r.end, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.get_center()]:
				check(plan.is_inside(p), "%s : pièce %d hors de l'emprise : %s" % [FloorPlan.KIND_NAMES[fp.kind], room.id, d])
			var t: int = room.type
			if t != HousePlan.RoomType.CORRIDOR and t != HousePlan.RoomType.STAIRS:
				var aspect: float = maxf(room.rect.size.x, room.rect.size.y) / minf(room.rect.size.x, room.rect.size.y)
				check(aspect <= ASPECT_MAX, "pièce trop allongée (%.2f x %.2f) : %s" % [room.rect.size.x, room.rect.size.y, d])
				_rooms += 1
				if aspect >= 2.0:
					_elongated += 1
			match fp.kind:
				FloorPlan.Kind.BASEMENT:
					check(t in [HousePlan.RoomType.STAIRS, HousePlan.RoomType.CELLAR, HousePlan.RoomType.STORAGE], "type %s au sous-sol : %s" % [HousePlan.TYPE_NAMES[t], d])
				FloorPlan.Kind.UPPER:
					check(t in [HousePlan.RoomType.STAIRS, HousePlan.RoomType.BEDROOM, HousePlan.RoomType.BATHROOM, HousePlan.RoomType.STORAGE], "type %s à l'étage : %s" % [HousePlan.TYPE_NAMES[t], d])
				_:
					check(t != HousePlan.RoomType.CELLAR, "cave au rez-de-chaussée : " + d)
					check(plan.uppers == 0 or t != HousePlan.RoomType.BATHROOM, "salle de bain au rez-de-chaussée malgré l'étage : " + d)
		# Ni porte ni fenêtre sur la cloison qui longe la volée.
		for o: HousePlan.Opening in fp.openings:
			var on_flight: bool = fp.on_flight_side(o.room_a, o.along_x, o.line) or (o.room_b >= 0 and fp.on_flight_side(o.room_b, o.along_x, o.line))
			check(not on_flight, "ouverture contre la volée : " + d)


func _check_stairs(plan: HousePlan, d: String) -> void:
	if plan.levels.size() == 1:
		check(not plan.cage.has_area(), "cage sans escalier : " + d)
		return
	check(plan.flights.size() == plan.levels.size() - 1, "volées : " + d)
	check(plan.cage.encloses(plan.flight), "volée hors de la cage : " + d)
	for fp: FloorPlan in plan.levels:
		check(fp.stair_room >= 0 and fp.rooms[fp.stair_room].rect.is_equal_approx(plan.cage), "%s sans cage alignée : %s" % [FloorPlan.KIND_NAMES[fp.kind], d])
		check(fp.hole.has_area() == (fp.index > 0), "trémie : " + d)
	for f: HousePlan.Flight in plan.flights:
		var angle: float = rad_to_deg(atan2(f.y1 - f.y0, plan.flight.size.x))
		check(angle <= HousePlan.STAIR_MAX_ANGLE + 0.5, "volée trop raide (%.1f°) : %s" % [angle, d])
		var n: int = ceili((f.y1 - f.y0) / HousePlan.RISER_MAX)
		check((f.y1 - f.y0) / n <= HousePlan.RISER_MAX + 0.001, "contremarche trop haute : " + d)
	if plan.basement != HousePlan.Basement.NONE:
		check(plan.levels[0].floor_y - HousePlan.SLAB > -plan.max_basement_depth, "sous-sol trop profond : " + d)
		check(plan.levels[0].ceiling_y() - FloorPlan.VENT_MIN_Y > 0.25, "sous-sol sans place pour les soupiraux : " + d)


## Probabilités attendues : poids de chaque style (normalisés) mélangés selon le poids du style.
func _mix(weights_of: Callable) -> Array[float]:
	var out: Array[float] = [0.0, 0.0, 0.0]
	var total_w: float = 0.0
	for st: HouseStyle in HouseArchetypes.styles():
		total_w += st.weight
	for st: HouseStyle in HouseArchetypes.styles():
		var w: Array[float] = weights_of.call(st)
		var t: float = w[0] + w[1] + w[2]
		for k: int in 3:
			out[k] += st.weight / total_w * w[k] / t
	return out
