class_name SpeechClauses
extends RefCounted
## Coupe une parole en propositions et dit, pour chacune, à qui elle s'adresse : au PNJ (nommé), à quelqu'un
## d'autre (« Inès attends-moi »), ou à personne (« Rex a mordu le monstre » raconte).

## Une proposition.
class Clause:
	## Texte normalisé et corrigé ; le même avec le nom du PNJ masqué par des « @ » de même longueur.
	var plain: String
	var masked: String
	var question: bool
	## Le PNJ y est interpellé.
	var called: bool
	## Le PNJ ou un joueur y est le sujet d'un récit.
	var story: bool
	## Un joueur y est interpellé.
	var person: bool
	## Remplace ce qui précède (« assis, non, couché »).
	var corrects: bool
	## Un mot corrigé ou inconnu : la reconnaissance a sans doute mal entendu.
	var garbled: bool
	## Rien d'autre n'est dit dans la parole.
	var alone: bool
	## Mot qui ressemble de loin au nom du PNJ (« Alex » pour Rex), à confirmer par un ordre net.
	## Noms de personnes cités, interpellées ou non : début -> fin.
	var people: Dictionary[int, int] = {}
	var weak := Vector2i(-1, -1)

	## Seulement le nom, avec ou sans mots jetés autour (« allez Rex »).
	var bare: bool

	## Le texte, noms de personnes en majuscules : ce que voient les person_patterns.
	func with_people() -> String:
		var out: String = plain
		for at: int in people:
			out = out.left(at) + out.substr(at, people[at] - at).to_upper() + out.substr(people[at])
		return out

	func only_name() -> bool:
		return bare and masked.contains("@")

## « Rex est », « Rex me suit », « le chien a » : on parle de lui.
const DOG_STORY := "^ (?:est|etait|sera|avait|aura|n|l a|les a|s|se|me(?! lache)|m|nous|veut|voulait|peut|dormait|sait|aime|va (?:bien|mal|mieux|mourir|pas|nous|se|me)|qui|et (?:moi|toi)|aussi|vient d[eu]?|dort (?:dans|sur|sous|devant|encore|pas|tout)|(?:\\w+ ){1,2}(?:depuis|tout le temps|souvent|jamais))(?: |$)"
## « Rex a faim », avec le verbe avoir (sans accent) ; « Rex à la niche » lui parle.
const DOG_HAS := "^ a (?:faim|soif|froid|peur|mal|pas|deja|rien|plus|l air|une?|des|du|le|la|les|disparu)(?: |$)"
const HAS := "(*UCP)(?<!\\w)a(?!\\w)"
## Ce qui, juste avant son nom, en fait le complément : « demande à Rex », « on emmène Rex ».
const DOG_OBJECT := "(?:^| )(?:a|de|d|avec|pour|que|qu|sur|sans|vers|voir|chez|ou|est|sont|c est|appelle|(?:on|je|il|elle) laisse|dans|contre|comme|adore|ce|un|du|au|son|ton|l|vu|vois|voit|nourri|perdu|emmene|(?:on|je) prends?|(?:je|j|on|il|elle|faut|quelqu un) (?:\\w+ )*\\w+(?:er|ir|dre|vre)) $"
## Avec un nom qui porte un article, le verbe en -e raconte aussi : « le chien aboie ».
const DOG_STORY_ARTICLE := "^ (?:\\w+e|suit|dort|vient|part|court|mord|attend|a|va|fait|tient|boit|sent|sort|finit|grandit)(?: |$)"
const PARTICIPLE := "(*UCP)(?<!\\w)a (?:pas |deja |déjà |tout |bien |encore |enfin |plus )?\\w*(?:é|ée|és|du|vu|bu|lu|cu|nu|ru|ris|mis|dit|fait|ert|ort|ti|ni|li|ri|si|fui)(?!\\w)"


static func build(text: String, names: PackedStringArray, players: PackedStringArray, index: OrderIndex, tuning: OrderTuning) -> Array[Clause]:
	var out: Array[Clause] = []
	var corrects: bool = false
	for sentence: RegExMatch in OrderGrammar.regex("[^.!?…;\\n]+[.!?…;\\n]*").search_all(text):
		var question: bool = sentence.get_string().contains("?")
		for raw: String in sentence.get_string().replace(":", ",").split(",", false):
			for part: String in _split(TextNormalizer.clean(raw), index):
				var said: String = part
				var m: RegExMatch = index.correction.search(said)
				# Une reprise n'en est une qu'après avoir dit quelque chose ; seule, « non » reste « non ».
				if m != null and m.get_start() == 0 and _has_content(out):
					corrects = true
					said = said.substr(m.get_end()).strip_edges()
					if said.is_empty() or FuzzyName.find(said, names) == Vector2i(0, said.length()):
						said = part
				# « R... Rex » : une lettre seule est un mot commencé.
				said = _lighten(WordRepair.join(said, index), index)
				if said.length() < 2:
					continue
				var c: Clause = _clause(said, raw, names, players, index, tuning)
				c.question = question
				c.corrects = corrects
				corrects = corrects and said == part and index.correction.search(part) != null
				out.append(c)
	for c: Clause in out:
		c.alone = out.all(func(o: Clause) -> bool: return o == c or o.bare)
	return out


## Ôte les mots d'appui qui s'intercalent dans un ordre : « bouge surtout pas ».
static func _lighten(said: String, index: OrderIndex) -> String:
	var bare: String = " ".join(index.padding.sub(said, " ", true).split(" ", false))
	return bare if not bare.is_empty() else said


static func _has_content(clauses: Array[Clause]) -> bool:
	for c: Clause in clauses:
		if not c.only_name() and not c.masked in ["non", "nan", "nom"]:
			return true
	return false


## Coupe aux « et », « puis », et avant chaque reprise au milieu.
static func _split(clean: String, index: OrderIndex) -> PackedStringArray:
	var out := PackedStringArray()
	var at: int = 0
	for m: RegExMatch in index.joiner.search_all(clean):
		out.append(clean.substr(at, m.get_start() - at))
		at = m.get_end()
	out.append(clean.substr(at))
	var parts := PackedStringArray()
	for p: String in out:
		at = 0
		for m: RegExMatch in index.correction.search_all(p):
			if m.get_start() > at and m.get_end() < p.length():
				parts.append(p.substr(at, m.get_start() - at).strip_edges())
				at = m.get_start()
		parts.append(p.substr(at).strip_edges())
	return parts


static func _clause(clean: String, raw: String, names: PackedStringArray, players: PackedStringArray, index: OrderIndex, tuning: OrderTuning) -> Clause:
	var c := Clause.new()
	c.masked = mask(clean, names, index)
	var plain := PackedStringArray()
	var at: int = 0
	for w: String in c.masked.split(" ", false):
		at = c.masked.find(w, at)
		var said: String = clean.substr(at, w.length())
		if not w.contains("@") and FuzzyName.best(w, players) < 0:
			said = WordRepair.repair(w, index, names)
			c.garbled = c.garbled or said != w or not (index.known.has(w) or index.first_names.has(w)) and w.length() > 2
		plain.append(said)
		at += w.length()
	c.plain = " ".join(plain)
	# Le nom a pu se décoller (« Rexassis ») ; les corrections ont pu déplacer le reste.
	c.masked = mask(c.plain, names, index)
	# « bon Rex, … » : une entrée en matière ; « bon chien » : un compliment.
	c.bare = index.is_bare(c.masked) and OrderGrammar.regex("^(?:\\w+ )*bon(?:ne|s)? (?:chien|toutou|garcon|fille|bete)").search(c.plain) == null
	_find_calls(c, raw)
	_find_people(c, raw, names, players, index, tuning)
	return c


static func mask(clean: String, names: PackedStringArray, index: OrderIndex) -> String:
	var out: String = clean
	var at: Vector2i = FuzzyName.find(out, names, index.ordinary)
	while at.x >= 0:
		# « mon chien » le nomme autant que « chien » ; « mon Rex » garde sa tendresse.
		if at.x >= 4 and out.substr(at.x - 4, 4) == "mon " and out.substr(at.x, at.y - at.x) != TextNormalizer.fold(names[0]) \
				and names.slice(1).has(out.substr(at.x, at.y - at.x)):
			at.x -= 4
		out = out.left(at.x) + "@".repeat(at.y - at.x) + out.substr(at.y)
		at = FuzzyName.find(out, names, index.ordinary)
	return out


static func _find_calls(c: Clause, raw: String) -> void:
	for m: RegExMatch in OrderGrammar.regex("@[@ ]*@|@").search_all(c.masked):
		var before: String = c.masked.left(m.get_start())
		var after: String = c.masked.substr(m.get_end())
		if OrderGrammar.regex(DOG_OBJECT).search(before) != null:
			continue
		var article: bool = OrderGrammar.regex("^(?:le|la|mon|notre) ").search(c.plain.substr(m.get_start())) != null
		if article and OrderGrammar.regex("(?:^| )(?:on|je|j|il|elle) \\w+ $").search(before) != null:
			continue  # « on attend le chien ».
		if OrderGrammar.regex(DOG_STORY).search(after) != null \
				or (after.begins_with(" a ") and OrderGrammar.regex(PARTICIPLE).search(raw.to_lower()) != null) \
				or (OrderGrammar.regex(DOG_HAS).search(after) != null and OrderGrammar.regex(HAS).search(raw.to_lower()) != null) \
				or (article and before.is_empty() and OrderGrammar.regex(DOG_STORY_ARTICLE).search(after) != null):
			c.story = true
		else:
			c.called = true


## Interpellations : prénoms connus, mots inconnus à majuscule, « les gars ». Un complément n'en est pas une.
static func _find_people(c: Clause, raw: String, names: PackedStringArray, players: PackedStringArray, index: OrderIndex, tuning: OrderTuning) -> void:
	c.person = index.people.search(c.masked) != null
	var words: PackedStringArray = c.masked.split(" ", false)
	var at: int = 0
	for i: int in words.size():
		var w: String = words[i]
		at = c.masked.find(w, at)
		var start: int = at
		at += w.length()
		if w.contains("@") or w.length() < 2:
			continue
		var player: bool = FuzzyName.best(w, players) >= 0 and not index.known.has(w)
		if not player and index.ordinary.has(w):
			continue
		if not player and (i == 0 or i == words.size() - 1) and not index.known_stems.has(OrderIndex.stems(w + " ")[0] if w.length() > 2 else w) and is_weak_name(w, names, tuning):
			c.weak = Vector2i(start, at)
			continue
		if not player and index.known.has(w):
			continue
		if not (player or index.first_names.has(w) or (w.length() > 2 and i > 0 and _has_capital(raw, w))):
			continue
		c.people[start] = at
		# Le chien nommé ensuite, dans la même proposition : l'autre nom est un complément (« embête pas Léo Rex »).
		if c.called and i > 0 and c.masked.find("@", at) >= 0:
			continue
		# « ève-toi » : un verbe au début mangé, pas Ève.
		if index.openers.search(c.masked.left(start)) != null or c.masked.substr(at).begins_with(" toi"):
			continue
		if index.story.search(c.masked.substr(at)) != null:
			# « cherche vite, Léo est blessé » : seul un récit qui ouvre la proposition la prend toute.
			c.story = c.story or i == 0
		else:
			c.person = true


static func is_weak_name(word: String, names: PackedStringArray, tuning: OrderTuning) -> bool:
	var a: String = FrenchSound.word(word)
	for n: String in names:
		var name: String = TextNormalizer.fold(n)
		var b: String = FrenchSound.word(name)
		# Un nom très court (« Loup » : deux sons) ressemble à tout.
		if b.length() < 4 or name.contains(" "):
			continue
		var limit: float = tuning.weak_name_gap * maxi(a.length(), b.length())
		if absi(a.length() - b.length()) <= 2 and FrenchSound.distance(a, b, 1.0, limit) <= limit:
			return true
	return false


static func _has_capital(raw: String, word: String) -> bool:
	for m: RegExMatch in OrderGrammar.regex("(*UCP)\\p{Lu}\\w+").search_all(raw):
		if TextNormalizer.fold(m.get_string()) == word:
			return true
	return false
