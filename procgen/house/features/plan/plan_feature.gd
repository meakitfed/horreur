extends HouseFeature
## Plan de la maison (HousePlan, avec son style tiré de la graine), histoire (HouseHistory),
## archétype de chaque pièce (RoomArchetype), palette de matériaux, catalogue et anti-répétition.


func id() -> StringName:
	return &"plan"


func plan(ctx: HouseContext) -> void:
	ctx.plan = HousePlan.new(ctx.house_seed, ctx.max_basement_depth)
	ctx.style = ctx.plan.style
	ctx.history = HouseHistory.roll(ctx.plan, ctx.style, ctx.rng("plan/history"))
	ctx.catalog = AssetCatalog.load_default()
	ctx.usage = AssetUsage.new(0.35)
	await ctx.step()
	var rng: RandomNumberGenerator = ctx.rng("plan/rooms")
	ctx.room_archetypes.clear()
	for fp: FloorPlan in ctx.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			ctx.room_archetypes.append(HouseArchetypes.room_for(room, fp.kind, ctx.style, rng))
	# Même aléatoire que l'ancien générateur pour la palette (graine de la maison).
	var pal_rng := RandomNumberGenerator.new()
	pal_rng.seed = hash(ctx.house_seed) ^ 0x2545f491
	ctx.palette = HousePalette.new(ctx.plan, ctx.style, pal_rng)
