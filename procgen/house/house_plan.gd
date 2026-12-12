class_name HousePlan
extends RefCounted
## Plan d'une maison, entièrement déterminé par une graine (et la profondeur de sous-sol permise) :
## - forme extérieure : rectangle, L ou T (union de blocs rectangulaires) ;
## - niveaux (FloorPlan), du bas vers le haut : sous-sol éventuel (partiel ou total),
##   rez-de-chaussée, 0 à 2 étages ; chaque niveau est inscrit dans l'emprise du rez-de-chaussée ;
## - une cage d'escalier alignée sur tous les niveaux : une pièce de même rectangle à chaque
##   niveau, avec une volée droite entre deux niveaux, toutes les volées empilées ;
## - toits posés sur le dernier niveau de chaque bloc.
## Coordonnées locales de la maison, en mètres. Dans les Rect2 et Vector2 du plan,
## x = x local et y = z local. La façade avant (porte d'entrée) regarde vers +Z.
## Le terrain est à y = 0 ; un rez-de-chaussée au-dessus d'un sous-sol est surélevé (perron).
## Le style (HouseStyle, tiré de la graine si non donné) règle les probabilités de forme,
## de sous-sol et d'étages : HousePlan.new(graine, profondeur) redonne toujours le même plan.

enum Shape { RECT, L, T }
enum RoomType { HALL, CORRIDOR, LIVING, KITCHEN, BEDROOM, BATHROOM, STORAGE, STAIRS, CELLAR }
## BREACH : trou de dégâts dans un mur (ajouté après le plan, voir HouseWall.add_breach).
enum Kind { DOOR, ARCH, FRONT_DOOR, BACK_DOOR, WINDOW, BREACH }
enum Basement { NONE, PARTIAL, FULL }

const TYPE_NAMES: PackedStringArray = ["Entrée", "Couloir", "Salon", "Cuisine", "Chambre", "Salle de bain", "Débarras", "Escalier", "Cave"]
const SHAPE_NAMES: PackedStringArray = ["rectangle", "L", "T"]
const BASEMENT_NAMES: PackedStringArray = ["aucun", "partiel", "total"]

# --- Tirages (réglables) -----------------------------------------------------
## Poids par défaut (styles sans réglage).
## Sous-sol : aucun / partiel / total (poids relatifs). Annulé si l'eau est trop proche.
const BASEMENT_WEIGHTS: Array[float] = [0.4, 0.3, 0.3]
## Nombre d'étages au-dessus du rez-de-chaussée : 0 / 1 / 2 (poids relatifs).
const UPPER_WEIGHTS: Array[float] = [0.45, 0.4, 0.15]
## Forme : rectangle / L / T.
const SHAPE_WEIGHTS: Array[float] = [0.3, 0.4, 0.3]
## Maison en L ou en T : chance qu'un étage ne couvre que la barre principale
## (l'aile garde un toit plus bas). Le second étage n'est jamais plus large que le premier.
const UPPER_PARTIAL_CHANCE := 0.5
## Hauteur sous plafond : maison sans étage, maison à étages, sous-sol.
const WALL_HEIGHT_SINGLE := Vector2(2.6, 3.0)
const WALL_HEIGHT_MULTI := Vector2(2.5, 2.75)
const BASEMENT_HEIGHT := Vector2(2.2, 2.4)

## Emprise maximale (x, z) : le terrain est aplani sur cette zone.
const MAX_SIZE := Vector2(14.0, 12.0)
const EXT_T := 0.25
const INT_T := 0.12
const MIN_ROOM := 2.4
## Rapport long/court visé pour une pièce (hors couloir et escalier).
const ASPECT_GOOD := 2.0
## Largeur minimale des bandes de pièces le long du couloir d'entrée.
const SIDE_MIN := 3.0
const GRID := 0.25
const EPS := 0.01
const DOOR_W := 0.85
const DOOR_H := 2.05
const FRONT_DOOR_W := 0.95

# --- Niveaux -------------------------------------------------------------------
## Dessus du plancher d'un rez-de-chaussée posé sur le terrain, et épaisseur de sa dalle.
const GROUND_Y := 0.02
const GROUND_SLAB := 0.32
## Rez-de-chaussée surélevé au-dessus d'un sous-sol : le haut des murs du sous-sol sort de
## terre (soupiraux) ; on y monte par un perron.
const RAISED_Y := 0.75
## Plancher entre deux niveaux, et dalle sous le sous-sol.
const SLAB := 0.25

# --- Escalier ------------------------------------------------------------------
## Pente maximale d'une volée (le navmesh accepte 40°, le joueur 50°).
const STAIR_MAX_ANGLE := 35.0
const RISER_MAX := 0.19
## Largeur de la volée depuis l'axe de la cloison de la cage, longueur des paliers.
const STAIR_WIDTH := 1.15
const STAIR_LANDING := 1.1
const CAGE_WIDTH := 2.5

# --- Perron (rez-de-chaussée surélevé) -----------------------------------------
const STOOP_TOP := 0.6 ## palier devant la porte
const STOOP_TREAD := 0.32
const STOOP_RISER_MAX := 0.17
const STOOP_MARGIN := 0.3 ## débord de chaque côté de la porte


## Une pièce : rectangle (murs compris, axes centrés sur les cloisons) et type.
## id : indice dans son niveau ; uid : indice dans toute la maison (palette).
class Room:
	var id: int = 0
	var level: int = 0
	var uid: int = 0
	var rect := Rect2()
	var type: int = RoomType.BEDROOM

	func area() -> float:
		return rect.size.x * rect.size.y


## Porte, passage ou fenêtre, posé sur une ligne de mur.
class Opening:
	var kind: int = Kind.DOOR
	var room_a: int = -1
	var room_b: int = -1 ## -1 = extérieur
	var along_x: bool = true ## mur parallèle à X (normale ±Z)
	var line: float = 0.0 ## coordonnée du mur (z si along_x, sinon x)
	var center: float = 0.0 ## position le long du mur
	var width: float = 0.9
	var bottom: float = 0.0 ## hauteur du bas, depuis le dessus du plancher
	var top: float = 2.05
	var outward: float = 0.0 ## ouvertures extérieures : signe du côté extérieur
	var boarded: bool = false
	var glass: bool = false
	## Niveau (indice dans HousePlan.levels), renseigné par la feature structure.
	var level: int = 0
	## Portes (feature structure) : bout des gonds le long du mur (-1 : côté u0, +1 : côté u1),
	## côté où s'ouvre le battant (signe sur l'axe en travers du mur, vers la pièce room_swing).
	var hinge: float = -1.0
	var swing: float = 1.0
	var room_swing: int = -1

	func is_door() -> bool:
		return kind != Kind.WINDOW and kind != Kind.BREACH

	## Porte avec un battant (pas un passage ouvert ni un trou).
	func has_leaf() -> bool:
		return kind == Kind.DOOR or kind == Kind.FRONT_DOOR or kind == Kind.BACK_DOOR

	## Position (le long du mur) de la poignée : à l'opposé des gonds.
	func handle_u(inset: float = 0.08) -> float:
		return center - hinge * (width * 0.5 - inset)

	func hinge_u() -> float:
		return center + hinge * width * 0.5

	func u0() -> float:
		return center - width * 0.5

	func u1() -> float:
		return center + width * 0.5


## Segment de mur commun à deux pièces.
class Edge:
	var along_x: bool = true
	var line: float = 0.0
	var f: float = 0.0
	var t: float = 0.0

	func _init(p_along_x: bool, p_line: float, p_f: float, p_t: float) -> void:
		along_x = p_along_x
		line = p_line
		f = p_f
		t = p_t


## Mur droit, aligné sur un axe. Il couvre [a, b] le long de son axe et [p0, p1] en travers.
class WallLine:
	var along_x: bool = true
	var line: float = 0.0
	var a: float = 0.0
	var b: float = 0.0
	var p0: float = 0.0
	var p1: float = 0.0
	var exterior: bool = false
	var outward: float = 0.0


## Bloc de toit : un rectangle avec un faîtage, éventuellement prolongé dans le bloc principal.
class RoofBlock:
	var rect := Rect2()
	var ridge_along_x: bool = true
	## Côté du bloc qui s'enfonce dans le bloc principal : 0 aucun, sinon ±1 sur l'axe du faîtage.
	var attached_side: float = 0.0
	var extension: float = 0.0
	var base_y: float = 2.8 ## hauteur des sablières (plafond du dernier niveau du bloc)
	var slope: float = 0.6 ## tangente de la pente


## Volée droite entre le niveau lower et le suivant, dans l'emprise HousePlan.flight.
class Flight:
	var lower: int = 0
	var y0: float = 0.0
	var y1: float = 0.0


var house_seed: int = 0
## Style de la maison (époque, matériaux, probabilités).
var style: HouseStyle
var shape: int = Shape.RECT
var size := Vector2.ZERO
var wall_height: float = 2.8
var roof_pitch_deg: float = 32.0
var blocks: Array[Rect2] = []
var roofs: Array[RoofBlock] = []
## Niveaux du bas vers le haut ; levels[ground_index] est le rez-de-chaussée.
var levels: Array[FloorPlan] = []
var ground_index: int = 0
var basement: int = Basement.NONE
var uppers: int = 0
var basement_height: float = 2.3
## Profondeur maximale (sous le terrain) du dessous de la dalle du sous-sol.
var max_basement_depth: float = INF
## Cage d'escalier (rectangle de pièce, le même à chaque niveau) ; vide sans escalier.
var cage := Rect2()
## Emprise des volées dans la cage, le long de X ; flight_up = +1 si elles montent vers +X.
var flight := Rect2()
var flight_up: float = 1.0
var flights: Array[Flight] = []
var attempts: int = 0

var _rng := RandomNumberGenerator.new()
var _corridor := Rect2()


func _init(p_seed: int, p_max_basement_depth: float = INF, p_style: HouseStyle = null) -> void:
	house_seed = p_seed
	max_basement_depth = p_max_basement_depth
	style = p_style if p_style != null else HouseArchetypes.style_for_seed(p_seed)
	_rng.seed = hash(p_seed) ^ 0x5bd1e995
	for i: int in 60:
		attempts = i + 1
		# Après 40 échecs : rectangle ; après 50 : plain-pied (comme l'ancien générateur).
		if _try_generate(i >= 40, i >= 50):
			break
	var uid: int = 0
	for fp: FloorPlan in levels:
		fp.build_wall_lines()
		for room: Room in fp.rooms:
			room.uid = uid
			uid += 1


# ---------------------------------------------------------------------------
# Génération
# ---------------------------------------------------------------------------

func _try_generate(force_rect: bool, force_single: bool) -> bool:
	blocks.clear()
	roofs.clear()
	levels.clear()
	flights.clear()
	cage = Rect2()
	flight = Rect2()

	basement = _weighted(_weights(style.basement_weights, BASEMENT_WEIGHTS))
	uppers = _weighted(_weights(style.upper_weights, UPPER_WEIGHTS))
	var partial_rolls: Array[float] = [_rng.randf(), _rng.randf()]
	basement_height = _snap(_rng.randf_range(BASEMENT_HEIGHT.x, BASEMENT_HEIGHT.y), 0.05)
	if force_single:
		basement = Basement.NONE
		uppers = 0
	var hr: Vector2 = WALL_HEIGHT_MULTI if uppers > 0 else WALL_HEIGHT_SINGLE
	wall_height = _snap(_rng.randf_range(hr.x, hr.y), 0.05)
	roof_pitch_deg = _rng.randf_range(24.0, 40.0)
	_make_shape(force_rect)
	# Sous-sol trop profond pour le terrain (eau) : pas de sous-sol.
	if basement != Basement.NONE and basement_depth() > max_basement_depth:
		basement = Basement.NONE
	if (basement != Basement.NONE or uppers > 0) and not _place_cage():
		return false

	# Niveaux, du bas vers le haut.
	var ground_y: float = RAISED_Y if basement != Basement.NONE else GROUND_Y
	if basement != Basement.NONE:
		_add_level(FloorPlan.Kind.BASEMENT, ground_y - SLAB - basement_height, SLAB, basement_height, _basement_footprint())
	ground_index = levels.size()
	_add_level(FloorPlan.Kind.GROUND, ground_y, SLAB if basement != Basement.NONE else GROUND_SLAB, wall_height, blocks.duplicate())
	var upper_fp: Array[Rect2] = blocks.duplicate()
	for k: int in uppers:
		if blocks.size() > 1 and partial_rolls[k] < UPPER_PARTIAL_CHANCE:
			upper_fp = [blocks[0]]
		var below: FloorPlan = levels[levels.size() - 1]
		var fp: FloorPlan = _add_level(FloorPlan.Kind.UPPER, below.ceiling_y() + SLAB, SLAB, wall_height, upper_fp.duplicate())
		fp.rank = k + 1
	for i: int in levels.size() - 1:
		var f := Flight.new()
		f.lower = i
		f.y0 = levels[i].floor_y
		f.y1 = levels[i + 1].floor_y
		flights.append(f)
		levels[i + 1].hole = flight

	# Pièces : rez-de-chaussée d'abord (l'entrée), puis les autres niveaux.
	var order: Array[FloorPlan] = [levels[ground_index]]
	for fp: FloorPlan in levels:
		if fp.kind != FloorPlan.Kind.GROUND:
			order.append(fp)
	for fp: FloorPlan in order:
		if not _generate_level(fp):
			return false
	_make_roofs()
	return true


func _add_level(kind: int, floor_y: float, slab: float, height: float, footprint: Array[Rect2]) -> FloorPlan:
	var fp := FloorPlan.new()
	fp.index = levels.size()
	fp.kind = kind
	fp.floor_y = floor_y
	fp.slab = slab
	fp.wall_height = height
	fp.footprint = footprint
	fp.cage = cage
	fp.flight_line = _flight_line()
	fp.outline = blocks.duplicate()
	fp.has_upper = uppers > 0
	levels.append(fp)
	return fp


## Découpe un niveau en pièces : chaque rectangle de l'emprise, celui qui contient la cage étant
## d'abord découpé autour d'elle, reçoit un nombre de pièces proportionnel à son aire.
func _generate_level(fp: FloorPlan) -> bool:
	var area: float = 0.0
	for r: Rect2 in fp.footprint:
		area += r.get_area()
	var has_cage: bool = cage.has_area()
	if has_cage:
		area -= cage.get_area()
	var min_n: int = 1
	var target: int = 1
	match fp.kind:
		FloorPlan.Kind.GROUND:
			# Avec un étage, les chambres sont en haut : pièces plus grandes en bas.
			min_n = 3 if uppers > 0 else 5
			var per_room: float = _rng.randf_range(14.0, 20.0) if uppers > 0 else _rng.randf_range(12.0, 17.0)
			target = clampi(roundi(area / per_room), min_n, 10 - (1 if has_cage else 0))
		FloorPlan.Kind.UPPER:
			min_n = 2
			target = clampi(roundi(area / _rng.randf_range(11.0, 16.0)), 2, 6)
		_:
			target = clampi(roundi(area / _rng.randf_range(14.0, 22.0)), 1, 4)

	var zones: Array[Rect2] = []
	for r: Rect2 in fp.footprint:
		if has_cage and r.encloses(cage):
			# Autour de la cage : bandes pleine largeur ou pleine profondeur, celles qui donnent
			# les pièces les mieux proportionnées, puis qui en demandent le moins.
			var by_x: Array[Rect2] = _carve(r, cage, true)
			var by_z: Array[Rect2] = _carve(r, cage, false)
			var wx: float = _zones_worst(by_x)
			var wz: float = _zones_worst(by_z)
			var take_x: bool = wx < wz - 0.05 or (absf(wx - wz) <= 0.05 and _total_needed(by_x) <= _total_needed(by_z))
			zones.append_array(by_x if take_x else by_z)
		else:
			zones.append(r)
	# Zone d'entrée (couloir possible) : la plus avancée vers +Z, à égalité la plus large.
	var entry: int = -1
	if fp.kind == FloorPlan.Kind.GROUND and not has_cage:
		entry = 0
		for i: int in zones.size():
			var b: Rect2 = zones[i]
			var best: Rect2 = zones[entry]
			if b.end.y > best.end.y + EPS or (absf(b.end.y - best.end.y) < EPS and b.size.x > best.size.x):
				entry = i
	_corridor = Rect2()
	var rects: Array[Rect2] = []
	var counts: Array[int] = _distribute(zones, target)
	for i: int in zones.size():
		var b: Rect2 = zones[i]
		var n: int = counts[i]
		if i == entry and _wants_corridor(b, n):
			rects.append_array(_split_with_corridor(b, n))
		else:
			rects.append_array(_split(b, n))
	if rects.size() < min_n or rects.size() > 10:
		return false
	if has_cage:
		rects.append(cage)
	return fp.generate(_rng, rects, _corridor)


func _make_shape(force_rect: bool) -> void:
	var roll: float = _rng.randf()
	shape = Shape.RECT
	if not force_rect:
		var sw: Array[float] = _weights(style.shape_weights, SHAPE_WEIGHTS)
		var total: float = sw[0] + sw[1] + sw[2]
		if roll < sw[1] / total:
			shape = Shape.L
		elif roll < (sw[1] + sw[2]) / total:
			shape = Shape.T
	match shape:
		Shape.RECT:
			var w: float = _snap(_rng.randf_range(9.0, MAX_SIZE.x), 0.5)
			var d: float = _snap(_rng.randf_range(7.5, minf(MAX_SIZE.y, w + 1.0)), 0.5)
			size = Vector2(w, d)
			blocks.append(Rect2(-w * 0.5, -d * 0.5, w, d))
		_:
			var w: float = _snap(_rng.randf_range(10.5, MAX_SIZE.x), 0.5)
			var d: float = _snap(_rng.randf_range(9.0, MAX_SIZE.y), 0.5)
			size = Vector2(w, d)
			# Barre principale pleine largeur, à l'arrière ou à l'avant.
			var main_d: float = _snap(_rng.randf_range(maxf(5.0, d * 0.45), d * 0.62), 0.25)
			var wing_d: float = d - main_d
			var max_wing_w: float = minf(w * 0.55, main_d - 0.8)
			var wing_w: float = _snap(_rng.randf_range(4.0, maxf(4.0, max_wing_w)), 0.25)
			var wing_front: bool = _rng.randf() < 0.6
			var x0: float = -w * 0.5
			var z0: float = -d * 0.5
			var main_rect := Rect2(x0, z0 + (0.0 if wing_front else wing_d), w, main_d)
			var wing_x: float = 0.0
			if shape == Shape.L:
				wing_x = x0 if _rng.randf() < 0.5 else x0 + w - wing_w
			else:
				var free: float = w - wing_w
				wing_x = x0 + _snap(free * _rng.randf_range(0.3, 0.7), 0.25)
			var wing_rect := Rect2(wing_x, z0 + (main_d if wing_front else 0.0), wing_w, wing_d)
			blocks.append(main_rect)
			blocks.append(wing_rect)


func _wants_corridor(b: Rect2, n: int) -> bool:
	return n >= 4 and b.size.x >= 8.0 and b.size.y >= 5.0 and _rng.randf() < 0.65


## Couloir perpendiculaire à la façade, depuis l'avant du bloc. Il peut s'arrêter
## sur une rangée de pièces au fond.
func _split_with_corridor(b: Rect2, n: int) -> Array[Rect2]:
	var cw: float = _snap(_rng.randf_range(1.4, 1.65), 0.05)
	var cx: float = _snap(b.position.x + b.size.x * _rng.randf_range(0.35, 0.65) - cw * 0.5, 0.25)
	# Bandes latérales d'au moins SIDE_MIN : une bande de MIN_ROOM le long d'un long couloir
	# ne se recoupe pas en travers et ferait un boyau.
	cx = clampf(cx, b.position.x + SIDE_MIN, b.end.x - SIDE_MIN - cw)
	var back_d: float = 0.0
	if b.size.y >= 7.5 and n >= 5 and _rng.randf() < 0.55:
		back_d = _snap(_rng.randf_range(2.8, minf(4.0, b.size.y - 4.0)), 0.25)
	var corridor := Rect2(cx, b.position.y + back_d, cw, b.size.y - back_d)
	if corridor.size.y < MIN_ROOM:
		return _split(b, n)
	var left := Rect2(b.position.x, corridor.position.y, cx - b.position.x, corridor.size.y)
	var right := Rect2(corridor.end.x, corridor.position.y, b.end.x - corridor.end.x, corridor.size.y)
	var sides: Array[Rect2] = [left, right]
	if back_d > 0.0:
		sides.append(Rect2(b.position.x, b.position.y, b.size.x, back_d))
	# Les bandes le long du couloir sont recoupées en travers si elles sont trop allongées.
	var counts: Array[int] = _distribute(sides, n - 1)
	var out: Array[Rect2] = [corridor]
	for i: int in sides.size():
		out.append_array(_split(sides[i], counts[i]))
	_corridor = corridor
	return out


## Nombre de pièces par zone : chacune reçoit au moins ce qu'il faut pour que ses pièces restent
## bien proportionnées (_rooms_needed), puis les pièces restantes jusqu'à total vont une à une
## à la zone dont les pièces sont les plus grandes. La somme peut dépasser total.
static func _distribute(zones: Array[Rect2], total: int) -> Array[int]:
	var counts: Array[int] = []
	var sum: int = 0
	for z: Rect2 in zones:
		var k: int = _rooms_needed(z)
		counts.append(k)
		sum += k
	while sum < total and not zones.is_empty():  # Niveau sans zone (emprise dégénérée) : rien.
		var best: int = 0
		for i: int in zones.size():
			if zones[i].get_area() / counts[i] > zones[best].get_area() / counts[best]:
				best = i
		counts[best] += 1
		sum += 1
	return counts


## Plus petit nombre de pièces dont la meilleure découpe de r reste sous ASPECT_GOOD
## (ou le maximum possible si on n'y arrive pas).
static func _rooms_needed(r: Rect2) -> int:
	var most: int = maxi(1, floori(maxf(r.size.x, r.size.y) / MIN_ROOM))
	for k: int in range(1, most + 1):
		if _aspect_estimate(r.size.x, r.size.y, k) <= ASPECT_GOOD:
			return k
	return most


## Pire rapport long/court attendu dans des zones découpées chacune en _rooms_needed pièces
## (au moins ASPECT_GOOD : en dessous, les variantes se valent).
static func _zones_worst(zones: Array[Rect2]) -> float:
	var worst: float = ASPECT_GOOD
	for z: Rect2 in zones:
		worst = maxf(worst, _aspect_estimate(z.size.x, z.size.y, _rooms_needed(z)))
	return worst


static func _total_needed(zones: Array[Rect2]) -> int:
	var sum: int = 0
	for z: Rect2 in zones:
		sum += _rooms_needed(z)
	return sum


## Rapport long/court de la pire pièce dans la meilleure découpe en guillotine de w × h
## en k pièces (coupes proportionnelles au nombre de pièces de chaque côté).
static func _aspect_estimate(w: float, h: float, k: int) -> float:
	var own: float = maxf(w, h) / maxf(minf(w, h), EPS)
	if k <= 1:
		return own
	var k1: int = floori(k / 2.0)
	var f: float = float(k1) / float(k)
	var best: float = INF
	if w * f >= MIN_ROOM - EPS and w * (1.0 - f) >= MIN_ROOM - EPS:
		best = maxf(_aspect_estimate(w * f, h, k1), _aspect_estimate(w * (1.0 - f), h, k - k1))
	if h * f >= MIN_ROOM - EPS and h * (1.0 - f) >= MIN_ROOM - EPS:
		best = minf(best, maxf(_aspect_estimate(w, h * f, k1), _aspect_estimate(w, h * (1.0 - f), k - k1)))
	# Indivisible : _split rendra une seule pièce.
	return own if best == INF else best


## Découpe récursive (guillotine) en n pièces, sans pièce plus étroite que MIN_ROOM. À chaque
## coupe, on essaie des candidats (axe, partage des pièces, position) et on garde celui dont les
## deux moitiés se découpent en pièces les mieux proportionnées (_aspect_estimate), à un
## facteur aléatoire près pour la variété.
func _split(r: Rect2, n: int) -> Array[Rect2]:
	if n <= 1:
		return [r]
	var best_score: float = INF
	var best_a := Rect2()
	var best_n1: int = 0
	var best_x: bool = false
	for cut_x: bool in [true, false]:
		var length: float = r.size.x if cut_x else r.size.y
		var start: float = r.position.x if cut_x else r.position.y
		if length < MIN_ROOM * 2.0:
			continue
		for n1: int in range(1, n):
			# Positions : au prorata des pièces, au milieu, au hasard.
			for t: int in 3:
				var ratio: float = float(n1) / float(n) if t == 0 else (0.5 if t == 1 else _rng.randf_range(0.25, 0.75))
				ratio += _rng.randf_range(-0.08, 0.08)
				var cut: float = clampf(_snap(start + length * ratio, GRID), start + MIN_ROOM, start + length - MIN_ROOM)
				var a := Rect2(r.position, Vector2(cut - start, r.size.y) if cut_x else Vector2(r.size.x, cut - start))
				var b_size: Vector2 = Vector2(start + length - cut, r.size.y) if cut_x else Vector2(r.size.x, start + length - cut)
				var score: float = maxf(_aspect_estimate(a.size.x, a.size.y, n1), _aspect_estimate(b_size.x, b_size.y, n - n1))
				score *= _rng.randf_range(1.0, 1.1)
				if score < best_score:
					best_score = score
					best_a = a
					best_n1 = n1
					best_x = cut_x
	if best_score == INF:
		return [r]
	var b := Rect2(r.position.x + best_a.size.x, r.position.y, r.size.x - best_a.size.x, r.size.y) if best_x \
		else Rect2(r.position.x, r.position.y + best_a.size.y, r.size.x, r.size.y - best_a.size.y)
	var out: Array[Rect2] = _split(best_a, best_n1)
	out.append_array(_split(b, n - best_n1))
	return out


## Rectangle r privé de c (contenu dans r) : bandes arrière et avant, puis morceaux à gauche
## et à droite de c ; bands_x : les bandes avant/arrière prennent toute la largeur, sinon ce
## sont les morceaux latéraux qui prennent toute la profondeur.
static func _carve(r: Rect2, c: Rect2, bands_x: bool) -> Array[Rect2]:
	var out: Array[Rect2] = []
	# Bandes pleine largeur (bands_x) ou limitées à la largeur de c.
	var bx: float = r.position.x if bands_x else c.position.x
	var bw: float = r.size.x if bands_x else c.size.x
	if c.position.y - r.position.y > EPS:
		out.append(Rect2(bx, r.position.y, bw, c.position.y - r.position.y))
	if r.end.y - c.end.y > EPS:
		out.append(Rect2(bx, c.end.y, bw, r.end.y - c.end.y))
	# Morceaux latéraux : hauteur de c, ou pleine profondeur.
	var sz: float = c.position.y if bands_x else r.position.y
	var sh: float = c.size.y if bands_x else r.size.y
	if c.position.x - r.position.x > EPS:
		out.append(Rect2(r.position.x, sz, c.position.x - r.position.x, sh))
	if r.end.x - c.end.x > EPS:
		out.append(Rect2(c.end.x, sz, r.end.x - c.end.x, sh))
	return out


# ---------------------------------------------------------------------------
# Escalier et sous-sol
# ---------------------------------------------------------------------------

## Cage d'escalier dans la barre principale, le long de X : volée d'un côté, passage de l'autre,
## un palier à chaque bout. Ce qui reste autour d'elle est vide ou assez large pour une pièce.
func _place_cage() -> bool:
	var main: Rect2 = blocks[0]
	var rise: float = 0.0
	if uppers > 0:
		rise = wall_height + SLAB
	if basement != Basement.NONE:
		rise = maxf(rise, basement_height + SLAB)
	var run: float = ceilf(rise / tan(deg_to_rad(STAIR_MAX_ANGLE)) / GRID) * GRID
	var length: float = ceilf((run + 2.0 * (STAIR_LANDING + INT_T * 0.5)) / GRID) * GRID
	if length > main.size.x + EPS or CAGE_WIDTH > main.size.y + EPS:
		return false
	var sx: Vector2 = _slot(main.position.x, main.size.x, length)
	var sz: Vector2 = _slot(main.position.y, main.size.y, CAGE_WIDTH)
	cage = Rect2(sx.x, sz.x, sx.y, sz.y)
	# Volée contre le bord de la barre principale s'il y en a un (le passage donne sur les pièces).
	var at_lo: bool = absf(cage.position.y - main.position.y) < EPS
	var at_hi: bool = absf(cage.end.y - main.end.y) < EPS
	var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
	if at_lo != at_hi:
		side = -1.0 if at_lo else 1.0
	flight_up = -1.0 if _rng.randf() < 0.5 else 1.0
	# Contre un mur extérieur (épaisseur entière vers l'intérieur) ou une cloison (moitié).
	var wall: float = EXT_T if (at_lo if side < 0.0 else at_hi) else INT_T * 0.5
	var fz: float = cage.position.y + wall if side < 0.0 else cage.end.y - wall - STAIR_WIDTH
	flight = Rect2(cage.position.x + INT_T * 0.5 + STAIR_LANDING, fz, run, STAIR_WIDTH)
	return true


## Position (x) et longueur (y) d'un segment de longueur len dans [start, start + total] :
## collé à un bout, ou au milieu s'il reste une pièce de chaque côté. S'il ne reste pas
## de quoi faire une pièce, il prend toute la longueur.
func _slot(start: float, total: float, len: float) -> Vector2:
	var free: float = total - len
	if free < MIN_ROOM - EPS:
		return Vector2(start, total)
	var options: Array[float] = [start, start + free]
	if free >= 2.0 * MIN_ROOM:
		options.append(clampf(_snap(start + _rng.randf_range(MIN_ROOM, free - MIN_ROOM), GRID), start + MIN_ROOM, start + free - MIN_ROOM))
	return Vector2(options[_rng.randi_range(0, options.size() - 1)], len)


func _flight_line() -> float:
	if not cage.has_area():
		return NAN
	return cage.position.y if flight.get_center().y < cage.get_center().y else cage.end.y


## Emprise du sous-sol : toute la maison, ou une partie de la barre principale qui contient
## la cage (toute la barre pour un L ou un T, sinon coupée en X ou en Z).
func _basement_footprint() -> Array[Rect2]:
	var main: Rect2 = blocks[0]
	var options: Array[Rect2] = []
	if basement == Basement.PARTIAL:
		if blocks.size() > 1:
			options.append(main)
		for axis: int in 2:
			var lo: float = main.position.x if axis == 0 else main.position.y
			var hi: float = main.end.x if axis == 0 else main.end.y
			var c0: float = cage.position.x if axis == 0 else cage.position.y
			var c1: float = cage.end.x if axis == 0 else cage.end.y
			var spans: Array[Vector2] = []
			# On garde [lo, cut] (cut après la cage) ou [cut, hi] (cut avant la cage).
			if hi - c1 >= MIN_ROOM - EPS:
				spans.append(Vector2(lo, c1))
				if hi - c1 >= 2.0 * MIN_ROOM:
					spans.append(Vector2(lo, _snap(c1 + _rng.randf_range(MIN_ROOM, hi - c1 - MIN_ROOM), GRID)))
			if c0 - lo >= MIN_ROOM - EPS:
				spans.append(Vector2(c0, hi))
				if c0 - lo >= 2.0 * MIN_ROOM:
					spans.append(Vector2(_snap(c0 - _rng.randf_range(MIN_ROOM, c0 - lo - MIN_ROOM), GRID), hi))
			for s: Vector2 in spans:
				if axis == 0:
					options.append(Rect2(s.x, main.position.y, s.y - s.x, main.size.y))
				else:
					options.append(Rect2(main.position.x, s.x, main.size.x, s.y - s.x))
	if options.is_empty():
		basement = Basement.FULL
		return blocks.duplicate()
	return [options[_rng.randi_range(0, options.size() - 1)]]


## Profondeur sous le terrain du dessous de la dalle du sous-sol.
func basement_depth() -> float:
	return basement_height + 2.0 * SLAB - RAISED_Y


# ---------------------------------------------------------------------------
# Toits
# ---------------------------------------------------------------------------

## Chaque bloc reçoit son toit sur le dernier niveau qui le couvre. Une aile plus basse que la
## barre principale s'appuie contre son mur, avec une pente qui reste sous l'avant-toit.
func _make_roofs() -> void:
	var k: float = tan(deg_to_rad(roof_pitch_deg))
	var main := RoofBlock.new()
	main.rect = blocks[0]
	main.base_y = _top_ceiling(0)
	main.slope = k
	main.ridge_along_x = blocks.size() > 1 or blocks[0].size.x >= blocks[0].size.y
	roofs.append(main)
	if blocks.size() == 1:
		return
	var wing := RoofBlock.new()
	wing.rect = blocks[1]
	wing.ridge_along_x = false
	wing.attached_side = -1.0 if blocks[1].position.y >= blocks[0].end.y - EPS else 1.0
	wing.base_y = _top_ceiling(1)
	wing.slope = k
	if is_equal_approx(wing.base_y, main.base_y):
		wing.extension = blocks[1].size.x * 0.5 + 0.3
	else:
		var half: float = blocks[1].size.x * 0.5
		wing.slope = clampf((main.base_y - wing.base_y - 0.7) / half, 0.25, k)
	roofs.append(wing)


func _top_ceiling(block: int) -> float:
	var y: float = 0.0
	for fp: FloorPlan in levels:
		if fp.kind != FloorPlan.Kind.BASEMENT and fp.footprint.has(blocks[block]):
			y = fp.ceiling_y()
	return y


# ---------------------------------------------------------------------------
# Requêtes
# ---------------------------------------------------------------------------

func ground() -> FloorPlan:
	return levels[ground_index]


func top() -> FloorPlan:
	return levels[levels.size() - 1]


func all_rooms() -> Array[Room]:
	var out: Array[Room] = []
	for fp: FloorPlan in levels:
		out.append_array(fp.rooms)
	return out


## Dans l'emprise du rez-de-chaussée (tous les niveaux y sont inscrits).
func is_inside(p: Vector2) -> bool:
	return ground().is_inside(p)


func bounds() -> Rect2:
	var out: Rect2 = blocks[0]
	for b: Rect2 in blocks:
		out = out.merge(b)
	return out


func front_door() -> Opening:
	return ground().front_door()


## Rectangles (repère de la maison) où le terrain doit être percé : l'emprise du sous-sol.
func ground_holes() -> Array[Rect2]:
	if basement == Basement.NONE:
		return []
	return levels[0].footprint.duplicate()


## Niveau dont le plancher est le plus haut sous y (y local) ; le plus bas si aucun.
func level_at_height(y: float) -> FloorPlan:
	var out: FloorPlan = levels[0]
	for fp: FloorPlan in levels:
		if fp.floor_y <= y + 0.05:
			out = fp
	return out


## Nombre de marches du perron (0 si le rez-de-chaussée est au niveau du terrain).
func stoop_steps() -> int:
	var y: float = ground().floor_y
	return 0 if y < 0.1 else ceili(y / STOOP_RISER_MAX)


## Profondeur du perron devant une porte extérieure, depuis la face du mur.
func stoop_depth() -> float:
	var n: int = stoop_steps()
	return 0.0 if n == 0 else STOOP_TOP + n * STOOP_TREAD


## Emprise au sol de chaque perron (porte d'entrée et porte de derrière), depuis la face du mur.
func stoop_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if stoop_steps() == 0:
		return out
	for o: Opening in ground().openings:
		if o.kind != Kind.FRONT_DOOR and o.kind != Kind.BACK_DOOR:
			continue
		var half: float = o.width * 0.5 + STOOP_MARGIN
		var d0: float = o.line
		var d1: float = o.line + o.outward * stoop_depth()
		var lo: float = minf(d0, d1)
		var span: float = absf(d1 - d0)
		out.append(Rect2(o.center - half, lo, half * 2.0, span) if o.along_x else Rect2(lo, o.center - half, span, half * 2.0))
	return out


## Extrémités de la volée : x du bas et x du haut.
func flight_bottom_x() -> float:
	return flight.position.x if flight_up > 0.0 else flight.end.x


func flight_top_x() -> float:
	return flight.end.x if flight_up > 0.0 else flight.position.x


## Pièces accessibles depuis la porte d'entrée par les portes et les escaliers.
## Clés : Vector2i(niveau, pièce).
func reachable() -> Dictionary:
	var g: FloorPlan = ground()
	var start := Vector2i(ground_index, g.entrance_room)
	var seen: Dictionary = {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		var fp: FloorPlan = levels[cur.x]
		var next: Array[Vector2i] = []
		for nb: int in fp.door_neighbors(cur.y):
			next.append(Vector2i(cur.x, nb))
		if cur.y == fp.stair_room:
			for d: int in [-1, 1]:
				var li: int = cur.x + d
				if li >= 0 and li < levels.size() and levels[li].stair_room >= 0:
					next.append(Vector2i(li, levels[li].stair_room))
		for n: Vector2i in next:
			if not seen.has(n):
				seen[n] = true
				stack.append(n)
	return seen


func room_count() -> int:
	var n: int = 0
	for fp: FloorPlan in levels:
		n += fp.rooms.size()
	return n


func describe() -> String:
	var parts: PackedStringArray = []
	for fp: FloorPlan in levels:
		parts.append(fp.describe())
	return "graine %d : %s, %s %.1fx%.1f, sous-sol %s, %d étage(s), %d pièces | %s" % [
		house_seed, style.id, SHAPE_NAMES[shape], size.x, size.y, BASEMENT_NAMES[basement], uppers,
		room_count(), " | ".join(parts)]


## Poids du style s'il en donne (3 valeurs), sinon ceux par défaut.
static func _weights(from_style: PackedFloat32Array, fallback: Array[float]) -> Array[float]:
	if from_style.size() != fallback.size():
		return fallback
	var out: Array[float] = []
	for w: float in from_style:
		out.append(w)
	return out


func _weighted(weights: Array[float]) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += w
	var r: float = _rng.randf() * total
	for i: int in weights.size():
		r -= weights[i]
		if r < 0.0:
			return i
	return weights.size() - 1


static func _snap(v: float, step: float) -> float:
	return roundf(v / step) * step
