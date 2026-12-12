class_name PMSocial
extends RefCounted
## Relation d'un monstre envers un autre, déterministe (ne dépend que des deux phénotypes).

enum Rel { IGNORE, FOLLOW, PACK, FIGHT, FLEE, MIMIC, RIDE, DANCE, HUNT, SHY }

const NAMES: PackedStringArray = ["l'ignore", "le suit", "fait meute avec lui", "se bat avec lui",
		"le fuit", "l'imite", "monte sur son dos", "danse avec lui", "le chasse", "en a peur (colosse peureux)"]


static func relation(a: PMPhenotype, b: PMPhenotype) -> int:
	var sa: float = a.body_size()
	var sb: float = b.body_size()
	if a.has_fx(&"rider") and b.has_fx(&"carrier") and sa < sb * 0.7:
		return Rel.RIDE
	if a.has_fx(&"shy_giant") and sb < sa:
		return Rel.SHY
	if a.mimicry > 0.3:
		return Rel.MIMIC
	if b.aggression > 0.6 and sb > sa * 1.1 and a.timidity > 0.5:
		return Rel.FLEE
	if a.aggression > 0.6 and sb < sa * 0.8:
		return Rel.HUNT
	if (a.aggression > 0.55 and b.aggression > 0.55) or (a.territorial > 0.7 and b.territorial > 0.5):
		return Rel.FIGHT
	if a.sociability > 0.6 and b.sociability > 0.6:
		if a.plan == b.plan:
			return Rel.PACK
		if a.jerk > 0.4 or b.jerk > 0.4:
			return Rel.DANCE
		return Rel.FOLLOW
	if a.sociability > 0.5:
		return Rel.FOLLOW
	return Rel.IGNORE


static func describe(a: PMPhenotype, b: PMPhenotype) -> String:
	return NAMES[relation(a, b)]
