extends TestCase
## Monstres procéduraux, phase 2 : archétypes (registre valide, gènes dans les plages, budget de
## détails, combos signature, répartition conforme aux poids, déterminisme, mutation/croisement).

const PER_ARCHETYPE: int = 50
const DISTRIBUTION_SEEDS: int = 2000
## Écart toléré à l'effectif attendu, en écarts-types (loi binomiale).
const DISTRIBUTION_SIGMAS: float = 4.0


func run(_tree: SceneTree) -> void:
	_registry()
	for arch: PMArchetype in PMArchetypeRegistry.LIST:
		_archetype(arch)
	_distribution()
	_determinism()
	_operators()


func _registry() -> void:
	check(PMArchetypeRegistry.LIST.size() >= 8, "moins de 8 archétypes")
	var ids: Dictionary = {}
	var combo_ids: Array[StringName] = PMCombos.all_ids()
	for arch: PMArchetype in PMArchetypeRegistry.LIST:
		var tag: String = String(arch.id)
		check(arch.id != &"" and not ids.has(arch.id), "archétype sans id ou en double : %s" % tag)
		ids[arch.id] = true
		check(not arch.display_name.is_empty() and not arch.idea.is_empty(), "%s : nom ou idée vide" % tag)
		check(arch.weight > 0.0, "%s : poids nul" % tag)
		check(not arch.plans.is_empty(), "%s : aucun plan permis" % tag)
		for pl: int in arch.plans:
			check(pl >= 0 and pl < PMGeneTable.PLAN_NAMES.size(), "%s : plan inconnu %d" % [tag, pl])
		for gene: StringName in arch.gene_ranges:
			var r: Vector2 = arch.gene_ranges[gene]
			check(PMGeneTable.index_of(gene) >= 0, "%s : gène inconnu %s" % [tag, gene])
			check(r.x >= 0.0 and r.y <= 1.0 and r.x <= r.y, "%s : plage invalide pour %s" % [tag, gene])
		check(arch.signature_parts.size() >= 1, "%s : pas de détail signature" % tag)
		for d: String in arch.signature_parts + arch.secondary_parts:
			check(PMDetails.is_known(StringName(d)), "%s : détail inconnu %s" % [tag, d])
		check(arch.skin_kinds().size() == arch.skins.size() and not arch.skins.is_empty(), "%s : matière inconnue" % tag)
		for g: int in arch.gaits:
			check(g >= 0 and g < PMGeneTable.GAIT_NAMES.size(), "%s : démarche inconnue %d" % [tag, g])
		check(arch.voice_profile != &"", "%s : pas de profil de voix" % tag)
		for c: String in arch.signature_combos:
			check(combo_ids.has(StringName(c)), "%s : combo signature inconnu %s" % [tag, c])
		check(PMArchetypeRegistry.get_by_id(arch.id) == arch, "%s : get_by_id ne le retrouve pas" % tag)


## Chaque archétype : 50 graines valides, gènes dans les plages, budget respecté.
func _archetype(arch: PMArchetype) -> void:
	var tag: String = String(arch.id)
	var budget_max: int = 1 + PMDetails.BUDGET.max_secondary
	var allowed_skins: PackedInt32Array = arch.skin_kinds()
	for k: int in PER_ARCHETYPE:
		var s: int = 31337 + k * 101
		var g: PMGenome = PMGenome.from_seed_in(s, arch)
		check(g.archetype_id == arch.id, "%s/%d : archétype non retenu dans le génome" % [tag, s])
		for i: int in g.genes.size():
			var r: Vector2 = arch.range_of(PMGeneTable.gene_name(i))
			if g.genes[i] < r.x - 0.00001 or g.genes[i] > r.y + 0.00001:
				check(false, "%s/%d : gène %s hors plage (%.3f)" % [tag, s, PMGeneTable.gene_name(i), g.genes[i]])
		var p: PMPhenotype = PMPhenotypeBuilder.build(g)
		check(p.archetype == arch, "%s/%d : phénotype sans son archétype" % [tag, s])
		check(arch.plans.has(p.plan), "%s/%d : plan %s non permis" % [tag, s, p.plan_name()])
		check(allowed_skins.has(p.skin_type), "%s/%d : matière %d non permise" % [tag, s, p.skin_type])
		check(not p.name.is_empty() and not p.traits.is_empty(), "%s/%d : nom ou traits vides" % [tag, s])
		# Budget : 1 signature + au plus max_secondary, et seuls les détails gardés sont visibles.
		check(p.details.size() <= budget_max, "%s/%d : %d détails (max %d)" % [tag, s, p.details.size(), budget_max])
		check(p.details.size() >= 1 and p.details[0] == p.signature_detail, "%s/%d : signature absente" % [tag, s])
		check(PMDetails.count_present(p) <= budget_max, "%s/%d : %d détails visibles" % [tag, s, PMDetails.count_present(p)])
		for d: String in PMDetails.PHENOTYPE_DETAILS:
			if PMDetails.has_detail(p, StringName(d)):
				check(p.details.has(StringName(d)), "%s/%d : détail %s hors budget" % [tag, s, d])
		if PMDetails.PHENOTYPE_DETAILS.has(String(p.signature_detail)):
			check(PMDetails.has_detail(p, p.signature_detail), "%s/%d : signature %s invisible" % [tag, s, p.signature_detail])
		for c: String in arch.signature_combos:
			check(p.combos.has(StringName(c)), "%s/%d : combo signature %s absent" % [tag, s, c])
		check(p.rarity >= 0 and p.rarity < PMPhenotype.RARITY_NAMES.size(), "%s/%d : rareté invalide" % [tag, s])
		var spec: PMBodySpec = PMBodyPlanner.build(p)
		check(spec.bone_count() > 0, "%s/%d : corps sans os" % [tag, s])


## Répartition des archétypes conforme aux poids (± DISTRIBUTION_SIGMAS écarts-types).
func _distribution() -> void:
	var counts: Dictionary = {}
	for s: int in DISTRIBUTION_SEEDS:
		var id: StringName = PMGenome.from_seed(s).archetype_id
		counts[id] = int(counts.get(id, 0)) + 1
	var total: float = PMArchetypeRegistry.total_weight()
	var text: PackedStringArray = []
	for arch: PMArchetype in PMArchetypeRegistry.LIST:
		var prob: float = arch.weight / total
		var expected: float = prob * float(DISTRIBUTION_SEEDS)
		var sigma: float = sqrt(float(DISTRIBUTION_SEEDS) * prob * (1.0 - prob))
		var got: int = int(counts.get(arch.id, 0))
		text.append("%s %d/%.0f" % [arch.id, got, expected])
		check(absf(float(got) - expected) <= DISTRIBUTION_SIGMAS * sigma,
				"répartition : %s sort %d fois (%.0f attendu)" % [arch.id, got, expected])
	print("  archétypes sur %d graines : %s" % [DISTRIBUTION_SEEDS, ", ".join(text)])


func _determinism() -> void:
	for s: int in [0, 1, 42, 123456, -7, 99999]:
		var a: PMGenome = PMGenome.from_seed(s)
		var b: PMGenome = PMGenome.from_seed(s)
		check(a.archetype_id == b.archetype_id, "graine %d : archétype non déterministe" % s)
		check(a.fingerprint() == b.fingerprint(), "graine %d : empreinte non déterministe" % s)
		check(a.fingerprint().begins_with(String(a.archetype_id)), "graine %d : archétype absent de l'empreinte" % s)
		var pa: PMPhenotype = PMPhenotypeBuilder.build(a)
		var pb: PMPhenotype = PMPhenotypeBuilder.build(b)
		check(pa.details == pb.details and pa.combos == pb.combos, "graine %d : détails non déterministes" % s)
		check(is_equal_approx(pa.rarity_score, pb.rarity_score), "graine %d : rareté non déterministe" % s)


## Mutation : même archétype, gènes restés dans les plages ; croisement : archétype du 1er parent.
func _operators() -> void:
	for s: int in 20:
		var base: PMGenome = PMGenome.from_seed(500 + s)
		var arch: PMArchetype = base.get_archetype()
		var m: PMGenome = PMMutation.mutate(base, s, 1.0)
		check(m.archetype_id == base.archetype_id, "mutant de %d : archétype changé" % (500 + s))
		for i: int in m.genes.size():
			var r: Vector2 = arch.range_of(PMGeneTable.gene_name(i))
			check(m.genes[i] >= r.x - 0.00001 and m.genes[i] <= r.y + 0.00001,
					"mutant de %d : gène %s hors plage" % [500 + s, PMGeneTable.gene_name(i)])
		var other: PMGenome = PMGenome.from_seed(900 + s)
		var c: PMGenome = PMMutation.crossover(base, other, s)
		check(c.archetype_id == base.archetype_id, "hybride %d × %d : archétype du 1er parent attendu" % [500 + s, 900 + s])
		PMPhenotypeBuilder.build(m)
		PMPhenotypeBuilder.build(c)
