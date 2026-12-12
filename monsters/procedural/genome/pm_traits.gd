class_name PMTraits
extends RefCounted
## Traits lisibles (panneau de la visionneuse) et rareté (points d'aberration).

const P := PMGeneTable.Plan

const PLAN_RARITY: PackedFloat32Array = [0.0, 0.0, 0.4, 0.5, 0.6, 0.6, 0.8, 1.0, 1.2, 1.0]
const TIER_LIMITS: PackedFloat32Array = [1.5, 2.8, 4.2, 6.0]


static func describe(p: PMPhenotype) -> void:
	var t: PackedStringArray = []
	var score: float = PLAN_RARITY[p.plan]
	t.append("%s, %.1f m" % [p.plan_name(), p.scale * 1.8])
	if p.fat > 0.4:
		t.append("obèse")
	elif p.girth < 0.12 * p.scale:
		t.append("décharné")
	if p.hunch > 0.75:
		t.append("très voûté")
	if p.asym > 0.45:
		t.append("asymétrique")
		score += 0.3
	if p.tail_len > 0.0:
		t.append("queue de %.1f m" % p.tail_len)
	if p.has_legs():
		if p.leg_len > 1.45 * p.scale:
			t.append("jambes immenses")
			score += 0.4
		if p.knee_inverted:
			t.append("genoux inversés")
			score += 0.2
	if p.arm_pairs > 1:
		t.append("%d paires de bras" % p.arm_pairs)
		score += 0.4 * float(p.arm_pairs - 1)
	if p.arm_pairs > 0 and p.arm_len > 1.3 * p.scale:
		t.append("bras trop longs")
	if p.extra_limb:
		t.append("membre surnuméraire")
		score += 0.8
	if p.missing_limb:
		t.append("membre arraché")
		score += 0.5
	match p.head_count:
		0:
			t.append("sans tête")
			score += 1.2
		2:
			t.append("bicéphale")
			score += 1.0
		3:
			t.append("tricéphale")
			score += 2.0
	if p.head_count > 0:
		t.append(PMGeneTable.HEAD_NAMES[p.head_shape])
		if p.neck_len > 0.6 * p.scale:
			t.append("cou démesuré")
			score += 0.4
	match p.eye_count:
		0:
			t.append("aveugle")
			score += 0.8
		1:
			t.append("cyclope")
			score += 0.4
		_:
			t.append("%d %s" % [p.eye_count, PMGeneTable.EYE_NAMES[p.eye_place]])
			if p.eye_count >= 6:
				score += 0.6 if p.eye_count < 9 else 1.2
	if p.eye_place >= PMGeneTable.Eyes.SCATTERED:
		score += 0.5
	if p.body_mouths > 0:
		t.append("%d bouche(s) sur le corps" % p.body_mouths)
		score += 0.5 * float(p.body_mouths)
	if p.horns > 0:
		t.append("%d corne(s)" % p.horns)
	if p.spikes > 0.0:
		t.append("épines")
	if p.growths > 0:
		t.append("%d excroissance(s)" % p.growths)
	if p.tentacles > 0:
		t.append("%d tentacules" % p.tentacles)
		score += 0.4
	t.append(PMGeneTable.SKIN_NAMES[p.skin_type])
	if p.translucency > 0.3:
		t.append("translucide")
	if p.blood > 0.5:
		t.append("ensanglanté")
	if p.rags:
		t.append("en haillons")
	t.append(PMGeneTable.GAIT_NAMES[p.gait])
	if p.jerk > 0.6:
		t.append("saccadé")
	if p.tremor > 0.5:
		t.append("tremblant")
	t.append(PMGeneTable.IDLE_NAMES[p.idle_style])
	t.append(PMGeneTable.LIGHT_NAMES[p.light_response])
	t.append(_mood(p))
	if p.mimicry > 0.0:
		t.append("imitateur")
	if p.scale > 1.8 or p.scale < 0.65:
		score += 0.6
	score += 0.35 * float(p.combos.size())
	p.traits = t
	p.rarity_score = score
	p.rarity = 0
	for limit: float in TIER_LIMITS:
		if score >= limit:
			p.rarity += 1


static func _mood(p: PMPhenotype) -> String:
	if p.aggression > 0.7:
		return "chasseur"
	if p.timidity > 0.7:
		return "craintif"
	if p.curiosity > 0.7:
		return "curieux"
	if p.territorial > 0.7:
		return "territorial"
	if p.noise_attraction > 0.75:
		return "attiré par le bruit"
	return "apathique"
