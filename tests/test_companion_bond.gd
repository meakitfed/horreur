extends TestCase
## Relation du chien (docs/compagnons/chien/SPEC.md) : REL-1..6, MAI-1..5, CMP-3, CMP-4, ORD-7.
## Les rythmes attendus sont démontrés par simulation, avec les vraies données du chien.

const A: int = 1
const B: int = 2
const MINUTE: float = 60.0
const STEP: float = 0.5
const ORDERS: Array[StringName] = [
	&"come", &"follow", &"stay", &"sit", &"down", &"stand", &"paw", &"play_dead", &"go_there", &"search",
	&"fetch", &"drop", &"guard", &"attack", &"bark", &"quiet", &"sneak", &"go_to_player", &"go_away", &"stop",
]
const CARES: Array[StringName] = [
	&"pet", &"belly_rub", &"feed", &"feed_ground", &"treat", &"heal", &"play", &"praise", &"scold", &"sweet",
	&"calm", &"presence", &"crouch_near", &"order_done", &"protected", &"hit", &"chased", &"food_stolen",
	&"abandoned", &"forced_pet",
]


## Une partie simulée : les scénarios avancent le temps par pas de STEP.
class Sim extends RefCounted:
	var book: BondBook
	var masters: MasterTracker
	var time: float = 0.0
	var changes: Array[int] = []
	var available: PackedInt32Array = [A, B]

	func _init(def: CompanionDef) -> void:
		book = BondBook.new(def)
		masters = MasterTracker.new(def)
		masters.changed.connect(func(_old: int, new: int) -> void: changes.append(new))

	func step(near: Dictionary) -> void:
		book.tick(STEP, near)
		masters.tick(STEP, book, available)
		time += STEP

	func wait(seconds: float, near: Dictionary = {}) -> void:
		for i: int in roundi(seconds / STEP):
			step(near)

	## Joueur attentif : reste à côté, une caresse par minute, nourrit à la 1re et à la 5e minute
	## (food faux : jamais).
	func attentive(peer: int, seconds: float, near: Dictionary, until: Callable = Callable(), food: bool = true) -> float:
		for i: int in roundi(seconds / STEP):
			var t: float = i * STEP
			if fmod(t, MINUTE) == 0.0:
				book.apply(peer, &"feed" if food and (t == MINUTE or t == 5.0 * MINUTE) else &"pet")
			step(near)
			if until.is_valid() and until.call():
				return t
		return INF


var _def: CompanionDef


func run(_tree: SceneTree) -> void:
	_def = CompanionRegistry.find(&"dog")
	check(_def != null, "le chien est au registre")
	if _def == null:
		return
	_data()
	_repetition()
	_attentive()
	_hammering()
	_violence()
	_forgetting()
	_takeover(false)
	_takeover(true)
	_no_ping_pong()
	_neglect()
	_mourning()
	_needs_and_personality()
	_obedience()


func _data() -> void:
	for id: StringName in CARES:
		check(_def.care(id) != null, "TEC-2 : soin manquant %s" % id)
	for id: StringName in ORDERS:
		check(_def.order_rule(id) != null, "TEC-2 : règle d'ordre manquante %s" % id)
	for rule: OrderRule in _def.order_rules:
		check(_def.level_index(rule.min_level) >= 0, "palier inconnu dans l'ordre %s" % rule.order)
		for key: StringName in [&"pose", &"clip"]:
			if rule.params.has(key):
				check(_def.tuning.clips.has(rule.params[key]), "animation inconnue dans l'ordre %s" % rule.order)
	check(_def.levels.size() == 5, "REL-4 : cinq paliers")
	for i: int in range(1, _def.levels.size()):
		var low: BondLevel = _def.levels[i - 1]
		var high: BondLevel = _def.levels[i]
		check(high.min_affection > low.min_affection and high.min_trust >= low.min_trust
				and high.min_familiarity >= low.min_familiarity, "REL-4 : seuils croissants (%s)" % high.id)
		check(high.bark_chance < low.bark_chance and high.obedience >= low.obedience,
				"REL-4 : %s aboie moins et écoute mieux que %s" % [high.id, low.id])
	for event: CareEvent in _def.cares:
		for need: StringName in event.needs:
			check(_def.needs.any(func(n: NeedDef) -> bool: return n.id == need), "besoin inconnu dans %s" % event.id)
	var book := BondBook.new(_def)
	check(book.apply(A, &"rien") == null, "soin inconnu : null")
	check(book.level(A).id == &"inconnu", "un nouveau joueur est inconnu")


## REL-3 : gain décroissant, qui revient avec le temps.
func _repetition() -> void:
	var book := BondBook.new(_def)
	var gains: Array[float] = []
	for i: int in 3:
		var before: float = book.state(A).affection
		book.apply(A, &"pet")
		gains.append(book.state(A).affection - before)
	check(gains[1] < gains[0] and gains[2] < gains[1], "REL-3 : chaque répétition rapporte moins")
	for i: int in 600:
		book.tick(1.0, {})
	var later: float = book.state(A).affection
	book.apply(A, &"pet")
	check(is_equal_approx(book.state(A).affection - later, gains[0]), "REL-3 : le rendement revient")
	check(is_equal_approx(book.state(B).affection, 0.0), "REL-1 : relation propre à chaque joueur")


## Trois façons de l'apprivoiser : bons gestes, caresses sans nourriture, simple habituation.
func _attentive() -> void:
	_tame("bons gestes", 2.0, 3.0, 3.0, 4.0, func(sim: Sim, until: Callable) -> float:
		return sim.attentive(A, 30.0 * MINUTE, {A: 2.5}, until))
	_tame("sans nourriture", 2.5, 4.5, 3.5, 5.5, func(sim: Sim, until: Callable) -> float:
		return sim.attentive(A, 30.0 * MINUTE, {A: 2.5}, until, false))
	_tame("habituation", 4.5, 6.0, 5.0, 6.1, func(sim: Sim, until: Callable) -> float:
		for i: int in roundi(30.0 * MINUTE / STEP):
			sim.step({A: 5.0})
			if until.call():
				return sim.time
		return INF)


## Durées attendues en minutes : ami entre friend_min et friend_max, maître entre master_min et master_max.
func _tame(what: String, friend_min: float, friend_max: float, master_min: float, master_max: float, play: Callable) -> void:
	var sim := Sim.new(_def)
	var times: Dictionary[StringName, float] = {}
	play.call(sim, func() -> bool:
		if not times.has(sim.book.level(A).id):
			times[sim.book.level(A).id] = sim.time / MINUTE
		return sim.masters.master == A)
	var known: float = times.get(&"connu", INF)
	var friend: float = times.get(&"ami", INF)
	var master: float = sim.time / MINUTE
	print("    %s : connu %.1f min, ami %.1f, maître %.1f" % [what, known, friend, master])
	check(known < friend * 0.5, "%s : il se détend vite (%.1f)" % [what, known])
	check(friend >= friend_min and friend <= friend_max, "REL : %s, ami à %.1f min" % [what, friend])
	check(sim.masters.master == A and master >= master_min and master <= master_max,
			"MAI-1 : %s, maître à %.1f min" % [what, master])


## REL-3 : marteler les caresses ne remplace pas le temps passé ensemble.
func _hammering() -> void:
	var sim := Sim.new(_def)
	for i: int in 60:
		sim.book.apply(A, &"pet")
		sim.wait(1.0, {A: 1.0})
	check(sim.book.level_index(A) <= _def.level_index(&"connu"),
			"REL-3 : 60 caresses en une minute ne dépassent pas « connu » (%s)" % sim.book.level(A).id)


## REL-6.
func _violence() -> void:
	var hit: CareEvent = _def.care(&"hit")
	var pet: CareEvent = _def.care(&"pet")
	check(-hit.affection > 10.0 * pet.affection and -hit.trust > 10.0 * pet.trust, "REL-6 : un coup > dix caresses")
	var sim := Sim.new(_def)
	sim.attentive(A, 4.0 * MINUTE, {A: 2.5})
	check(sim.book.level(A).id == &"ami", "REL-6 : ami avant le coup")
	var before: float = sim.book.state(A).affection
	sim.book.apply(A, &"hit")
	check(sim.book.level_index(A) < _def.level_index(&"ami"), "REL-6 : un coup fait perdre l'amitié")
	check(sim.book.level_index(A) > _def.level_index(&"hostile"), "REL-6 : un ami qui frappe n'est pas haï")
	var back: float = sim.attentive(A, 30.0 * MINUTE, {A: 2.5},
			func() -> bool: return sim.book.state(A).affection >= before)
	print("    coup rattrapé en %.1f min" % (back / MINUTE))
	check(back >= 2.0 * MINUTE, "REL-6 : un coup annule plusieurs minutes (%.1f)" % (back / MINUTE))
	var stranger := BondBook.new(_def)
	stranger.apply(A, &"hit")
	check(stranger.level(A).id == &"hostile", "REL-4 : un inconnu qui frappe est hostile")


## REL-5.
func _forgetting() -> void:
	var sim := Sim.new(_def)
	sim.attentive(A, 12.0 * MINUTE, {A: 2.5})
	var s: BondState = sim.book.state(A)
	var affection: float = s.affection
	var familiarity: float = s.familiarity
	sim.wait(5.0 * MINUTE)
	check(s.affection < affection and s.affection > affection * 0.6, "REL-5 : oubli lent")
	sim.wait(120.0 * MINUTE)
	check(s.floor > 0.0 and absf(s.affection - s.floor) < 1.0, "REL-5 : l'affection s'arrête au plancher")
	check(s.familiarity > familiarity * 0.55, "REL-5 : la familiarité baisse à peine")


## MAI-3 : B prend la relève en 4 à 15 minutes, que A soit loin ou présent sans s'occuper du chien.
func _takeover(master_near: bool) -> void:
	var sim := Sim.new(_def)
	sim.attentive(A, 6.0 * MINUTE, {A: 2.5})
	check(sim.masters.master == A, "MAI-3 : A est maître au départ")
	var near: Dictionary = {B: 2.5}
	if master_near:
		near[A] = 10.0
	var taken: float = sim.attentive(B, 40.0 * MINUTE, near, func() -> bool: return sim.masters.master == B)
	print("    relève (ancien maître %s) en %.1f min" % ["près" if master_near else "loin", taken / MINUTE])
	check(taken >= 4.0 * MINUTE and taken <= 15.0 * MINUTE,
			"MAI-3 : relève en 4 à 15 min (%.1f, maître près : %s)" % [taken / MINUTE, master_near])
	sim.attentive(B, 10.0 * MINUTE, near)
	check(sim.changes[-1] == B and sim.changes.count(A) == 1, "MAI-3 : la relève tient")


## MAI-3 : deux joueurs équivalents, chacun son tour.
func _no_ping_pong() -> void:
	var sim := Sim.new(_def)
	for turn: int in 30:
		var peer: int = A if turn % 2 == 0 else B
		sim.book.apply(peer, &"feed" if turn % 8 < 2 else &"play")
		for i: int in 4:
			sim.book.apply(peer, &"pet")
			sim.wait(30.0, {A: 2.5, B: 2.5})
	check(sim.changes.size() == 1, "MAI-3 : pas de va-et-vient (%s)" % str(sim.changes))


## MAI-4.
func _neglect() -> void:
	var sim := Sim.new(_def)
	sim.attentive(A, 12.0 * MINUTE, {A: 2.5})
	var score: float = sim.book.score(A)
	sim.wait(5.0 * MINUTE)
	check(sim.book.score(A) < score and sim.masters.master == A, "MAI-4 : le score baisse, il reste maître un moment")
	sim.wait(55.0 * MINUTE)
	check(sim.masters.master == 0, "MAI-4 : un maître absent finit par ne plus l'être")


## MAI-5.
func _mourning() -> void:
	var sim := Sim.new(_def)
	sim.attentive(A, 12.0 * MINUTE, {A: 2.5, B: 5.0})
	sim.book.apply(B, &"feed")
	sim.book.apply(B, &"play")
	sim.available = [B]
	sim.wait(10.0, {B: 2.5})
	check(sim.masters.master == 0 and sim.masters.mourned == A, "MAI-5 : il pleure son maître")
	check(sim.masters.favourite(sim.book, sim.available) == B, "MAI-5 : le plus aimé des présents")
	sim.available = [A, B]
	sim.wait(1.0, {})
	check(sim.masters.master == A and sim.masters.mourned == 0, "MAI-5 : un maître revenu à temps est repris")
	sim.available = [B]
	sim.wait(_def.bond.mourning_time - 5.0, {B: 2.5})
	check(sim.masters.master == 0, "MAI-5 : personne pendant le deuil")
	for i: int in 3:
		sim.book.apply(B, &"pet")
		sim.wait(MINUTE, {B: 2.5})
	check(sim.book.level_index(B) >= _def.level_index(&"connu") and sim.masters.master == B, "MAI-5 : il se rapproche du plus aimé")


## CMP-3, CMP-4.
func _needs_and_personality() -> void:
	var needs := Needs.new(_def)
	var hunger: float = needs.get_need(&"hunger")
	needs.tick(5.0 * MINUTE, false)
	check(needs.get_need(&"hunger") > hunger, "CMP-3 : la faim monte")
	hunger = needs.get_need(&"hunger")
	needs.apply_care(_def.care(&"feed"))
	check(needs.get_need(&"hunger") < hunger, "CMP-3 : manger calme la faim")
	var energy: float = needs.get_need(&"energy")
	needs.tick(MINUTE, true)
	check(needs.get_need(&"energy") > energy, "CMP-3 : le repos rend l'énergie")
	needs.add(&"fear", 5.0)
	check(needs.get_need(&"fear") == 1.0, "CMP-3 : besoins bornés")
	check(Needs.new(_def).get_need(&"fear") < 1.0, "les données partagées ne gardent pas d'état")
	var rng := RandomNumberGenerator.new()
	var values: Array[float] = []
	for roll_seed: int in [7, 7, 8]:
		rng.seed = roll_seed
		var one := Personality.new()
		one.roll(_def, rng)
		values.append(one.get_trait(&"courage"))
		for item: TraitDef in _def.traits:
			var value: float = one.get_trait(item.id)
			check(value >= item.min and value <= item.max, "CMP-4 : %s dans sa plage" % item.id)
	check(values[0] == values[1] and values[0] != values[2], "CMP-4 : tirée de la graine")


## ORD-7.
func _obedience() -> void:
	var obedience := Obedience.new(_def)
	var calm := Needs.new(_def)
	calm.add(&"fear", -1.0)
	var average := Personality.new()
	var sit: OrderRule = _def.order_rule(&"sit")
	var known: int = _def.level_index(&"connu")
	var friend: int = _def.level_index(&"ami")
	var base: float = obedience.decide(sit, known, 30.0, false, false, 1.0, 3.0, calm, average)
	check(base > 0.1 and base < 0.7, "ORD-7 : un simple connu est écouté parfois (%.2f)" % base)
	check(obedience.decide(sit, friend, 50.0, true, false, 1.0, 3.0, calm, average) > 0.75, "ORD-7 : le maître est écouté")
	check(obedience.decide(_def.order_rule(&"attack"), known, 90.0, false, true, 1.0, 3.0, calm, average) == 0.0,
			"ORD-8 : pas d'attaque sous le palier requis")
	check(obedience.decide(sit, known, 30.0, false, true, 1.0, 3.0, calm, average) > base, "ORD-7 : appelé par son nom")
	check(obedience.decide(sit, known, 30.0, false, false, 1.0, 40.0, calm, average) < base, "ORD-7 : de loin")
	check(obedience.decide(sit, known, 30.0, false, false, 0.3, 3.0, calm, average) < base, "ORD-7 : mal compris")
	var scared := Needs.new(_def)
	scared.add(&"fear", 1.0)
	check(obedience.decide(sit, known, 30.0, false, false, 1.0, 3.0, scared, average) < base, "ORD-7 : apeuré")
	var hungry := Needs.new(_def)
	hungry.add(&"fear", -1.0)
	hungry.add(&"hunger", 1.0)
	check(obedience.decide(sit, known, 30.0, false, false, 1.0, 3.0, hungry, average) < base, "CMP-3 : affamé")
	obedience.note_asked(&"sit")
	check(obedience.annoyance == 0.0, "ORD-7 : le premier ordre n'agace pas")
	obedience.note_asked(&"sit")
	check(obedience.decide(sit, known, 30.0, false, false, 1.0, 3.0, calm, average) < base, "ORD-7 : répéter agace")
	obedience.tick(MINUTE)
	check(obedience.annoyance == 0.0, "ORD-7 : l'agacement passe")
	check(obedience.praised() == &"" and obedience.learned(&"sit") == 0.0, "ORD-7 : féliciter sans ordre réussi n'apprend rien")
	for i: int in 6:
		obedience.note_obeyed(&"sit")
		check(obedience.praised() == &"sit", "ORD-7 : la félicitation porte sur l'ordre réussi")
		check(obedience.praised() == &"", "ORD-7 : une seule fois")
	check(obedience.learned(&"sit") > 0.5 and obedience.learned(&"stay") == 0.0, "ORD-7 : apprentissage par ordre")
	check(obedience.decide(sit, known, 30.0, false, false, 1.0, 3.0, calm, average) > base, "ORD-7 : un ordre appris est mieux suivi")
	var acquired: float = obedience.learned(&"sit")
	obedience.note_obeyed(&"sit")
	obedience.scolded()
	check(obedience.learned(&"sit") < acquired, "ORD-7 : gronder après l'ordre le désapprend")
