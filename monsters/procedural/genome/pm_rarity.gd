class_name PMRarity
extends RefCounted
## Rareté (phase 2) : l'aberration seule ne suffit plus. Le score mélange l'aberration (pondérée),
## la rareté de l'archétype, les combos émergents (hors combos signature) et le « spécimen extrême »
## (gènes de forme tirés tout au bord des plages de l'archétype). Barème : tuning/pm_rarity_tuning.tres.

const TUNING: PMRarityTuning = preload("res://monsters/procedural/tuning/pm_rarity_tuning.tres")
const F := PMGeneTable.Family


static func rate(p: PMPhenotype, aberration: float) -> void:
	var arch: PMArchetype = p.archetype
	var score: float = aberration * TUNING.aberration_weight
	var emergent: int = 0
	for c: StringName in p.combos:
		if arch == null or not arch.signature_combos.has(String(c)):
			emergent += 1
	score += TUNING.combo_points * float(emergent)
	if arch != null:
		var mw: float = PMArchetypeRegistry.max_weight()
		if mw > 0.0:
			score += TUNING.archetype_points * clampf(1.0 - arch.weight / mw, 0.0, 1.0)
		score += TUNING.extreme_points * float(extremes(p.genome, arch))
	p.rarity_score = score
	p.rarity = 0
	for limit: float in TUNING.tier_limits:
		if score >= limit:
			p.rarity += 1
	p.rarity = mini(p.rarity, PMPhenotype.RARITY_NAMES.size() - 1)


## Gènes de forme, membres et tête bornés par l'archétype et tirés au bord de leur plage.
static func extremes(g: PMGenome, arch: PMArchetype) -> int:
	var n: int = 0
	for gene: StringName in arch.gene_ranges:
		var i: int = PMGeneTable.index_of(gene)
		if i < 0:
			continue
		var fam: int = PMGeneTable.family_of(i)
		if fam != F.FORME and fam != F.MEMBRES and fam != F.TETE:
			continue
		var r: Vector2 = arch.gene_ranges[gene]
		if r.y - r.x < TUNING.extreme_min_width:
			continue
		var pos: float = arch.position_in_range(gene, g.genes[i])
		if pos <= TUNING.extreme_margin or pos >= 1.0 - TUNING.extreme_margin:
			n += 1
	return n
