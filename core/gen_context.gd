class_name GenContext
extends RefCounted
## Données partagées par les étapes de génération. Une étape lit ce que les étapes
## précédentes y ont écrit et y ajoute ses résultats : c'est le seul canal entre étapes.

## Graine du monde : tout le résultat en découle.
var world_seed: int = 0
## Côté de la carte (m), centrée sur l'origine, et pas de la grille de hauteur.
var map_size: float = 384.0
var cell: float = 1.0
## Niveau de l'eau stagnante (fixé par l'étape heightmap).
var water_level: float = 0.0

## Rempli par heightmap, modifié (aplanissements) par settlements et roads.
var height: MapGrid
## Rempli par biomes ; settlements y ajoute la zone bâtie.
var biomes: BiomeMap
## Rempli par settlements ; houses renseigne lot.footprint.
var settlements: Array[Settlement] = []
## Rempli par roads.
var roads := RoadNetwork.new()
## Rempli par spawn : position et orientation du joueur.
var spawn := Transform3D.IDENTITY
## Trous du sol (emprises des sous-sols) : rempli par houses, découpé par terrain
## (maillage et collision) et par navigation.
var ground_holes := GroundHoles.new()
## Nœuds dont les collisions (couche 1) entrent dans la cuisson du navmesh des tuiles.
## Rempli par vegetation, lu par navigation.
var nav_geometry: Array[Node3D] = []
## Îlots cuits à part dans leur propre repère (les maisons), reliés au terrain par des liens.
## Rempli par houses, lu par navigation.
var nav_islands: Array[NavIsland] = []
## Rempli par monster : les monstres posés sur le navmesh (ceux de MonsterRegistry.DEFS, dans l'ordre).
var monsters: Array[Monster] = []

## Durée de chaque étape (ms), renseignée par le pipeline.
var timings: Dictionary = {}
## Arbre de scène pour étaler la génération sur plusieurs images (null = d'une traite).
var tree: SceneTree


func _init(p_seed: int) -> void:
	world_seed = p_seed


## Graine dérivée, stable pour une même graine de monde et une même clé.
func seed_for(key: String) -> int:
	return hash("%d/%s" % [world_seed, key]) & 0x7fffffff


## Générateur aléatoire propre à une clé (en général l'id de l'étape).
func rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_for(key)
	return r


func all_lots() -> Array[Lot]:
	var out: Array[Lot] = []
	for s: Settlement in settlements:
		out.append_array(s.lots)
	return out


## Rend la main au moteur pendant une image si possible (await ctx.checkpoint()).
func checkpoint() -> void:
	if tree != null:
		await tree.process_frame
