extends GenStep
## Souterrains : galeries de mine boisées sous certains établissements et en pleine nature,
## entrées en surface (tranchées) et caves de maisons reliées par une trappe et un escalier.
## Passe avant les maisons (elles lisent ctx.mine_hatches pour percer le sol de leur cave) et
## avant le terrain (trous des tranchées dans ctx.ground_holes). Chaque réseau est un îlot de
## navigation (ctx.nav_islands) ; ses zones (salles, tronçons, ancrages) vont dans
## ctx.underground_zones, ses racines dans ctx.underground_roots (l'ambiance s'y pose, étape
## underground_ambience après l'éclairage). Réglages : underground_tuning.tres ; habillage :
## underground_kit.tres (asset Old Mine s'il est importé, sinon modules provisoires).
## Doc : docs/monde/SOUTERRAINS.md.

const TUNING: UndergroundTuning = preload("res://procgen/underground/underground_tuning.tres")
const KIT: UndergroundKit = preload("res://procgen/underground/underground_kit.tres")


func id() -> String:
	return "underground"


func run(ctx: GenContext, out: Node3D) -> void:
	var planner := UndergroundPlanner.new(ctx, TUNING)
	ctx.underground = planner.plan()
	await ctx.checkpoint()
	var runtime := UndergroundRuntime.new()
	runtime.networks = ctx.underground
	# Paysage sonore nourri plus tard par l'étape underground_ambience.
	var sounds: UndergroundSoundscape = null if Engine.is_editor_hint() else UndergroundSoundscape.new()
	ctx.underground_soundscape = sounds
	for n: UndergroundNetwork in ctx.underground:
		for l: UndergroundNetwork.Link in n.links:
			ctx.mine_hatches[l.house_seed] = l.hatch
		var b := UndergroundBuilder.new(n, TUNING, KIT)
		b.terrain = ctx.height
		b.memo = ctx.memo
		var root: Node3D = b.build(out)
		runtime.roots.append(root)
		ctx.underground_roots.append(root)
		var holes: Array[PackedVector2Array] = b.trench_holes()
		for q: PackedVector2Array in holes:
			ctx.ground_holes.add_quad(q)
		ctx.nav_islands.append(b.nav_island(root, holes))
		ctx.underground_zones.append_array(_zones(ctx, n, b.field))
		await ctx.checkpoint()
	runtime.water_mask = UndergroundWaterMask.build(ctx, ctx.underground)
	runtime.map_size = ctx.map_size
	if not Engine.is_editor_hint():
		runtime.add_child(UndergroundAtmosphere.new(runtime, sounds))
		out.add_child(runtime)
	else:
		runtime.free()


## Zones d'un réseau (points d'ancrage cherchés dans le champ : relus s'ils sont déjà calculés).
func _zones(ctx: GenContext, n: UndergroundNetwork, field: UndergroundField) -> Array[UndergroundZone]:
	var key: String = "mine/%d/zones" % n.id
	var out: Array[UndergroundZone] = []
	if ctx.memo.has(key):
		out.assign(WorldMemo.unpack(ctx.memo.fetch(key), UndergroundZone))
		return out
	out = UndergroundZones.new(n, field).build(ctx.underground_zones.size())
	ctx.memo.put(key, WorldMemo.pack(out))
	return out
