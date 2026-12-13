class_name PMPartRegistry
extends RefCounted
## Registre des pièces de détail (phase 4) et choix pour un monstre.
## Ajouter une pièce = parts/pm_part_<nom>.gd (extends PMPart) + 1 ligne dans LIST.
## Choix : une pièce est construite si le corps s'y prête (fits) et si elle est structurelle ou que
## son détail est dans le budget du phénotype (PMDetails.has_detail : signature + ≤ 2 secondaires).
## Groupes exclusifs (épines OU plaques) : tirage pondéré sur un flux à part par groupe.
## Chaque pièce a son propre flux aléatoire (« pm_part:<id>:<graine> ») : l'ordre ne change rien.

const LIST: Array[GDScript] = [
	preload("res://monsters/procedural/parts/pm_part_jaw_teeth.gd"),
	preload("res://monsters/procedural/parts/pm_part_hand.gd"),
	preload("res://monsters/procedural/parts/pm_part_foot.gd"),
	preload("res://monsters/procedural/parts/pm_part_horns.gd"),
	preload("res://monsters/procedural/parts/pm_part_spines.gd"),
	preload("res://monsters/procedural/parts/pm_part_plates.gd"),
	preload("res://monsters/procedural/parts/pm_part_eye_stalk.gd"),
	preload("res://monsters/procedural/parts/pm_part_rags.gd"),
	preload("res://monsters/procedural/parts/pm_part_ball_joints.gd"),
]


## Une instance de chaque pièce, dans l'ordre de LIST.
static func make_all() -> Array[PMPart]:
	var out: Array[PMPart] = []
	for s: GDScript in LIST:
		out.append(s.new() as PMPart)
	return out


static func get_by_id(part_id: StringName) -> PMPart:
	for part: PMPart in make_all():
		if part.id() == part_id:
			return part
	return null


## Détails (PMDetails) incarnés par au moins une pièce.
static func details() -> PackedStringArray:
	var out := PackedStringArray()
	for part: PMPart in make_all():
		var d: String = String(part.detail())
		if d != "" and not out.has(d):
			out.append(d)
	return out


## La pièce est-elle demandée (avant le tirage des groupes) ?
static func wanted(part: PMPart, pl: PMBodyPlanner) -> bool:
	if not part.fits(pl):
		return false
	if part.structural() or part.detail() == &"":
		return true
	return PMDetails.has_detail(pl.p, part.detail())


## Pièces construites pour ce planificateur, dans l'ordre de LIST.
static func choose(pl: PMBodyPlanner) -> Array[PMPart]:
	var cands: Array[PMPart] = []
	var groups: Dictionary[StringName, Array] = {}
	for part: PMPart in make_all():
		if not wanted(part, pl):
			continue
		cands.append(part)
		var g: StringName = part.group()
		if g != &"":
			if not groups.has(g):
				groups[g] = []
			groups[g].append(part)
	var out: Array[PMPart] = []
	var kept: Dictionary[StringName, StringName] = {}
	for g: StringName in groups:
		kept[g] = _pick_in_group(groups[g], g, pl)
	for part: PMPart in cands:
		var g2: StringName = part.group()
		if g2 == &"" or kept.get(g2, &"") == part.id():
			out.append(part)
	return out


static func _pick_in_group(members: Array, g: StringName, pl: PMBodyPlanner) -> StringName:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_part_group:%s:%d" % [g, pl.p.genome.seed_id])
	var total: float = 0.0
	for m: Variant in members:
		total += maxf((m as PMPart).group_weight(pl), 0.0)
	var t: float = rng.randf() * total
	var acc: float = 0.0
	for m: Variant in members:
		var part: PMPart = m as PMPart
		acc += maxf(part.group_weight(pl), 0.0)
		if t < acc:
			return part.id()
	return (members[members.size() - 1] as PMPart).id()


## Contexte d'une pièce : flux aléatoire propre, signature / détail retenu, facteur d'échelle.
static func make_ctx(part: PMPart, pl: PMBodyPlanner) -> PMPart.Ctx:
	var ctx := PMPart.Ctx.new()
	ctx.rng = RandomNumberGenerator.new()
	ctx.rng.seed = hash("pm_part:%s:%d" % [part.id(), pl.p.genome.seed_id])
	var d: StringName = part.detail()
	ctx.signature = d != &"" and pl.p.signature_detail == d
	ctx.present = d != &"" and (ctx.signature or pl.p.details.has(d))
	if ctx.signature:
		ctx.scale = PMPart.TUNING.signature_scale
	elif ctx.present:
		ctx.scale = PMPart.TUNING.secondary_scale
	return ctx


## Construit une pièce et note ses primitives dans spec.parts.
static func build_one(part: PMPart, pl: PMBodyPlanner) -> void:
	var start: int = pl.spec.prims.size()
	part.build(pl, make_ctx(part, pl))
	pl.spec.parts[part.id()] = Vector2i(start, pl.spec.prims.size())


## Toutes les pièces choisies (appelé par PMBodyPlanner après les ajouts).
static func build_all(pl: PMBodyPlanner) -> void:
	for part: PMPart in choose(pl):
		build_one(part, pl)
