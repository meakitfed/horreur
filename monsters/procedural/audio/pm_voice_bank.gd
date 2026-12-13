class_name PMVoiceBank
extends RefCounted
## Banque de variantes d'un monstre : Dictionary catégorie -> Array de PMVoiceVariant.
## N variantes par catégorie (PMAudioTuning), chacune avec ses paramètres tirés (PMVoiceRecipes) et
## 2-3 couches (PMVoiceRegistry). Pure et déterministe (graine + profil) : tourne sur un fil de travail.

const TUNING_RES := preload("res://monsters/procedural/tuning/pm_audio_tuning.tres")
## Catégories mixées en un seul tampon dès la synthèse (boucle de souffle, pas fréquents).
const SINGLE_STEM: Array[StringName] = [&"breath", &"step", &"slither"]
const SINGLE_STEM_PEAK: float = 0.7


static func tuning() -> PMAudioTuning:
	return TUNING_RES as PMAudioTuning


## Banque d'un phénotype ; profil null = celui de son archétype (PMVoiceProfiles.for_phenotype).
## variants > 0 remplace le nombre de variantes du réglage (tests rapides).
static func build(p: PMPhenotype, profile: PMVoiceProfile = null, keep_raw: bool = false,
		variants: int = 0) -> Dictionary:
	var prof: PMVoiceProfile = profile if profile != null else PMVoiceProfiles.for_phenotype(p)
	return build_from_traits(PMVoiceTraits.from(p, prof), keep_raw, variants)


static func build_from_traits(t: PMVoiceTraits, keep_raw: bool = false, variants: int = 0) -> Dictionary:
	var tun: PMAudioTuning = tuning()
	var layers: Dictionary = PMVoiceRegistry.make_all()
	var bank: Dictionary = {}
	for cat: StringName in t.categories:
		if not PMVoiceRecipes.has(cat):
			continue
		var count: int = maxi(variants, 2) if variants > 0 else tun.count_for(cat)
		var list: Array[PMVoiceVariant] = []
		for i: int in count:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash("pm_voice:%d:%s:%s:%d" % [t.seed_id, t.profile_id, cat, i])
			var v: PMVoiceParams = PMVoiceRecipes.draw(cat, i, t, rng, tun)
			list.append(_render(v, t, layers, rng, keep_raw))
		bank[cat] = list
	return bank


static func _render(v: PMVoiceParams, t: PMVoiceTraits, layers: Dictionary, rng: RandomNumberGenerator,
		keep_raw: bool) -> PMVoiceVariant:
	var out := PMVoiceVariant.new()
	out.category = v.category
	out.index = v.index
	out.pitch = v.pitch
	var bufs: Array[PackedFloat32Array] = []
	var gains := PackedFloat32Array()
	var offsets := PackedFloat32Array()
	for k: int in v.layer_ids.size():
		var layer: PMVoiceLayer = layers.get(v.layer_ids[k]) as PMVoiceLayer
		if layer == null:
			continue
		bufs.append(layer.render(t, v, rng))
		gains.append(v.gains[k])
		offsets.append(v.offsets[k])
	if bufs.is_empty():
		bufs.append(PackedFloat32Array([0.0]))
		gains.append(1.0)
		offsets.append(0.0)
	if SINGLE_STEM.has(v.category):
		var loop: bool = v.category == &"breath"
		var mixed := PackedFloat32Array()
		# Une boucle garde la durée de la couche principale (sinon la boucle bégaye).
		var total: int = bufs[0].size()
		if not loop:
			for k: int in bufs.size():
				total = maxi(total, PMSynth.samples(offsets[k]) + bufs[k].size())
		mixed.resize(total)
		for k: int in bufs.size():
			PMSynth.mix_into(mixed, bufs[k], PMSynth.samples(offsets[k]) if k > 0 else 0, gains[k])
		PMSynth.normalize(mixed, SINGLE_STEM_PEAK)
		out.add_stem(mixed, 1.0, 0.0, loop, keep_raw)
	else:
		for k: int in bufs.size():
			out.add_stem(bufs[k], gains[k], offsets[k], false, keep_raw)
	return out


## Nombre de variantes par catégorie (catégorie -> int).
static func counts(bank: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in bank.keys():
		var arr: Array = bank[k]
		out[k] = arr.size()
	return out
