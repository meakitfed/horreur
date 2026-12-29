class_name DecorFeature
extends HouseFeature
## Décor : tout ce qui rend une maison unique et habitée, pièce par pièce, en couches
## (DecorRegistry.LAYERS) : tableaux, textiles (tapis, rideaux), petits objets (plateaux, sol,
## murs), poussière et toiles d'araignée, salissures.
## - Chaque pièce tire un décor (RoomDecor, selon sa pièce au sens du catalogue) et une histoire
##   (DecorStory : ordinaire, fouillée, départ précipité, chambre d'enfant, condamnée...),
##   cohérente avec l'histoire de la maison (pillée, délabrée...).
## - Anti-répétition : AssetUsage de la pièce (enfant de celui de la maison, ctx.usage), et une
##   préférence propre à chaque maison (DecorJob.bias) pour que les maisons du monde diffèrent.
## - Physique : objets posés à plat sur le dessus réel des meubles (DecorSupport) ou au sol,
##   sans interpénétration ; collision seulement pour les gros objets (build).
## - Accessibilité : l'aire de placement du mobilier (portes dégagées, trous, passage) ; les
##   escaliers restent vides ; rien au mur sur un interrupteur ou un luminaire réservés.
## plan() : tout est décidé (DecorPlan publié sous &"decor/plan"). build() : collisions.
## build_detail() : maillages (MultiMesh par modèle) et decals, fonction pure du plan.

const PLAN_KEY := &"decor/plan"
const DECALS_VISIBLE := 40.0

static var _textures: Dictionary = {}


func id() -> StringName:
	return &"decor"


func furnishing() -> bool:
	return true


func plan(ctx: HouseContext) -> void:
	# Lampes posées de l'éclairage : leur place sur les plateaux est fixée maintenant (même résultat
	# que dans LightingFeature.build, qui les trouve déjà posées) et réservée, pour que le décor
	# ne mette rien dessus.
	var circuits: Variant = ctx.data(&"lighting/circuits")
	if circuits is Array:
		LightingPlanner.resolve_lamps(ctx, circuits as Array[LightCircuit])
	var notes := HousePlanMemo.new(ctx, id())
	var dp := DecorPlan.new()
	if notes.restore(dp):
		ctx.publish(PLAN_KEY, dp)
		await _warm(ctx, dp)
		return
	# Meubles porteurs (leur dessus réel est mesuré, DecorSupport) : chargés sur des threads.
	var owners: PackedStringArray = []
	var models: Array[StringName] = []
	for s: HouseSurface in ctx.surfaces:
		var info: FurnitureModels.ModelInfo = FurnitureModels.info(s.owner)
		if info != null and info.path != "" and not owners.has(info.path):
			owners.append(info.path)
		if not models.has(s.owner):
			models.append(s.owner)
	await _load_threaded(ctx, owners)
	await DecorSupport.prepare(ctx, models)
	var srng: RandomNumberGenerator = ctx.rng("decor/story")
	var counts: Dictionary = {}
	for fp: FloorPlan in ctx.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			if room.type == HousePlan.RoomType.STAIRS:
				continue
			var job := DecorJob.new(ctx, fp, room, dp)
			if job.arch != null:
				job.decor = _pick_decor(ctx, job.catalog_room, srng)
				job.story = _pick_story(ctx, job.catalog_room, srng, counts)
			dp.decors[room.uid] = job.decor.id if job.decor != null else &""
			dp.stories[room.uid] = job.story.id if job.story != null else &""
			if job.story != null:
				counts[job.story.id] = int(counts.get(job.story.id, 0)) + 1
			for layer: DecorLayer in DecorRegistry.layers():
				if job.decor != null or layer.always():
					layer.plan_room(job)
			await ctx.step()
	notes.save(dp)
	ctx.publish(PLAN_KEY, dp)
	await _warm(ctx, dp)


## Prépare maintenant (cache partagé, une fois par partie) textures générées et maillages : le
## chargement du détail à l'approche du joueur ne fait plus que créer des nœuds. Les images et
## les scènes du catalogue sont chargées sur des threads de travail, sans bloquer l'image.
static func _warm(ctx: HouseContext, dp: DecorPlan) -> void:
	if ctx.memo.recording:
		return  # tools/mondes : seules les données comptent, pas les modèles à dessiner.
	if not DecorTextures.prepared() and not ctx.is_async():
		DecorTextures.prepare()
	elif not DecorTextures.prepared():
		var task: int = WorkerTasks.task(DecorTextures.prepare, "Décor : textures")
		while not WorkerThreadPool.is_task_completed(task):
			await ctx.wait_task()
		WorkerTasks.finish_task(task)
	var keys: Array[StringName] = []
	var paths: PackedStringArray = []
	for it: DecorItem in dp.items:
		if keys.has(it.key):
			continue
		keys.append(it.key)
		var e: AssetEntry = null if String(it.key).begins_with("@") else ctx.catalog.get_entry(it.key)
		if e != null and not HouseMeshCache.has(e.id) and not ResourceLoader.has_cached(e.path) and not paths.has(e.path):
			paths.append(e.path)
	await _load_threaded(ctx, paths)
	for key: StringName in keys:
		DecorMeshes.parts(key)
		if String(key).begins_with("@"):
			DecorMerge.arrays_of(key)
		await ctx.step()


## Charge des ressources sur des threads de travail en rendant la main (génération étalée) ;
## en génération synchrone, rien : elles seront chargées à la demande. Sans affichage (tests, CI)
## non plus : le rendu factice crée mal les textures depuis plusieurs threads (« Parameter "t" is
## null » dans texture_2d_initialize), mémoire corrompue -> violation d'accès plus tard.
static func _load_threaded(ctx: HouseContext, paths: PackedStringArray) -> void:
	if not ctx.is_async() or DisplayServer.get_name() == "headless":
		return
	var todo: PackedStringArray = []
	for path: String in paths:
		if not ResourceLoader.has_cached(path) and WorkerTasks.request_load(path):
			todo.append(path)
	for path: String in todo:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await ctx.wait_task()
		WorkerTasks.finish_load(path)


static func _pick_decor(ctx: HouseContext, catalog_room: StringName, rng: RandomNumberGenerator) -> RoomDecor:
	var pool: Array = []
	for d: RoomDecor in DecorRegistry.rooms():
		if d.accepts(catalog_room, ctx.style):
			pool.append(d)
	return Archetype.pick(rng, pool) as RoomDecor


static func _pick_story(ctx: HouseContext, catalog_room: StringName, rng: RandomNumberGenerator, counts: Dictionary) -> DecorStory:
	var pool: Array = []
	for s: DecorStory in DecorRegistry.stories():
		if s.accepts(catalog_room, ctx.history) and (s.max_per_house <= 0 or int(counts.get(s.id, 0)) < s.max_per_house):
			pool.append(s)
	return Archetype.pick(rng, pool, func(a: Archetype) -> float: return (a as DecorStory).weight_in(ctx.history)) as DecorStory


## Plan du décor d'une maison (null avant plan()).
static func plan_of(ctx: HouseContext) -> DecorPlan:
	return ctx.data(PLAN_KEY) as DecorPlan


func build(ctx: HouseContext, out: Node3D) -> void:
	var dp: DecorPlan = plan_of(ctx)
	if dp == null:
		return
	var body: StaticBody3D = null
	for it: DecorItem in dp.items:
		if not it.solid:
			continue
		if body == null:
			body = StaticBody3D.new()
			body.name = "DecorCollision"
			body.set_meta(&"surface", &"wood")
			out.add_child(body)
		var shape := BoxShape3D.new()
		shape.size = it.box.size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = it.box.get_center()
		body.add_child(cs)


func build_detail(ctx: HouseContext, out: Node3D) -> void:
	var dp: DecorPlan = plan_of(ctx)
	if dp == null:
		return
	var by_key: Dictionary = {}
	var vis: Dictionary = {}
	var order: Array[StringName] = []
	for it: DecorItem in dp.items:
		if not by_key.has(it.key):
			by_key[it.key] = [] as Array[Transform3D]
			vis[it.key] = it.visible
			order.append(it.key)
		(by_key[it.key] as Array[Transform3D]).append(it.xf)
		vis[it.key] = maxf(float(vis[it.key]), it.visible)
	# Maillages procéduraux (peu de sommets) fusionnés en deux maillages par maison (avec et
	# sans ombre), une surface par matériau : peu de nœuds et de draw calls. Toiles et vitres
	# (matériau propre) et modèles du catalogue : MultiMesh par modèle.
	var lit := DecorMerge.new()
	var flat := DecorMerge.new()
	var lit_vis: float = 0.0
	var flat_vis: float = 0.0
	for key: StringName in order:
		var k: String = String(key)
		if k.begins_with("@") and not k.begins_with("@canvas") and not k.begins_with("@glass"):
			if _shadows(key):
				lit.add(key, by_key[key])
				lit_vis = maxf(lit_vis, float(vis[key]))
			else:
				flat.add(key, by_key[key])
				flat_vis = maxf(flat_vis, float(vis[key]))
			await ctx.step()
			continue
		var first: int = out.get_child_count()
		HouseMeshCache.draw(out, "D" + k.validate_node_name(), DecorMeshes.parts(key), by_key[key], float(vis[key]))
		if not _shadows(key):
			for i: int in range(first, out.get_child_count()):
				(out.get_child(i) as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		await ctx.step()
	lit.instance(out, "Procedural", true, lit_vis)
	flat.instance(out, "ProceduralFlat", false, flat_vis)
	for i: int in dp.decals.size():
		var spec: DecorPlan.DecalSpec = dp.decals[i]
		var d := Decal.new()
		d.name = "Decal%d" % i
		d.texture_albedo = _texture(spec.texture)
		d.size = spec.size
		d.transform = spec.xf
		d.modulate = spec.color
		d.normal_fade = 0.5
		d.upper_fade = 0.2
		d.lower_fade = 0.2
		d.cull_mask = 1
		d.distance_fade_enabled = true
		d.distance_fade_begin = maxf(spec.visible - 8.0, 1.0)
		d.distance_fade_length = 8.0
		out.add_child(d)


## Petits objets plats ou translucides : pas d'ombre (coût sans effet visible).
static func _shadows(key: StringName) -> bool:
	var k: String = String(key)
	for prefix: String in ["@cobweb", "@paper", "@shard", "@glass", "@rug", "@nail", "@canvas", "@debris", "@splinter"]:
		if k.begins_with(prefix):
			return false
	return true


static func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		match path:
			"gen:dust":
				_textures[path] = DecorTextures.dust()
			"gen:mark":
				_textures[path] = DecorTextures.mark()
			_:
				_textures[path] = load(path) as Texture2D
	return _textures[path]
