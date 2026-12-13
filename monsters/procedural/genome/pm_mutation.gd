class_name PMMutation
extends RefCounted
## Opérateurs génétiques déterministes (seedés) : mutation et croisement de génomes.


## Variante du génome : la plupart des gènes bougent un peu, quelques-uns sautent (macro-mutation).
## strength 0..1 : 0.3 = cousin proche, 1 = mutant franc.
static func mutate(source: PMGenome, mutation_seed: int, strength: float = 0.35) -> PMGenome:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_mutate:%d:%d" % [source.seed_id, mutation_seed])
	var g: PMGenome = source.duplicate_genome()
	g.seed_id = hash("%d/%d" % [source.seed_id, mutation_seed]) & 0x7fffffff
	g.lineage = "mutant de %s (#%d)" % [source.lineage, mutation_seed]
	var touched: int = 0
	for i: int in g.genes.size():
		var roll: float = rng.randf()
		if roll < 0.04 + 0.12 * strength:
			g.genes[i] = rng.randf()  # macro-mutation : le gène est retiré au sort
			touched += 1
		elif roll < 0.25 + 0.5 * strength:
			g.genes[i] = clampf(g.genes[i] + rng.randfn(0.0, 0.05 + 0.15 * strength), 0.0, 1.0)
			touched += 1
	# Une mutation doit se voir : au moins un gène de forme ou de tête change franchement.
	if touched == 0 or rng.randf() < strength:
		var visible: PackedStringArray = ["head_count", "eye_count", "horns", "tentacles", "skin_type", "arm_pairs"]
		var gene: StringName = StringName(visible[rng.randi_range(0, visible.size() - 1)])
		g.set_gene(gene, rng.randf())
	_keep_in_archetype(g)
	return g


## Hybride : chaque famille de gènes vient en bloc de l'un ou l'autre parent (le corps de l'un,
## la voix de l'autre...), avec un peu de mélange et une légère mutation.
static func crossover(a: PMGenome, b: PMGenome, cross_seed: int) -> PMGenome:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_cross:%d:%d:%d" % [a.seed_id, b.seed_id, cross_seed])
	var from_a: Array[bool] = []
	for f: int in PMGeneTable.FAMILY_NAMES.size():
		from_a.append(rng.randf() < 0.5)
	var g := PMGenome.new()
	g.seed_id = hash("%d×%d:%d" % [a.seed_id, b.seed_id, cross_seed]) & 0x7fffffff
	g.lineage = "hybride (%s × %s)" % [a.lineage, b.lineage]
	g.archetype_id = a.archetype_id  # un hybride garde l'archétype du premier parent
	g.genes.resize(a.genes.size())
	for i: int in a.genes.size():
		var family: int = PMGeneTable.family_of(i)
		var main: float = a.genes[i] if from_a[family] else b.genes[i]
		var other: float = b.genes[i] if from_a[family] else a.genes[i]
		var v: float = main
		if rng.randf() < 0.15:
			v = lerpf(main, other, rng.randf())  # gène « intermédiaire »
		g.genes[i] = clampf(v + rng.randfn(0.0, 0.02), 0.0, 1.0)
	_keep_in_archetype(g)
	return g


## Le mutant / l'hybride reste dans les plages de son archétype (pas de retour au « trop particulier »).
static func _keep_in_archetype(g: PMGenome) -> void:
	var arch: PMArchetype = g.get_archetype()
	if arch != null:
		arch.clamp_genes(g)
