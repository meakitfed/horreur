class_name HouseContext
extends RefCounted
## Données partagées par les features d'une maison (HouseFeature) : le seul canal entre elles.
## Chaque champ dit qui le remplit. Repère : celui de la maison (origine au centre de l'emprise,
## y = 0 au terrain, façade avant vers +Z) ; plan 2D = Vector2(x, z).
##
## Pour une feature ajoutée plus tard : publier ses propres données avec publish(&"<id>", objet)
## (classe définie dans son dossier) plutôt que d'ajouter un champ ici ; les suivantes les lisent
## avec data(&"<id>").

# --- Entrées (ProceduralHouse) ----------------------------------------------------------
var house_seed: int = 0
## Profondeur maximale du dessous du sous-sol sous le terrain (eau proche).
var max_basement_depth: float = INF
## Aménagement intérieur demandé (sinon les features furnishing() sont sautées).
var furnish: bool = true
## Plans déjà calculés (ou à noter) et préfixe de leurs clés, propre à la maison.
var memo := WorldMemo.new()
var memo_prefix: String = ""
## Trappe vers la mine (feature mine_hatch), null si la cave n'est pas reliée.
var mine_hatch: MineHatch

# --- feature plan ------------------------------------------------------------------------
var plan: HousePlan
## Style de la maison (époque, palette, probabilités) : celui du plan.
var style: HouseStyle
## Histoire (événements, années d'abandon, délabrement, richesse, modificateurs).
var history: HouseHistory
## Matériaux de la maison (façade, toit, revêtement et sol par pièce).
var palette: HousePalette
## Catalogue d'assets (core/catalog) et anti-répétition à l'échelle de la maison.
var catalog: AssetCatalog
var usage: AssetUsage
## Archétype de chaque pièce, par Room.uid (null si aucun ne convient).
var room_archetypes: Array[RoomArchetype] = []

# --- feature structure ---------------------------------------------------------------------
## Murs de tous les niveaux, avec leurs ouvertures (portes à gonds et sens d'ouverture renseignés)
## et leurs segments de revêtement. Les dégâts y ajoutent des trous (HouseWall.add_breach).
var walls: Array[HouseWall] = []
## Sol et plafond de chaque pièce, par Room.uid (trémies d'escalier déjà percées).
var floors: Array[SurfaceRegion] = []
var ceilings: Array[SurfaceRegion] = []
## Pans de toit (deux par bloc de toit).
var roofs: Array[SurfaceRegion] = []
## Toutes les portes et passages (Opening.is_door()), tous niveaux.
var doors: Array[HousePlan.Opening] = []
## Toutes les fenêtres et soupiraux, tous niveaux.
var windows: Array[HousePlan.Opening] = []
var reservations := HouseReservations.new()
var wet_zones: Array[WetZone] = []

# --- feature mobilier (et décor) ---------------------------------------------------------
## Objets posés (meubles solides et objets), repère de la maison.
var props: Array[HouseProp] = []
## Plateaux libres où poser de petits objets.
var surfaces: Array[HouseSurface] = []

# --- Détail streamé ------------------------------------------------------------------------
## État propre à un chargement du détail (remis à zéro par begin_detail()).
var detail: DetailScope

## Temps passé par feature et par passe (ms), pour les mesures.
var timings: Dictionary = {}

var _data: Dictionary = {}
var _yield: Callable
var _budget_usec: int = 4000
var _slice_start: int = 0


## État d'un chargement du détail : copie des réservations et anti-répétition neuve, pour que
## chaque chargement donne le même résultat.
class DetailScope:
	var reservations: HouseReservations
	var usage: AssetUsage


func _init(p_seed: int) -> void:
	house_seed = p_seed


## Graine dérivée, stable pour une même maison et une même clé.
func seed_for(key: String) -> int:
	return hash("%d/%s" % [house_seed, key]) & 0x7fffffff


## Générateur propre à une clé : « <id de la feature>/<usage> ».
func rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_for(key)
	return r


func publish(key: StringName, value: Variant) -> void:
	_data[key] = value


func data(key: StringName) -> Variant:
	return _data.get(key)


## Fixe la fonction qui rend la main (await yield_fn.call()) et le budget par tranche (ms).
## Sans fonction : tout se fait d'une traite.
func set_budget(yield_fn: Callable, budget_ms: float) -> void:
	_yield = yield_fn
	_budget_usec = int(budget_ms * 1000.0)
	_slice_start = Time.get_ticks_usec()


## À appeler dans les longues boucles : rend la main si la tranche de temps est épuisée.
func step() -> void:
	if not _yield.is_valid():
		return
	if Time.get_ticks_usec() - _slice_start >= _budget_usec:
		await _yield.call()
		_slice_start = Time.get_ticks_usec()


## Rend la main une image (si possible), sans condition.
func next_frame() -> void:
	if _yield.is_valid():
		await _yield.call()
		_slice_start = Time.get_ticks_usec()


## Attente d'une tâche de fond (threads de travail) : rend une image seulement quand la tranche
## est écoulée, sinon laisse un instant le processeur aux threads (une image rendue coûte bien plus).
func wait_task() -> void:
	if Time.get_ticks_usec() - _slice_start >= _budget_usec:
		await next_frame()
	else:
		OS.delay_usec(200)


func is_async() -> bool:
	return _yield.is_valid()


func begin_detail() -> void:
	detail = DetailScope.new()
	detail.reservations = reservations.copy()
	detail.usage = AssetUsage.new(0.3)


# --- Requêtes ------------------------------------------------------------------------------

func level(i: int) -> FloorPlan:
	return plan.levels[i]


func room(level_index: int, room_id: int) -> HousePlan.Room:
	return plan.levels[level_index].rooms[room_id]


func archetype_of(r: HousePlan.Room) -> RoomArchetype:
	return room_archetypes[r.uid] if r.uid < room_archetypes.size() else null


## Murs d'un niveau.
func walls_of(level_index: int) -> Array[HouseWall]:
	var out: Array[HouseWall] = []
	for w: HouseWall in walls:
		if w.level == level_index:
			out.append(w)
	return out


## Humidité (0..1) au point p du niveau : la plus forte des zones qui le contiennent.
func wetness_at(level_index: int, p: Vector2) -> float:
	var w: float = 0.0
	for z: WetZone in wet_zones:
		if z.level == level_index and z.rect.has_point(p):
			w = maxf(w, z.strength)
	return w


## Perce le sol du niveau (et le plafond du niveau du dessous) sur le rectangle r, et le réserve.
## Pour un trou de dégâts : à appeler avant la géométrie (feature plan d'une feature de dégâts).
func punch_floor(level_index: int, r: Rect2, owner: StringName) -> void:
	var fp: FloorPlan = plan.levels[level_index]
	for rm: HousePlan.Room in fp.rooms:
		if rm.rect.intersects(r):
			floors[rm.uid].add_hole(r.intersection(rm.rect))
			reservations.reserve_rect(level_index, rm.id, r.intersection(rm.rect), fp.slab_bottom(), fp.ceiling_y(), owner, &"hole")
	if level_index > 0:
		for rm: HousePlan.Room in plan.levels[level_index - 1].rooms:
			if rm.rect.intersects(r):
				ceilings[rm.uid].add_hole(r.intersection(rm.rect))


## Point sur le dessus d'un pan de toit : x le long du faîtage, d distance horizontale depuis
## le faîtage (repère de SurfaceRegion pour les toits).
func roof_point(slope: SurfaceRegion, x: float, d: float) -> Vector3:
	var rb: HousePlan.RoofBlock = plan.roofs[slope.roof_block]
	var c: Vector2 = rb.rect.get_center()
	var across: float = (c.y if rb.ridge_along_x else c.x) + slope.roof_side * d
	var y: float = rb.base_y + (slope.half - d) * rb.slope
	return Vector3(x, y, across) if rb.ridge_along_x else Vector3(across, y, x)
