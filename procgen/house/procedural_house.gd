@tool
class_name ProceduralHouse
extends Node3D
## Maison générée à partir d'une graine par une liste ordonnée de features (HouseFeatures.ORDER)
## qui partagent un HouseContext : plan (HousePlan, sous-sol et étages compris, style et
## histoire), structure, ouvertures, dégâts, géométrie, éclairage, mobilier, décor, finalisation.
## Le plan et la structure (maillages, collisions, zone intérieure) sont créés tout de suite ; le
## détail visuel (objets, decals, lumières) l'est selon detail_mode : tout de suite (ALWAYS, éditeur
## et tests) ou à l'approche du joueur (STREAMED, piloté par HouseStreamer).
## L'origine est au centre de l'emprise, y = sol extérieur ; la porte d'entrée est sur la façade +Z.
## L'emprise tient toujours dans HousePlan.MAX_SIZE, centrée sur l'origine (perrons en plus).
## Le terrain doit être percé sous le sous-sol : HousePlan.ground_holes().

signal generated(house_seed: int)
## Le détail visuel vient d'être chargé (true) ou déchargé (false).
signal detail_changed(loaded: bool)

enum Detail { ALWAYS, STREAMED }

@export var house_seed: int = 1:
	set(value):
		house_seed = value
		_queue_rebuild()
@export var furnish: bool = true:
	set(value):
		furnish = value
		_queue_rebuild()
## Profondeur maximale sous le terrain du dessous du sous-sol (eau proche) ; au-delà, pas de sous-sol.
@export var max_basement_depth: float = 100.0:
	set(value):
		max_basement_depth = value
		_queue_rebuild()

## Marge entre le dessous du sous-sol et le niveau de l'eau.
const WATER_MARGIN := 0.4
## Tranche de temps (ms) avant de rendre la main pendant une génération étalée.
const BUILD_BUDGET_MS := 6.0

## Trappe vers la mine dans le sol de la cave (null : aucune), posée par l'étape underground.
var mine_hatch: MineHatch
## Calculs déjà faits du monde (étape houses).
var memo := WorldMemo.new()
var detail_mode: Detail = Detail.ALWAYS
## Faux : _ready ne construit pas, l'appelant lance rebuild_async (génération étalée).
var build_on_ready: bool = true
var ctx: HouseContext
var plan: HousePlan:
	get:
		return ctx.plan if ctx != null else null
var detail_loaded: bool = false

var _content: Node3D
var _detail: Node3D
var _features: Array[HouseFeature] = []
var _rebuild_queued: bool = false
var _loading: bool = false
var _generation: int = 0


func _ready() -> void:
	if build_on_ready:
		rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	rebuild.call_deferred()


## Régénère immédiatement avec une nouvelle graine.
func regenerate(new_seed: int) -> void:
	house_seed = new_seed
	_rebuild_queued = false
	rebuild()


func rebuild() -> void:
	_run(Callable())


## Comme rebuild(), en rendant la main (await checkpoint.call()) dès qu'une tranche de
## budget_ms est écoulée.
func rebuild_async(checkpoint: Callable, budget_ms: float = BUILD_BUDGET_MS) -> void:
	await _run(checkpoint, budget_ms)


func _run(checkpoint: Callable, budget_ms: float = BUILD_BUDGET_MS) -> void:
	_rebuild_queued = false
	_generation += 1
	_clear()
	ctx = HouseContext.new(house_seed)
	ctx.max_basement_depth = max_basement_depth
	ctx.furnish = furnish
	ctx.mine_hatch = mine_hatch
	ctx.memo = memo
	ctx.memo_prefix = "maison/%d/" % house_seed
	ctx.set_budget(checkpoint, budget_ms)
	_features.clear()
	for f: HouseFeature in HouseFeatures.create():
		if furnish or not f.furnishing():
			_features.append(f)
	for f: HouseFeature in _features:
		var t0: int = Time.get_ticks_usec()
		await f.plan(ctx)
		ctx.timings["%s/plan" % f.id()] = (Time.get_ticks_usec() - t0) / 1000.0
		await ctx.step()
	_content = Node3D.new()
	_content.name = "Generated"
	add_child(_content)
	for f: HouseFeature in _features:
		var t0: int = Time.get_ticks_usec()
		var out := Node3D.new()
		out.name = String(f.id()).to_pascal_case()
		_content.add_child(out)
		await f.build(ctx, out)
		ctx.timings["%s/build" % f.id()] = (Time.get_ticks_usec() - t0) / 1000.0
		await ctx.step()
	if detail_mode == Detail.ALWAYS:
		await load_detail(checkpoint, budget_ms)
	generated.emit(house_seed)


func _clear() -> void:
	for n: Node3D in [_content, _detail]:
		if n != null and is_instance_valid(n):
			remove_child(n)
			n.queue_free()
	_content = null
	_detail = null
	detail_loaded = false
	_loading = false


## Crée le détail visuel (build_detail de chaque feature), en rendant la main par tranches de
## budget_ms si yield_fn est donnée (await yield_fn.call()).
func load_detail(yield_fn: Callable = Callable(), budget_ms: float = 3.0) -> void:
	if ctx == null or detail_loaded or _loading:
		return
	_loading = true
	var gen: int = _generation
	ctx.begin_detail()
	ctx.set_budget(yield_fn, budget_ms)
	var root := Node3D.new()
	root.name = "Detail"
	_detail = root
	add_child(root)
	for f: HouseFeature in _features:
		var t0: int = Time.get_ticks_usec()
		var out := Node3D.new()
		out.name = String(f.id()).to_pascal_case()
		root.add_child(out)
		await f.build_detail(ctx, out)
		ctx.timings["%s/detail" % f.id()] = (Time.get_ticks_usec() - t0) / 1000.0
		if gen != _generation or not is_instance_valid(root):
			return
		await ctx.step()
		if gen != _generation or not is_instance_valid(root):
			return
	_loading = false
	detail_loaded = true
	detail_changed.emit(true)


## Détruit le détail visuel (rien si un chargement est en cours).
func unload_detail() -> void:
	if not detail_loaded or _loading:
		return
	if _detail != null and is_instance_valid(_detail):
		remove_child(_detail)
		_detail.queue_free()
	_detail = null
	detail_loaded = false
	detail_changed.emit(false)


func is_loading_detail() -> bool:
	return _loading


## Réseau (NetInteract) : un interrupteur est adressé par la maison (toujours présente) et l'id de
## son circuit, car le détail qui le porte n'est chargé que près des joueurs.
func net_route_interact(it: Interactable) -> Array:
	if it.has_meta(&"light_circuit"):
		return [self, &"net_toggle_circuit", [int(it.get_meta(&"light_circuit"))]]
	return []


## Manœuvre l'interrupteur du circuit id, que le détail de la maison soit chargé ou non.
func net_toggle_circuit(id: int) -> void:
	if ctx == null:
		return
	if _detail != null and is_instance_valid(_detail):
		for rt: Node in _detail.find_children("*", "", true, false):
			var runtime: LightingRuntime = rt as LightingRuntime
			if runtime == null:
				continue
			var rig: LightingRuntime.Rig = runtime.rig_of(id)
			if rig != null:
				runtime.toggle(rig)
				return
	var circuits: Variant = ctx.data(&"lighting/circuits")
	if circuits is Array:
		for c: LightCircuit in circuits as Array:
			if c.id == id:
				c.toggle()
				return


## Point de réapparition devant la porte d'entrée, regard vers la porte (-Z).
func get_entrance_transform() -> Transform3D:
	var local := Vector3(0.0, 0.3, 2.0)
	var door: HousePlan.Opening = plan.front_door() if plan != null else null
	if door != null:
		local = Vector3(door.center, 0.3, door.line + plan.stoop_depth() + 1.8)
	return global_transform * Transform3D(Basis.IDENTITY, local)


## Le point (global) est-il dans l'emprise de la maison (en plan, tous niveaux), agrandie de margin ?
func contains_point(global_point: Vector3, margin: float = 0.0) -> bool:
	if plan == null:
		return false
	var p: Vector3 = to_local(global_point)
	var q := Vector2(p.x, p.z)
	for room: HousePlan.Room in plan.ground().rooms:
		if room.rect.grow(margin).has_point(q):
			return true
	return false


## Profondeur de sous-sol permise pour une maison posée à ground_y, l'eau étant à water_level.
static func basement_depth_for(ground_y: float, water_level: float) -> float:
	return ground_y - water_level - WATER_MARGIN


## Îlot de navigation de la maison (cuit dans son repère par l'étape navigation) : emprise avec
## les perrons, un lien par porte extérieure du bas du perron (ou du seuil) au sol devant, et
## des points de contrôle par pièce. ground_height(Vector2 monde x, z) -> hauteur du sol.
func make_nav_island(ground_height: Callable) -> NavIsland:
	var island := NavIsland.new()
	island.root = self
	var rects: Array[Rect2] = plan.blocks.duplicate()
	rects.append_array(plan.stoop_rects())
	for r: Rect2 in rects:
		var q := PackedVector2Array()
		for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			var g: Vector3 = to_global(Vector3(c.x, 0.0, c.y))
			q.append(Vector2(g.x, g.z))
		island.holes.append(q)
	var depth: float = plan.stoop_depth()
	for o: HousePlan.Opening in plan.ground().openings:
		if o.kind != HousePlan.Kind.FRONT_DOOR and o.kind != HousePlan.Kind.BACK_DOOR:
			continue
		# Dans l'îlot : bas de la rampe du perron, ou juste derrière le seuil. Sur le sol : hors du
		# trou du terrain et de sa marge d'érosion, à la hauteur du relief.
		var d_in: float = depth - 0.35 if depth > 0.0 else -0.6
		var d_out: float = depth + 0.75
		var y_in: float = 0.05 if depth > 0.0 else plan.ground().floor_y
		var a := Vector3(o.center, y_in, o.line + o.outward * d_in) if o.along_x else Vector3(o.line + o.outward * d_in, y_in, o.center)
		var b := Vector3(o.center, 0.0, o.line + o.outward * d_out) if o.along_x else Vector3(o.line + o.outward * d_out, 0.0, o.center)
		var gb: Vector3 = to_global(b)
		gb.y = ground_height.call(Vector2(gb.x, gb.z))
		island.links.append(PackedVector3Array([to_global(a), gb]))
	for fp: FloorPlan in plan.levels:
		for room: HousePlan.Room in fp.rooms:
			var r: Rect2 = room.rect.grow(-0.5)
			var pts := PackedVector3Array()
			for i: int in 3:
				for j: int in 3:
					pts.append(to_global(Vector3(lerpf(r.position.x, r.end.x, i * 0.5), fp.floor_y + 0.1, lerpf(r.position.y, r.end.y, j * 0.5))))
			island.probes.append(pts)
	return island
