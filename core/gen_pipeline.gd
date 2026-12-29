class_name GenPipeline
extends RefCounted
## Exécute les étapes dans l'ordre. Ajouter un concept = une ligne ici.

const STEPS: Array[Script] = [
	preload("res://procgen/terrain/heightmap_step.gd"),
	preload("res://procgen/biomes/biome_step.gd"),
	preload("res://procgen/settlements/settlement_step.gd"),
	preload("res://procgen/roads/road_step.gd"),
	# Souterrains avant les maisons (trappes des caves) et le terrain (trous des tranchées).
	preload("res://procgen/underground/underground_step.gd"),
	# Éclairage allumable des mines (lit ctx.underground_zones).
	preload("res://procgen/underground/lights/mine_lights_step.gd"),
	# Ambiance des mines (décor, sons) : après l'éclairage, dont elle évite les emplacements.
	preload("res://procgen/underground/ambience/underground_ambience_step.gd"),
	# Maisons avant le terrain : leurs sous-sols percent le sol (ctx.ground_holes).
	preload("res://procgen/house/house_step.gd"),
	preload("res://procgen/terrain/terrain_step.gd"),
	preload("res://procgen/vegetation/vegetation_step.gd"),
	preload("res://procgen/navigation/navigation_step.gd"),
	preload("res://procgen/spawn/spawn_step.gd"),
	preload("res://procgen/monster/monster_step.gd"),
]


## Génère le monde de graine world_seed sous root. Si tree est donné, la génération
## rend la main entre les étapes (et aux checkpoints des étapes). memo : calculs déjà faits, ou à noter.
## last_step : s'arrêter après cette étape (vide : toutes).
static func run(world_seed: int, root: Node3D, tree: SceneTree = null, memo: WorldMemo = null, last_step: String = "") -> GenContext:
	# Ressources lancées depuis le menu (ou ici, en parallèle, si la partie démarre sans lui).
	AssetPrewarm.start()
	AssetPrewarm.collect()
	var ctx := GenContext.new(world_seed)
	ctx.tree = tree
	if memo != null:
		ctx.memo = memo
	for script: Script in STEPS:
		var step: GenStep = script.new()
		var out := Node3D.new()
		out.name = step.id().to_pascal_case()
		root.add_child(out)
		var t0: int = Time.get_ticks_usec()
		await step.run(ctx, out)
		ctx.timings[step.id()] = (Time.get_ticks_usec() - t0) / 1000.0
		await ctx.checkpoint()
		if step.id() == last_step:
			break
	ctx.memo = WorldMemo.new()  # Données relues : plus utiles, mémoire rendue.
	ctx.finished = true
	return ctx
