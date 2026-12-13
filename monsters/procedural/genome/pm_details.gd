class_name PMDetails
extends RefCounted
## Budget de détails (PLAN.md §3.4) : 1 détail signature + au plus BUDGET.max_secondary
## secondaires parmi ceux que l'archétype permet ; tout autre détail du phénotype est remis à 0.
## Appliqué après PMCoherence, avant les combos. Génome sans archétype : rien ne change.
## Résultat : p.signature_detail et p.details (lus par la phase 4 pour choisir les pièces).

const BUDGET: PMDetailBudget = preload("res://monsters/procedural/tuning/pm_detail_budget.tres")
const E := PMGeneTable.Eyes

## Détails portés par le phénotype (gènes mis à 0 quand ils sont hors budget).
const PHENOTYPE_DETAILS: PackedStringArray = ["horns", "spikes", "growths", "tentacles", "body_mouths",
		"eyes", "rags", "extra_limb", "tail", "extra_heads"]
## Détails « pièce seule » : pas de gène, construits par les pièces de la phase 4 (PMPartRegistry).
const PART_ONLY: PackedStringArray = ["jaw_teeth", "long_fingers", "ball_joints"]


static func is_known(detail: StringName) -> bool:
	return PHENOTYPE_DETAILS.has(String(detail)) or PART_ONLY.has(String(detail))


static func apply(p: PMPhenotype, arch: PMArchetype) -> void:
	if arch == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_details:%d" % p.genome.seed_id)
	var kept: Array[StringName] = []
	if not arch.signature_parts.is_empty():
		var sig := StringName(arch.signature_parts[rng.randi_range(0, arch.signature_parts.size() - 1)])
		p.signature_detail = sig
		kept.append(sig)
		_force(p, sig)
	var order: PackedStringArray = _shuffled(arch.secondary_parts, rng)
	var taken: int = 0
	for entry: String in order:
		if taken >= BUDGET.max_secondary:
			break
		var d := StringName(entry)
		if kept.has(d):
			continue
		var chance: float = rng.randf()  # tiré à chaque fois : flux stable
		var take: bool = has_detail(p, d) if PHENOTYPE_DETAILS.has(entry) else chance < BUDGET.part_only_chance
		if take:
			kept.append(d)
			taken += 1
	for entry: String in PHENOTYPE_DETAILS:
		if not kept.has(StringName(entry)):
			_clear(p, StringName(entry))
	p.details = kept


## Le phénotype montre-t-il ce détail ? (pièce seule : présente si elle est dans p.details)
static func has_detail(p: PMPhenotype, d: StringName) -> bool:
	match d:
		&"horns":
			return p.horns > 0
		&"spikes":
			return p.spikes > 0.0
		&"growths":
			return p.growths > 0
		&"tentacles":
			return p.tentacles > 0
		&"body_mouths":
			return p.body_mouths > 0 and p.head_count > 0  # sans tête, la bouche est structurelle
		&"eyes":
			return p.eye_count >= BUDGET.many_eyes_from or p.eye_place == E.CLUSTER \
					or p.eye_place == E.SCATTERED or p.eye_place == E.STALKS
		&"rags":
			return p.rags
		&"extra_limb":
			return p.extra_limb
		&"tail":
			return p.tail_len > 0.0
		&"extra_heads":
			return p.head_count >= 2
	return p.details.has(d)


## Nombre de détails du phénotype présents (tests : budget respecté).
static func count_present(p: PMPhenotype) -> int:
	var n: int = 0
	for entry: String in PHENOTYPE_DETAILS:
		if has_detail(p, StringName(entry)):
			n += 1
	return n


static func _min(d: StringName) -> float:
	return float(BUDGET.signature_minimum.get(d, 1.0))


## Impose le détail signature s'il n'est pas sorti du tirage.
static func _force(p: PMPhenotype, d: StringName) -> void:
	if has_detail(p, d):
		return
	match d:
		&"horns":
			p.horns = int(_min(d))
		&"spikes":
			p.spikes = _min(d)
		&"growths":
			p.growths = int(_min(d))
		&"tentacles":
			p.tentacles = int(_min(d))
		&"body_mouths":
			p.body_mouths = maxi(p.body_mouths, int(_min(d)))
		&"eyes":
			p.eye_count = maxi(p.eye_count, int(_min(d)))
			p.eye_size *= BUDGET.many_eyes_size_factor
		&"rags":
			p.rags = true
		&"extra_limb":
			p.extra_limb = true
		&"tail":
			p.tail_len = _min(d) * p.scale
		&"extra_heads":
			p.head_count = int(_min(d))
			p.neck_len = maxf(p.neck_len, BUDGET.hydra_neck_min * p.scale)


## Remet à 0 un détail hors budget.
static func _clear(p: PMPhenotype, d: StringName) -> void:
	match d:
		&"horns":
			p.horns = 0
		&"spikes":
			p.spikes = 0.0
		&"growths":
			p.growths = 0
		&"tentacles":
			p.tentacles = 0
		&"body_mouths":
			p.body_mouths = 0 if p.head_count > 0 else mini(p.body_mouths, 1)
		&"eyes":
			p.eye_count = mini(p.eye_count, BUDGET.plain_eye_count)
			if p.eye_place != E.BODY:
				p.eye_place = E.NORMAL
		&"rags":
			p.rags = false
		&"extra_limb":
			p.extra_limb = false
		&"tail":
			p.tail_len = 0.0
		&"extra_heads":
			p.head_count = mini(p.head_count, 1)


## Mélange de Fisher-Yates sur le générateur seedé (jamais Array.shuffle, qui est global).
## Renvoie une copie : les tableaux « Packed » se passent par valeur.
static func _shuffled(src: PackedStringArray, rng: RandomNumberGenerator) -> PackedStringArray:
	var arr: PackedStringArray = src.duplicate()
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
	return arr
