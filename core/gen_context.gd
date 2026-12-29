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
## Réseaux souterrains (mines) : rempli par underground, lu par houses (trappes), terrain (via
## ground_holes) et navigation (via nav_islands).
var underground: Array[UndergroundNetwork] = []
## Zones des souterrains (salles, tronçons, croisements, entrées, escaliers) avec points d'ancrage
## au sol, au plafond et aux parois : rempli par underground, lu par l'éclairage et l'ambiance.
var underground_zones: Array[UndergroundZone] = []
## Racine de chaque réseau (même ordre que underground), où l'ambiance pose son décor (masquée
## avec le réseau) : rempli par underground, lu par underground_ambience.
var underground_roots: Array[Node3D] = []
## Paysage sonore du souterrain (null dans l'éditeur) : créé par underground, nourri par
## underground_ambience.
var underground_soundscape: UndergroundSoundscape
## Emplacements pris par les luminaires et commandes des mines (x, y, z monde, rayon) : rempli
## par underground_lights, évité par le décor de underground_ambience.
var underground_reserved: Array[Vector4] = []
## Trappe de cave vers la mine par graine de maison : rempli par underground, lu par houses.
var mine_hatches: Dictionary[int, MineHatch] = {}
## Accès aux caves (sous-sols) des maisons : rempli par houses, lu par le debug (CellarTour).
var cellars: Array[CellarSpot] = []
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

## Tranche de travail entre deux images pendant la génération (ms). C'est un chargement : de
## longues images ne gênent pas, alors que chaque image rendue en plus coûte son temps d'affichage.
const LOAD_BUDGET_MS := 40.0

## Durée de chaque étape (ms), renseignée par le pipeline.
var timings: Dictionary = {}
## Vrai quand toutes les étapes ont tourné (renseigné par le pipeline) : ce qui se streame en
## jeu (collisions de la végétation) attend la fin de la génération.
var finished: bool = false
## Calculs lourds déjà faits (mondes livrés, WorldLibrary) ou à noter (tools/mondes) ; vide sinon.
var memo := WorldMemo.new()
## Arbre de scène pour étaler la génération sur plusieurs images (null = d'une traite).
var tree: SceneTree
var _slice_start: int = 0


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


## À appeler dans les travaux longs : rend la main au moteur pendant une image (si possible)
## quand la tranche de LOAD_BUDGET_MS est écoulée.
func checkpoint() -> void:
	if tree != null and Time.get_ticks_usec() - _slice_start >= int(LOAD_BUDGET_MS * 1000.0):
		await next_frame()


## Attente d'un travail en tâche de fond : rend une image seulement quand la tranche est écoulée,
## sinon laisse un instant le processeur aux threads de travail.
func wait_task() -> void:
	if tree != null and Time.get_ticks_usec() - _slice_start >= int(LOAD_BUDGET_MS * 1000.0):
		await next_frame()
	else:
		OS.delay_usec(200)


## Rend la main une image (si possible), sans condition.
func next_frame() -> void:
	if tree != null:
		await tree.process_frame
		_slice_start = Time.get_ticks_usec()
