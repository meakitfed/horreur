class_name SpawnProcMonsterAction
extends EventAction
## Monstre(s) procédural(aux) à `distance` m du joueur visé (PMSpawner.spawn_near). Monstre
## « spécifique » : graine tirée jusqu'à ce que son génome respecte gene_min / gene_max
## (gène -> borne 0..1, ex. { &"aggression": 0.6 }) ; seule la graine part sur le réseau.

@export var distance: float = 40.0
@export var count: int = 1
@export var gene_min: Dictionary[StringName, float] = {}
@export var gene_max: Dictionary[StringName, float] = {}


func run(ctx: DirectorContext, who: Node3D) -> void:
	for i: int in maxi(count, 1):
		ctx.director.spawn_proc(who, distance, pick_seed(ctx.rng))


func needs_proc_monsters() -> bool:
	return true


## Graine dont le génome passe le filtre (-1 : aléatoire, laissé au PMSpawner) ; au pire la
## meilleure trouvée en un nombre d'essais borné.
func pick_seed(rng: RandomNumberGenerator) -> int:
	if gene_min.is_empty() and gene_max.is_empty():
		return -1
	var best: int = 0
	var best_miss: float = INF
	for i: int in 400:
		var s: int = rng.randi() & 0x7fffffff
		var miss: float = genome_miss(PMGenome.from_seed(s))
		if miss <= 0.0:
			return s
		if miss < best_miss:
			best_miss = miss
			best = s
	return best


## Écart total du génome aux bornes (0 : il passe le filtre).
func genome_miss(g: PMGenome) -> float:
	var miss: float = 0.0
	for gene: StringName in gene_min:
		miss += maxf(gene_min[gene] - g.get_gene(gene), 0.0)
	for gene: StringName in gene_max:
		miss += maxf(g.get_gene(gene) - gene_max[gene], 0.0)
	return miss
