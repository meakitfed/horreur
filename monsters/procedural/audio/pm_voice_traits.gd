class_name PMVoiceTraits
extends RefCounted
## Voix d'un monstre résumée en nombres : gènes de voix du phénotype placés dans les plages du
## profil d'archétype. Seule entrée de la synthèse (pur, utilisable sur un fil de travail).

const ALL_VOWELS: PackedInt32Array = [0, 1, 2, 3, 4]
## Catégories toujours présentes.
const BASE_CATEGORIES: Array[StringName] = [&"breath", &"step", &"growl", &"scream", &"rale", &"click"]

var seed_id: int = 0
var profile_id: StringName = &"default"
var size: float = 1.0
var f0: float = 110.0
var rasp: float = 0.3
var chaos: float = 0.2
var vowels: PackedInt32Array = ALL_VOWELS
var vowel_home: int = 0
var formant_shift: float = 1.0
var tempo: float = 1.0
var sub: float = 0.0
var wet: float = 0.2
var click: float = 0.3
var claws: float = 0.3
var breath_rate: float = 0.4
var creak: bool = false
var chorus: int = 1
var layers: PackedStringArray = []
var category_bias: Dictionary = {}
var categories: Array[StringName] = []


static func from(p: PMPhenotype, prof: PMVoiceProfile) -> PMVoiceTraits:
	var t := PMVoiceTraits.new()
	t.seed_id = p.genome.seed_id
	t.profile_id = prof.id
	t.size = clampf(p.body_size(), 0.3, 4.0)
	t.f0 = clampf(p.pitch_hz * prof.pitch_scale, prof.pitch_range.x, prof.pitch_range.y)
	t.rasp = lerpf(prof.rasp_range.x, prof.rasp_range.y, p.rasp)
	t.chaos = lerpf(prof.chaos_range.x, prof.chaos_range.y, p.voice_chaos)
	t.vowels = prof.vowels if not prof.vowels.is_empty() else ALL_VOWELS
	t.vowel_home = t.vowels[p.vowel % t.vowels.size()]
	t.formant_shift = clampf(1.2 / sqrt(t.size), 0.6, 1.5) * prof.formant_shift
	t.tempo = maxf(prof.tempo, 0.2)
	t.sub = clampf(clampf(t.size - 1.0, 0.0, 0.8) + prof.sub_amount, 0.0, 1.0)
	t.wet = 1.0 if p.has_fx(&"gurgle") else p.wetness
	t.click = p.click
	t.claws = p.claws
	t.breath_rate = p.breath_rate * t.tempo
	t.creak = p.has_fx(&"creak")
	if p.has_fx(&"chorus"):
		t.chorus = clampi(p.head_count + p.body_mouths, 2, 3)
	t.layers = prof.layers
	t.category_bias = prof.category_bias
	t.categories.assign(BASE_CATEGORIES)
	if p.whisper > 0.35 or p.has_fx(&"whisper_choir") or p.has_fx(&"ventriloquist"):
		t.categories.append(&"whisper")
	if p.has_fx(&"giggle"):
		t.categories.append(&"giggle")
	if p.plan == PMGeneTable.Plan.SERPENT or p.plan == PMGeneTable.Plan.CRAWLER or p.has_fx(&"limp"):
		t.categories.append(&"slither")
	if p.leg_pairs >= 3:
		t.categories.append(&"chitter")
	for extra: String in prof.extra_categories:
		var cat := StringName(extra)
		if not t.categories.has(cat):
			t.categories.append(cat)
	return t


## Couche permise par le profil (liste vide = toutes).
func allows(layer_id: StringName) -> bool:
	return layers.is_empty() or layers.has(String(layer_id))
