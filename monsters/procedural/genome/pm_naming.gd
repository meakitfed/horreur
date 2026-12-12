class_name PMNaming
extends RefCounted
## Nom généré : un nom propre (syllabes tirées de la graine) + un titre selon le corps et le trait
## le plus marquant, ou le premier combo. Ex. « Vorhul, le Rampant aux six yeux ».

const START: PackedStringArray = ["Vor", "Gru", "Ma", "Shel", "Ul", "Kra", "No", "Bra", "Esk", "Ta",
		"Mor", "Gl", "Ve", "Sko", "Hu", "Dre", "Ozz", "Pli", "Rha", "Zu"]
const MID: PackedStringArray = ["", "", "ra", "mu", "le", "go", "ta", "ni", "sse", "ru", "ba"]
const END: PackedStringArray = ["hul", "mel", "x", "ch", "gne", "rk", "tte", "lom", "sk", "uh", "ine",
		"ard", "eb", "oth"]
## Nom de corps (masculin / féminin) par plan.
const BODY: Array = [
	["le Marcheur", "la Marcheuse"], ["la Bête", "la Bête"], ["l'Arpenteur", "l'Arpenteuse"],
	["le Tisseur", "la Tisseuse"], ["le Rampant", "la Rampante"], ["le Serpent", "la Vouivre"],
	["le Mille-Pattes", "la Scolopendre"], ["le Pendu", "la Suspendue"], ["la Grappe", "la Colonie"],
	["le Trépied", "la Trépiède"],
]
const NUMBERS: PackedStringArray = ["zéro", "un", "deux", "trois", "quatre", "cinq", "six", "sept",
		"huit", "neuf", "dix", "onze", "douze", "treize", "quatorze", "quinze", "seize"]


static func name_monster(p: PMPhenotype) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_name:%d" % p.genome.seed_id)
	var n: String = START[rng.randi_range(0, START.size() - 1)]
	n += MID[rng.randi_range(0, MID.size() - 1)]
	n += END[rng.randi_range(0, END.size() - 1)]
	p.name = n
	var fem: int = rng.randi_range(0, 1)
	var body: String = str(BODY[p.plan][fem])
	var suffix: String = _suffix(p, fem == 1)
	p.title = body + (" " + suffix if not suffix.is_empty() else "")


static func _suffix(p: PMPhenotype, fem: bool) -> String:
	if not p.combo_titles.is_empty():
		return "(" + p.combo_titles[0] + ")"
	if p.head_count == 0:
		return "sans tête"
	if p.head_count >= 2:
		return "aux %s têtes" % NUMBERS[p.head_count]
	if p.eye_count == 0:
		return "aveugle"
	if p.eye_count >= 3:
		return "aux %s yeux" % NUMBERS[mini(p.eye_count, 16)]
	if p.body_mouths > 0:
		return "aux bouches"
	if p.tentacles > 0:
		return "à tentacules"
	match p.skin_type:
		PMGeneTable.SkinKind.RAW:
			return "écorchée" if fem else "écorché"
		PMGeneTable.SkinKind.WAX:
			return "de cire"
		PMGeneTable.SkinKind.ASH:
			return "de cendre"
		PMGeneTable.SkinKind.DROWNED:
			return "noyée" if fem else "noyé"
		PMGeneTable.SkinKind.BARK:
			return "d'écorce"
	if p.aggression > 0.7:
		return "affamée" if fem else "affamé"
	return "qui attend"
