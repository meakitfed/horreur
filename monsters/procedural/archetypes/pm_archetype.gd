class_name PMArchetype
extends Resource
## Archétype de monstre procédural : UNE idée lisible (« le Grand Maigre penché », « la Grappe de chair »)
## qui borne le tirage des gènes. La graine choisit d'abord l'archétype (PMArchetypeRegistry),
## puis chaque gène est tiré DANS sa plage (PMGenome.from_seed_in). Les gènes restent des 0..1.
## Ajouter un archétype = 1 fichier .tres dans ce dossier + 1 ligne dans PMArchetypeRegistry.LIST.

## Identifiants des matières (même ordre que PMGeneTable.SkinKind). La phase 5 nomme ses
## PMSkinPreset avec ces mêmes identifiants.
const SKIN_IDS: PackedStringArray = ["pale", "raw", "bark", "mold", "plastic", "wax", "ash", "drowned"]

## Identifiant stable (ne jamais le changer : il est dans l'empreinte du génome).
@export var id: StringName = &""
## Nom affiché (visionneuse, fiche).
@export var display_name: String = ""
## L'idée en une phrase (ce qu'on doit lire au premier coup d'œil).
@export_multiline var idea: String = ""
## Poids d'apparition (relatif aux autres archétypes).
@export var weight: float = 1.0
## Plans de corps permis (valeurs de PMGeneTable.Plan) ; le gène « plan » choisit parmi eux.
@export var plans: PackedInt32Array = PackedInt32Array()
## Plage de tirage par gène (gène -> Vector2(min, max) dans 0..1). Gène absent : 0..1.
@export var gene_ranges: Dictionary[StringName, Vector2] = {}
## Détails signature possibles (un seul est retenu par monstre, choisi par la graine).
## Noms de PMDetails.PHENOTYPE_DETAILS ou PMDetails.PART_ONLY.
@export var signature_parts: PackedStringArray = PackedStringArray()
## Détails secondaires permis (au plus PMDetailBudget.max_secondary retenus, cf. PMDetails).
@export var secondary_parts: PackedStringArray = PackedStringArray()
## Matières permises (identifiants de SKIN_IDS) ; le gène « skin_type » choisit parmi elles.
@export var skins: PackedStringArray = PackedStringArray()
## Démarches permises (valeurs de PMGeneTable.Gait) ; le gène « gait » choisit parmi elles.
@export var gaits: PackedInt32Array = PackedInt32Array()
## Profil de voix : clé de PMVoiceProfiles.BY_ARCHETYPE (phase 7) ; par convention = id.
@export var voice_profile: StringName = &""
## Réglages de démarche (lus par la phase 6) : lean, stillness, stride, crouch, lunge, weight...
@export var gait_tuning: Dictionary[StringName, float] = {}
## Combos signature : toujours actifs pour cet archétype (ids de PMCombos), même si leur test échoue.
@export var signature_combos: PackedStringArray = PackedStringArray()
## Sculpt du corps soudé (phase 4, PMSculpt) : intensité 0..1 par opération (orbits, brow, ribs,
## clavicles, spine_ridge, belly_hollow, folds, wounds, noise). Clé absente : PMSculptTuning.defaults.
@export var sculpt: Dictionary[StringName, float] = {}


## Plage du gène (0..1 si l'archétype ne la borne pas).
func range_of(gene: StringName) -> Vector2:
	return gene_ranges.get(gene, Vector2(0.0, 1.0))


## Valeur du gène pour un tirage uniforme t (0..1) dans la plage de l'archétype.
func sample(gene: StringName, t: float) -> float:
	var r: Vector2 = range_of(gene)
	return lerpf(r.x, r.y, t)


## Ramène chaque gène dans sa plage (après mutation ou croisement).
func clamp_genes(genome: PMGenome) -> void:
	for gene: StringName in gene_ranges:
		var i: int = PMGeneTable.index_of(gene)
		if i >= 0:
			var r: Vector2 = gene_ranges[gene]
			genome.genes[i] = clampf(genome.genes[i], r.x, r.y)


## Position (0..1) d'une valeur de gène dans sa plage : sert au barème de rareté (spécimen extrême).
func position_in_range(gene: StringName, value: float) -> float:
	var r: Vector2 = range_of(gene)
	if r.y - r.x < 0.0001:
		return 0.5
	return clampf((value - r.x) / (r.y - r.x), 0.0, 1.0)


## Indices de PMGeneTable.SkinKind permis.
func skin_kinds() -> PackedInt32Array:
	var out := PackedInt32Array()
	for s: String in skins:
		var k: int = SKIN_IDS.find(s)
		if k >= 0:
			out.append(k)
	return out
