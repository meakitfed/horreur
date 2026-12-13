class_name PMPhenotypeBuilder
extends RefCounted
## Génome -> phénotype : traduit chaque gène 0..1 en valeur utile (plages, choix pondérés, queues
## rares), selon le plan de corps. Plan, matière et démarche sont choisis parmi ceux que permet
## l'archétype. Puis cohérence, budget de détails, combos (+ combos signature), traits, nom, rareté.

const P := PMGeneTable.Plan

## Palette d'yeux (lueur) ; le noir ne brille presque pas.
const EYE_COLORS: Array[Color] = [Color(0.85, 0.92, 1.0), Color(0.75, 1.0, 0.35), Color(1.0, 0.12, 0.08),
		Color(1.0, 0.62, 0.15), Color(0.45, 0.75, 1.0), Color(0.72, 0.35, 1.0), Color(0.05, 0.05, 0.05)]

## Couleurs de base (clair, sombre) par matière de peau (indices de PMGeneTable.SkinKind).
const SKIN_BASE: Array[Color] = [
	Color(0.72, 0.7, 0.66), Color(0.35, 0.32, 0.31),
	Color(0.62, 0.22, 0.2), Color(0.3, 0.05, 0.06),
	Color(0.36, 0.27, 0.19), Color(0.12, 0.09, 0.07),
	Color(0.5, 0.55, 0.42), Color(0.2, 0.25, 0.15),
	Color(0.86, 0.79, 0.72), Color(0.58, 0.48, 0.44),
	Color(0.9, 0.86, 0.72), Color(0.6, 0.5, 0.35),
	Color(0.32, 0.32, 0.33), Color(0.08, 0.08, 0.09),
	Color(0.45, 0.55, 0.6), Color(0.15, 0.2, 0.28),
]


static func build(genome: PMGenome) -> PMPhenotype:
	var p := PMPhenotype.new()
	p.genome = genome
	p.archetype = genome.get_archetype()
	_forme(p, genome)
	_membres(p, genome)
	_tete(p, genome)
	_peau(p, genome)
	_mouvement(p, genome)
	_voix(p, genome)
	_esprit(p, genome)
	PMCoherence.apply(p)
	PMDetails.apply(p, p.archetype)
	PMCombos.apply(p, p.archetype.signature_combos if p.archetype != null else PackedStringArray())
	PMTraits.describe(p)
	PMNaming.name_monster(p)
	return p


static func pick_weighted(g: float, weights: PackedFloat32Array) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += w
	var acc: float = 0.0
	for i: int in weights.size():
		acc += weights[i] / total
		if g < acc:
			return i
	return weights.size() - 1


static func pick(g: float, n: int) -> int:
	return mini(int(g * float(n)), n - 1)


## Choix parmi les valeurs permises par l'archétype (liste vide : fallback).
static func pick_allowed(g: float, allowed: PackedInt32Array, fallback: int) -> int:
	if allowed.is_empty():
		return fallback
	return allowed[pick(g, allowed.size())]


## Valeur entre a et b ; au-delà de tail_from, le gène pousse jusqu'à tail_max (queue rare).
static func ranged(g: float, a: float, b: float, tail_from: float = 2.0, tail_max: float = 0.0) -> float:
	if g > tail_from:
		return lerpf(b, tail_max, (g - tail_from) / (1.0 - tail_from))
	return lerpf(a, b, minf(g / minf(tail_from, 1.0), 1.0))


static func _forme(p: PMPhenotype, g: PMGenome) -> void:
	p.plan = pick_weighted(g.get_gene(&"plan"), PMGeneTable.PLAN_WEIGHTS)
	if p.archetype != null:
		p.plan = pick_allowed(g.get_gene(&"plan"), p.archetype.plans, p.plan)
	p.scale = ranged(g.get_gene(&"scale"), 0.6, 1.45, 0.94, 2.1)
	p.girth = lerpf(0.09, 0.26, g.get_gene(&"girth")) * p.scale
	p.fat = smoothstep(0.62, 1.0, g.get_gene(&"girth"))
	var sl: float = g.get_gene(&"spine_len")
	var seg: float = g.get_gene(&"spine_segs")
	var lens: Dictionary = {
		P.BIPED: Vector2(0.55, 0.85), P.TRIPOD: Vector2(0.6, 1.0), P.QUADRUPED: Vector2(0.8, 1.5),
		P.HEXAPOD: Vector2(1.0, 1.6), P.ARACHNID: Vector2(0.35, 0.6), P.CRAWLER: Vector2(0.8, 1.25),
		P.SERPENT: Vector2(2.2, 4.0), P.CENTIPEDE: Vector2(1.4, 2.6), P.FLOATER: Vector2(0.5, 0.9),
		P.COLONY: Vector2(0.3, 0.5),
	}
	var r: Vector2 = lens[p.plan]
	p.spine_len = lerpf(r.x, r.y, sl) * p.scale
	match p.plan:
		P.SERPENT:
			p.spine_segs = 10 + int(seg * 6.0)
		P.CENTIPEDE:
			p.spine_segs = 6 + int(seg * 5.0)
		P.COLONY:
			p.spine_segs = 5 + int(seg * 7.0)  # nombre de petits corps
		_:
			p.spine_segs = 3 + int(seg * 3.0)
	p.hunch = g.get_gene(&"hunch")
	p.asym = pow(g.get_gene(&"asym"), 2.0)
	var t: float = g.get_gene(&"tail")
	p.tail_len = 0.0 if t < 0.55 else (t - 0.55) / 0.45 * 1.5 * p.scale


static func _membres(p: PMPhenotype, g: PMGenome) -> void:
	var ll: float = g.get_gene(&"leg_len")
	match p.plan:
		P.BIPED:
			p.leg_pairs = 1
			p.leg_len = ranged(ll, 0.75, 1.2, 0.88, 1.9) * p.scale
		P.TRIPOD:
			p.leg_pairs = 1
			p.leg_len = ranged(ll, 0.9, 1.6, 0.9, 2.2) * p.scale
		P.QUADRUPED:
			p.leg_pairs = 2
			p.leg_len = ranged(ll, 0.5, 1.0, 0.9, 1.7) * p.scale
		P.HEXAPOD:
			p.leg_pairs = 3
			p.leg_len = lerpf(0.45, 0.85, ll) * p.scale
		P.ARACHNID:
			p.leg_pairs = 4
			p.leg_len = ranged(ll, 0.6, 1.2, 0.85, 1.9) * p.scale
		P.CENTIPEDE:
			p.leg_pairs = mini(p.spine_segs - 1, 9)
			p.leg_len = lerpf(0.22, 0.4, ll) * p.scale
		_:
			p.leg_pairs = 0
			p.leg_len = lerpf(0.4, 0.8, ll) * p.scale  # jambes traînées (rampant) ou pendantes
	p.leg_thick = lerpf(0.028, 0.085, g.get_gene(&"leg_thick")) * p.scale
	p.knee_inverted = g.get_gene(&"knee_invert") > 0.62
	var ap: float = g.get_gene(&"arm_pairs")
	match p.plan:
		P.BIPED, P.TRIPOD:
			p.arm_pairs = 0 if ap < 0.07 else (1 if ap < 0.8 else (2 if ap < 0.95 else 3))
		P.CRAWLER:
			p.arm_pairs = 1 if ap < 0.8 else 2
		P.FLOATER:
			p.arm_pairs = 1 + pick(ap, 3)
		P.QUADRUPED, P.HEXAPOD, P.SERPENT, P.ARACHNID, P.CENTIPEDE:
			p.arm_pairs = 1 if ap > 0.72 else 0
		_:
			p.arm_pairs = 0
	p.arm_len = ranged(g.get_gene(&"arm_len"), 0.55, 1.15, 0.88, 1.8) * p.scale
	p.extra_limb = g.get_gene(&"extra_limb") > 0.86 and p.plan != P.COLONY
	p.missing_limb = g.get_gene(&"missing_limb") > 0.9
	p.claws = g.get_gene(&"claws")


static func _tete(p: PMPhenotype, g: PMGenome) -> void:
	var hc: float = g.get_gene(&"head_count")
	p.head_count = 0 if hc < 0.06 else (1 if hc < 0.86 else (2 if hc < 0.96 else 3))
	p.neck_len = ranged(g.get_gene(&"neck_len"), 0.06, 0.42, 0.88, 1.2) * p.scale
	p.head_size = lerpf(0.17, 0.36, g.get_gene(&"head_size")) * p.scale
	p.head_shape = pick(g.get_gene(&"head_shape"), PMGeneTable.HEAD_NAMES.size())
	p.jaw = g.get_gene(&"jaw")
	var ec: float = g.get_gene(&"eye_count")
	var counts: PackedInt32Array = [0, 1, 2, 2, 2, 2, 2, 2, 3, 4, 4, 6, 6, 8, 9, 12, 16]
	p.eye_count = counts[pick(ec, counts.size())]
	p.eye_size = lerpf(0.014, 0.045, g.get_gene(&"eye_size")) * p.scale
	if p.eye_count >= 6:
		p.eye_size *= 0.65
	p.eye_place = pick_weighted(g.get_gene(&"eye_place"), PackedFloat32Array([1.6, 0.7, 0.45, 0.4, 0.3]))
	p.eye_color = EYE_COLORS[pick(g.get_gene(&"eye_hue"), EYE_COLORS.size())]
	p.eye_glow = lerpf(0.25, 3.0, g.get_gene(&"eye_glow"))
	var bm: float = g.get_gene(&"body_mouths")
	p.body_mouths = 0 if bm < 0.8 else (1 if bm < 0.92 else (2 if bm < 0.98 else 3))
	var h: float = g.get_gene(&"horns")
	p.horns = 0 if h < 0.6 else (2 if h < 0.82 else (1 if h < 0.9 else 4))
	var sp: float = g.get_gene(&"spikes")
	p.spikes = 0.0 if sp < 0.6 else (sp - 0.6) / 0.4
	var gr: float = g.get_gene(&"growths")
	p.growths = 0 if gr < 0.62 else 1 + int((gr - 0.62) / 0.38 * 7.0)
	var te: float = g.get_gene(&"tentacles")
	p.tentacles = 0 if te < 0.74 else 2 + int((te - 0.74) / 0.26 * 6.0)


static func _peau(p: PMPhenotype, g: PMGenome) -> void:
	p.skin_type = pick(g.get_gene(&"skin_type"), PMGeneTable.SKIN_NAMES.size())
	if p.archetype != null:
		p.skin_type = pick_allowed(g.get_gene(&"skin_type"), p.archetype.skin_kinds(), p.skin_type)
	var hue_shift: float = (g.get_gene(&"skin_hue") - 0.5) * 0.14
	p.skin_color = _shift(SKIN_BASE[p.skin_type * 2], hue_shift)
	p.skin_dark = _shift(SKIN_BASE[p.skin_type * 2 + 1], hue_shift)
	p.veins = pow(g.get_gene(&"veins"), 1.5)
	p.spots = pow(g.get_gene(&"spots"), 1.3)
	p.wetness = g.get_gene(&"wetness")
	var tr: float = g.get_gene(&"translucency")
	p.translucency = 0.0 if tr < 0.6 else (tr - 0.6) / 0.4
	var bl: float = g.get_gene(&"blood")
	p.blood = 0.0 if bl < 0.55 else (bl - 0.55) / 0.45
	p.rags = g.get_gene(&"rags") > 0.72


static func _shift(c: Color, hue_shift: float) -> Color:
	var out := Color.from_hsv(fposmod(c.h + hue_shift, 1.0), c.s, c.v)
	return out


static func _mouvement(p: PMPhenotype, g: PMGenome) -> void:
	p.speed = lerpf(0.5, 2.4, g.get_gene(&"speed")) * sqrt(p.scale)
	p.jerk = pow(g.get_gene(&"jerk"), 1.5)
	p.gait = pick(g.get_gene(&"gait"), PMGeneTable.GAIT_NAMES.size())
	if p.archetype != null:
		p.gait = pick_allowed(g.get_gene(&"gait"), p.archetype.gaits, p.gait)
	p.tremor = pow(g.get_gene(&"tremor"), 2.0)
	p.tic_rate = pow(g.get_gene(&"tic_rate"), 2.0) * 0.8
	p.idle_style = pick(g.get_gene(&"idle_style"), PMGeneTable.IDLE_NAMES.size())
	p.sway = g.get_gene(&"sway")


static func _voix(p: PMPhenotype, g: PMGenome) -> void:
	p.pitch_hz = 190.0 / pow(maxf(p.body_size(), 0.3), 0.8) * lerpf(0.55, 1.7, g.get_gene(&"pitch"))
	p.rasp = g.get_gene(&"rasp")
	p.vowel = pick(g.get_gene(&"formant"), PMGeneTable.VOWELS.size())
	p.breath_rate = lerpf(0.15, 0.8, g.get_gene(&"breath_rate"))
	p.click = g.get_gene(&"click")
	p.whisper = g.get_gene(&"whisper")
	p.voice_chaos = g.get_gene(&"voice_chaos")


static func _esprit(p: PMPhenotype, g: PMGenome) -> void:
	p.curiosity = g.get_gene(&"curiosity")
	p.aggression = g.get_gene(&"aggression")
	p.timidity = g.get_gene(&"timidity")
	p.light_response = pick_weighted(g.get_gene(&"light_response"), PackedFloat32Array([1.2, 1.0, 0.7, 0.7, 0.6, 0.7]))
	p.sociability = g.get_gene(&"sociability")
	p.noise_attraction = g.get_gene(&"noise_attraction")
	p.mimicry = 0.0 if g.get_gene(&"mimicry") < 0.6 else (g.get_gene(&"mimicry") - 0.6) / 0.4
	p.territorial = g.get_gene(&"territorial")
