class_name OrderParser
extends RefCounted
## Phrase -> intentions. Déterministe et sans état : tout vient de l'OrderSet.
## 1. La phrase est coupée aux ponctuations fortes ; chaque morceau est normalisé et le nom du PNJ masqué
##    par des « @ » de même longueur.
## 2. Tous les motifs sont cherchés ; excludes et OrderGrammar écartent les faux amis ; les plus longs
##    gagnent là où ils se recouvrent. « Rex assis bon chien » garde donc deux intentions.
## 3. Confiance = fiabilité du motif × place des mots reconnus dans la phrase (hors mots sans poids),
##    réduite si le PNJ n'est pas nommé. Un ordre noyé dans une conversation passe sous le seuil.

const WORD_GROUP := "mot"


## Un morceau de phrase.
class Clause:
	var plain: String
	var masked: String
	var question: bool


## Un motif trouvé.
class Hit:
	var def: OrderDef
	var start: int
	var end: int
	var word: String


## Intentions de la parole, la plus sûre d'abord ; vide si rien n'est compris.
static func parse(u: Utterance, set: OrderSet, names: PackedStringArray) -> Array[Order]:
	var out: Array[Order] = []
	if u.kind == Utterance.WHISTLE:
		for def: OrderDef in set.orders:
			if def.on_whistle:
				var o: Order = Order.create(def, u)
				o.confidence = 1.0
				o.named = true
				out.append(o)
		return out
	var clauses: Array[Clause] = _clauses(u.text, names)
	var named: bool = false
	for c: Clause in clauses:
		named = named or c.masked.contains("@")
	for c: Clause in clauses:
		for o: Order in _parse_clause(c, u, set, named):
			_keep_best(out, o)
	out.sort_custom(func(a: Order, b: Order) -> bool:
		return a.confidence > b.confidence if not is_equal_approx(a.confidence, b.confidence) else a.def.priority > b.def.priority)
	return out


static func _clauses(text: String, names: PackedStringArray) -> Array[Clause]:
	var out: Array[Clause] = []
	for m: RegExMatch in OrderGrammar.regex("[^.!?…;\\n]+[.!?…;\\n]*").search_all(text):
		var raw: String = m.get_string()
		var c := Clause.new()
		c.plain = TextNormalizer.clean(raw)
		c.question = raw.contains("?")
		c.masked = c.plain
		var at: Vector2i = FuzzyName.find(c.masked, names)
		while at.x >= 0:
			c.masked = c.masked.left(at.x) + "@".repeat(at.y - at.x) + c.masked.substr(at.y)
			at = FuzzyName.find(c.masked, names)
		if not c.plain.is_empty():
			out.append(c)
	return out


static func _parse_clause(c: Clause, u: Utterance, set: OrderSet, named: bool) -> Array[Order]:
	var fillers: Array[Vector2i] = _spans(c.masked, set.fillers)
	var hits: Array[Hit] = _select(_find_hits(c, set, named, fillers))
	var covered: int = 0
	var total: int = 0
	for m: RegExMatch in OrderGrammar.regex("\\w+").search_all(c.masked):
		if _inside(m.get_start(), fillers):
			continue
		total += 1
		for h: Hit in hits:
			if m.get_start() >= h.start and m.get_start() < h.end:
				covered += 1
				break
	var place: float = float(maxi(covered, 1)) / float(maxi(covered, 1) + total - covered)
	var tone: float = _tone_of_words(c.masked, set)
	var out: Array[Order] = []
	for h: Hit in hits:
		var o: Order = Order.create(h.def, u)
		o.named = named
		var heard: int = OrderGrammar.regex("\\w+").search_all(c.masked.substr(h.start, h.end - h.start)).size()
		var sure: float = h.def.precision * set.word_count_precision[clampi(heard, 1, set.word_count_precision.size()) - 1]
		if named:
			o.confidence = sure * lerpf(set.named_floor, 1.0, place)
		else:
			o.confidence = sure * place * set.unnamed_factor
			if c.question and h.def.is_order():
				o.confidence *= set.question_factor
		if o.confidence < set.min_confidence:
			continue
		o.tone = clampf((h.def.tone + tone) * (set.loud_tone if u.loud else 1.0), -1.0, 1.0)
		o.target_word = _original(u.text, h.word) if h.def.kind == OrderDef.Kind.NAMING else h.def.canonical(h.word)
		out.append(o)
	return out


static func _find_hits(c: Clause, set: OrderSet, named: bool, fillers: Array[Vector2i]) -> Array[Hit]:
	var out: Array[Hit] = []
	for def: OrderDef in set.orders:
		if def.needs_name and not named:
			continue
		var takes_word: bool = def.target == OrderDef.Target.WORD or def.target == OrderDef.Target.PLAYER
		var text: String = c.plain if takes_word else c.masked
		var excluded: Array[Vector2i] = []
		var excluded_ready: bool = false
		for m: RegExMatch in OrderGrammar.find_all(text, def.patterns):
			var h := Hit.new()
			h.def = def
			h.start = m.get_start()
			h.end = m.get_end()
			if h.end <= h.start or OrderGrammar.rejects(text, h.start, h.end, def.is_order()):
				continue
			if not excluded_ready:
				excluded = _spans(text, def.excludes)
				excluded_ready = true
			if _overlaps(h.start, h.end, excluded):
				continue
			if takes_word and m.names.has(WORD_GROUP) and m.get_start(WORD_GROUP) >= 0:
				var at: int = m.get_start(WORD_GROUP)
				# « cherche Rex », « cherche mon grand » : le nom du PNJ et les mots sans poids ne sont pas une cible.
				if def.kind == OrderDef.Kind.NAMING or not (c.masked[at] == "@" or _inside(at, fillers)):
					h.word = m.get_string(WORD_GROUP)
			out.append(h)
	return out


## Les plus longs d'abord, puis par priorité ; jamais deux sur les mêmes mots.
static func _select(hits: Array[Hit]) -> Array[Hit]:
	hits.sort_custom(func(a: Hit, b: Hit) -> bool:
		var la: int = a.end - a.start
		var lb: int = b.end - b.start
		if la != lb:
			return la > lb
		if a.def.priority != b.def.priority:
			return a.def.priority > b.def.priority
		return a.start < b.start)
	var out: Array[Hit] = []
	var taken: Array[Vector2i] = []
	for h: Hit in hits:
		if not _overlaps(h.start, h.end, taken):
			taken.append(Vector2i(h.start, h.end))
			out.append(h)
	return out


static func _keep_best(orders: Array[Order], o: Order) -> void:
	for i: int in orders.size():
		if orders[i].id == o.id:
			if o.confidence > orders[i].confidence:
				orders[i] = o
			return
	orders.append(o)


static func _tone_of_words(text: String, set: OrderSet) -> float:
	var tone: float = 0.0
	if not _spans(text, set.soft_words).is_empty():
		tone += set.soft_tone
	if not _spans(text, set.harsh_words).is_empty():
		tone += set.harsh_tone
	return tone


## Le mot capturé tel qu'il a été dit, avec ses accents et une majuscule (« zoe » -> « Zoé »).
static func _original(text: String, word: String) -> String:
	for m: RegExMatch in OrderGrammar.regex("(*UCP)\\w+").search_all(text):
		if TextNormalizer.fold(m.get_string()) == word:
			return m.get_string().left(1).to_upper() + m.get_string().substr(1).to_lower()
	return word.left(1).to_upper() + word.substr(1)


static func _spans(text: String, patterns: PackedStringArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for m: RegExMatch in OrderGrammar.find_all(text, patterns):
		out.append(Vector2i(m.get_start(), m.get_end()))
	return out


static func _inside(at: int, spans: Array[Vector2i]) -> bool:
	return _overlaps(at, at + 1, spans)


static func _overlaps(start: int, end: int, spans: Array[Vector2i]) -> bool:
	for s: Vector2i in spans:
		if start < s.y and end > s.x:
			return true
	return false
