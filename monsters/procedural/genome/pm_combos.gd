class_name PMCombos
extends RefCounted
## Combos émergents : quand plusieurs traits se rencontrent, un comportement spécial apparaît.
## Ajouter un combo = 1 entrée dans _rules() : id, titre, test(p) -> bool, effets, retouche facultative.
## Les effets (clé -> valeur) sont lus par l'animateur, la voix, le cerveau et la visionneuse :
##   step_shake (secousse caméra par pas), stop_motion (images/s), heads_dispute, chorus, swarm (nb),
##   light_panic, statue, moth, ceiling, ventriloquist, giggle, limp, neck_stretch, melt, lantern,
##   stilts, carrier, rider, frenzy, anim_speed, shy_giant, sniffer, spores, tentacle_grab,
##   creak, gurgle, stare, doll, whisper_choir.

const P := PMGeneTable.Plan
const L := PMGeneTable.Light
const S := PMGeneTable.SkinKind
const G := PMGeneTable.Gait


static func _rules() -> Array[Dictionary]:
	return [
		{id = &"argus", title = "Argus photophobe",
			test = func(p: PMPhenotype) -> bool: return p.eye_count >= 6 and (p.light_response == L.FLEE or p.light_response == L.HIDE or p.timidity > 0.7),
			fx = {light_panic = 1.0}},
		{id = &"swarm", title = "Essaim",
			test = func(p: PMPhenotype) -> bool: return p.scale < 0.85 and p.sociability > 0.6 and p.plan != P.SERPENT,
			fx = {swarm = 5.0}},
		{id = &"colossus", title = "Colosse",
			test = func(p: PMPhenotype) -> bool: return p.has_legs() and p.leg_len > 1.5 and p.speed < 1.5,
			fx = {step_shake = 1.0},
			tweak = func(p: PMPhenotype) -> void: p.speed *= 0.75},
		{id = &"hydra", title = "Hydre querelleuse",
			test = func(p: PMPhenotype) -> bool: return p.head_count >= 2 and p.aggression > 0.45,
			fx = {heads_dispute = 1.0}},
		{id = &"choir", title = "Chorale",
			test = func(p: PMPhenotype) -> bool: return p.head_count + p.body_mouths >= 3,
			fx = {chorus = 1.0}},
		{id = &"puppet", title = "Pantin",
			test = func(p: PMPhenotype) -> bool: return p.jerk > 0.55 and (p.knee_inverted or p.tremor > 0.4),
			fx = {stop_motion = 9.0}},
		{id = &"statue", title = "Statue",
			test = func(p: PMPhenotype) -> bool: return p.light_response == L.FREEZE and p.aggression > 0.5,
			fx = {statue = 1.0}},
		{id = &"moth", title = "Papillon de nuit",
			test = func(p: PMPhenotype) -> bool: return p.light_response == L.MOTH and (p.eye_count >= 3 or p.plan == P.FLOATER),
			fx = {moth = 1.0}},
		{id = &"ceiling", title = "Plafonnier",
			test = func(p: PMPhenotype) -> bool: return (p.plan == P.ARACHNID or p.plan == P.HEXAPOD) and p.timidity > 0.55,
			fx = {ceiling = 1.0}},
		{id = &"ventriloquist", title = "Ventriloque",
			test = func(p: PMPhenotype) -> bool: return p.body_mouths >= 1 and (p.mimicry > 0.0 or p.whisper > 0.6),
			fx = {ventriloquist = 1.0}},
		{id = &"giggler", title = "Rieur",
			test = func(p: PMPhenotype) -> bool: return p.pitch_hz > 170.0 and p.aggression < 0.45,
			fx = {giggle = 1.0}},
		{id = &"limper", title = "Bancal",
			test = func(p: PMPhenotype) -> bool: return p.has_legs() and (p.missing_limb or p.asym > 0.75),
			fx = {limp = 1.0}},
		{id = &"periscope", title = "Cou-périscope",
			test = func(p: PMPhenotype) -> bool: return p.head_count >= 1 and p.neck_len > 0.55 * p.scale and p.curiosity > 0.5,
			fx = {neck_stretch = 0.45}},
		{id = &"melting", title = "Cire fondante",
			test = func(p: PMPhenotype) -> bool: return p.skin_type == S.WAX and p.translucency > 0.0,
			fx = {melt = 1.0, anim_speed = 0.7}},
		{id = &"lantern", title = "Lanterne vivante",
			test = func(p: PMPhenotype) -> bool: return p.translucency > 0.45 and p.eye_glow > 1.6,
			fx = {lantern = 1.0}},
		{id = &"stilts", title = "Funambule",
			test = func(p: PMPhenotype) -> bool: return p.has_legs() and p.leg_len > 1.3 and p.girth < 0.14 * p.scale,
			fx = {stilts = 1.0}},
		{id = &"carrier", title = "Porte-faix",
			test = func(p: PMPhenotype) -> bool: return p.body_size() > 1.5 and p.leg_pairs >= 2 and p.sociability > 0.4,
			fx = {carrier = 1.0}},
		{id = &"rider", title = "Passager",
			test = func(p: PMPhenotype) -> bool: return p.scale < 0.9 and p.sociability > 0.5 and p.plan != P.FLOATER,
			fx = {rider = 1.0}},
		{id = &"frenzy", title = "Frénétique",
			test = func(p: PMPhenotype) -> bool: return p.aggression > 0.75 and p.jerk > 0.4 and p.speed > 1.4,
			fx = {frenzy = 1.0, anim_speed = 1.5}},
		{id = &"shy_giant", title = "Colosse peureux",
			test = func(p: PMPhenotype) -> bool: return p.body_size() > 1.6 and p.timidity > 0.7,
			fx = {shy_giant = 1.0}},
		{id = &"sniffer", title = "Renifleur aveugle",
			test = func(p: PMPhenotype) -> bool: return p.eye_count == 0,
			fx = {sniffer = 1.0}},
		{id = &"spores", title = "Sporulant",
			test = func(p: PMPhenotype) -> bool: return p.skin_type == S.MOLD and p.growths >= 2,
			fx = {spores = 1.0}},
		{id = &"grabber", title = "Agrippeur",
			test = func(p: PMPhenotype) -> bool: return p.tentacles >= 3 and p.aggression > 0.5,
			fx = {tentacle_grab = 1.0}},
		{id = &"walking_tree", title = "Arbre qui marche",
			test = func(p: PMPhenotype) -> bool: return p.skin_type == S.BARK and p.scale > 1.1,
			fx = {creak = 1.0, anim_speed = 0.8}},
		{id = &"drowned", title = "Remonté du fond",
			test = func(p: PMPhenotype) -> bool: return p.skin_type == S.DROWNED and p.wetness > 0.5,
			fx = {gurgle = 1.0}},
		{id = &"cyclops", title = "Cyclope fixe",
			test = func(p: PMPhenotype) -> bool: return p.eye_count == 1 and p.curiosity > 0.4,
			fx = {stare = 1.0},
			tweak = func(p: PMPhenotype) -> void: p.eye_size *= 2.2},
		{id = &"doll", title = "Poupée",
			test = func(p: PMPhenotype) -> bool: return p.skin_type == S.PLASTIC and p.plan == P.BIPED,
			fx = {doll = 1.0, stop_motion = 12.0, giggle = 1.0},
			tweak = func(p: PMPhenotype) -> void: p.idle_style = PMGeneTable.Idle.TILT},
		{id = &"whisper_choir", title = "Murmure des bouches",
			test = func(p: PMPhenotype) -> bool: return p.body_mouths >= 2 and p.whisper > 0.4,
			fx = {whisper_choir = 1.0}},
		{id = &"galloper", title = "Charge au galop",
			test = func(p: PMPhenotype) -> bool: return p.gait == G.GALLOP and p.aggression > 0.55,
			fx = {anim_speed = 1.3}},
	]


## forced : combos signature de l'archétype (ids), actifs même si leur test échoue.
static func apply(p: PMPhenotype, forced: PackedStringArray = PackedStringArray()) -> void:
	for rule: Dictionary in _rules():
		var test: Callable = rule.test
		if not forced.has(str(rule.id)) and not bool(test.call(p)):
			continue
		p.combos.append(rule.id)
		p.combo_titles.append(String(rule.title))
		var fx: Dictionary = rule.fx
		for key: Variant in fx:
			p.effects[StringName(str(key))] = fx[key]
		if rule.has("tweak"):
			var tweak: Callable = rule.tweak
			tweak.call(p)


static func all_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for rule: Dictionary in _rules():
		out.append(rule.id)
	return out
