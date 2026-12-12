class_name PMGenome
extends RefCounted
## Génome d'un monstre procédural : un flottant 0..1 par gène (ordre de PMGeneTable).
## Données pures et déterministes : même graine -> mêmes gènes sur toutes les machines.

## Graine d'origine (ou graine dérivée pour un mutant / un hybride).
var seed_id: int = 0
var genes: PackedFloat32Array = PackedFloat32Array()
## Histoire lisible : « graine 42 », « mutant de 42 (#3) », « 42 × 77 »...
var lineage: String = ""


static func from_seed(s: int) -> PMGenome:
	var g := PMGenome.new()
	g.seed_id = s
	g.lineage = "graine %d" % s
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_genome:%d" % s)
	g.genes.resize(PMGeneTable.count())
	for i: int in PMGeneTable.count():
		g.genes[i] = rng.randf()
	return g


func get_gene(gene: StringName) -> float:
	var i: int = PMGeneTable.index_of(gene)
	assert(i >= 0, "gène inconnu : %s" % gene)
	return genes[i]


func set_gene(gene: StringName, value: float) -> void:
	genes[PMGeneTable.index_of(gene)] = clampf(value, 0.0, 1.0)


func duplicate_genome() -> PMGenome:
	var g := PMGenome.new()
	g.seed_id = seed_id
	g.genes = genes.duplicate()
	g.lineage = lineage
	return g


## Empreinte stable (tests de déterminisme, comparaison entre machines).
func fingerprint() -> String:
	var parts: PackedStringArray = []
	for v: float in genes:
		parts.append("%.5f" % v)
	return ",".join(parts)
