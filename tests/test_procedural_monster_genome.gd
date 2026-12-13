extends TestCase
## Monstres procéduraux : génome déterministe, mutations, variété des plans / traits / combos.

const SEEDS: int = 400


func run(_tree: SceneTree) -> void:
	_determinism()
	_mutation()
	_variety()


func _determinism() -> void:
	for s: int in [0, 1, 42, 123456, -7]:
		var a: PMGenome = PMGenome.from_seed(s)
		var b: PMGenome = PMGenome.from_seed(s)
		check(a.fingerprint() == b.fingerprint(), "graine %d : génome non déterministe" % s)
		var pa: PMPhenotype = PMPhenotypeBuilder.build(a)
		var pb: PMPhenotype = PMPhenotypeBuilder.build(b)
		check(pa.name == pb.name and pa.title == pb.title, "graine %d : nom non déterministe" % s)
		check(pa.traits == pb.traits and pa.combos == pb.combos, "graine %d : traits non déterministes" % s)
	check(PMGenome.from_seed(1).fingerprint() != PMGenome.from_seed(2).fingerprint(), "graines 1 et 2 identiques")


func _mutation() -> void:
	var base: PMGenome = PMGenome.from_seed(77)
	var m1: PMGenome = PMMutation.mutate(base, 3)
	var m2: PMGenome = PMMutation.mutate(base, 3)
	check(m1.fingerprint() == m2.fingerprint(), "mutation non déterministe")
	check(m1.fingerprint() != base.fingerprint(), "la mutation ne change rien")
	var other: PMGenome = PMGenome.from_seed(78)
	var c1: PMGenome = PMMutation.crossover(base, other, 5)
	var c2: PMGenome = PMMutation.crossover(base, other, 5)
	check(c1.fingerprint() == c2.fingerprint(), "croisement non déterministe")
	for g: PMGenome in [m1, c1]:
		for v: float in g.genes:
			check(v >= 0.0 and v <= 1.0, "gène hors de 0..1 après opérateur")
		PMPhenotypeBuilder.build(g)


func _variety() -> void:
	var plans: Dictionary = {}
	var combos: Dictionary = {}
	var rarities: Dictionary = {}
	var heads: Dictionary = {}
	var names: Dictionary = {}
	for s: int in SEEDS:
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(s))
		plans[p.plan] = int(plans.get(p.plan, 0)) + 1
		rarities[p.rarity] = int(rarities.get(p.rarity, 0)) + 1
		heads[p.head_count] = int(heads.get(p.head_count, 0)) + 1
		names[p.name + p.title] = true
		for c: StringName in p.combos:
			combos[c] = int(combos.get(c, 0)) + 1
		check(not p.name.is_empty() and not p.traits.is_empty(), "graine %d : nom ou traits vides" % s)
	# Phase 2 : seuls les plans permis par les archétypes sortent, et ils sortent tous.
	var allowed: Dictionary = {}
	for arch: PMArchetype in PMArchetypeRegistry.LIST:
		for pl: int in arch.plans:
			allowed[pl] = true
	check(plans.size() == allowed.size(), "plans de corps manquants : %s (permis : %s)" % [str(plans), str(allowed.keys())])
	for pl: int in plans:
		check(allowed.has(pl), "plan hors archétypes : %s" % PMGeneTable.PLAN_NAMES[pl])
	check(combos.size() >= 15, "trop peu de combos distincts : %d" % combos.size())
	check(rarities.size() >= 3, "trop peu de rangs de rareté : %s" % str(rarities))
	check(heads.size() >= 3, "nombre de têtes trop uniforme : %s" % str(heads))
	check(names.size() > SEEDS * 0.8, "noms trop répétitifs : %d / %d" % [names.size(), SEEDS])
	var plan_text: PackedStringArray = []
	for k: int in plans:
		plan_text.append("%s %d" % [PMGeneTable.PLAN_NAMES[k], plans[k]])
	print("  plans : ", ", ".join(plan_text))
	print("  rareté : ", rarities, "  têtes : ", heads)
	print("  combos (%d/%d) : %s" % [combos.size(), PMCombos.all_ids().size(), str(combos)])
