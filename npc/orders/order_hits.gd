class_name OrderHits
extends RefCounted
## Motifs d'un OrderSet trouvés dans une proposition, et la confiance de chacun. Excludes et OrderGrammar
## écartent les faux amis ; les plus longs gagnent là où ils se recouvrent (« assis bon chien » : deux intentions).

const WORD_GROUP := "mot"


## Un motif trouvé.
class Hit:
	var def: OrderDef
	var start: int
	var end: int
	var word: String
	## Rien avant lui que des mots sans poids.
	var head: bool


static func orders_of(c: SpeechClauses.Clause, u: Utterance, set: OrderSet, named: bool) -> Array[Order]:
	var requests: Array[Vector2i] = _spans(c.masked, set.tuning.lexicon.requests)
	var fillers: Array[Vector2i] = _spans(c.masked, OrderIndex.of(set).fillers)
	fillers.append_array(requests)
	var hits: Array[Hit] = _select(_find(c, set, named, u.loud, fillers))
	var out: Array[Order] = []
	if hits.is_empty():
		return out
	var count: Vector2i = _measure(c, hits, fillers)
	var place: float = float(maxi(count.x, 1)) / float(maxi(count.x, 1) + count.y - count.x)
	var polite: bool = OrderGrammar.regex(OrderGrammar.POLITE).search(c.masked) != null
	var tone: float = _tone_of_words(c.masked, set)
	hits.sort_custom(func(a: Hit, b: Hit) -> bool: return a.start < b.start)
	# Ce qui est déjà compris ne cache pas la suite : « reste là couché ».
	for h: Hit in hits:
		h.head = h.head or _only_fillers(c.masked, h.start, fillers)
		fillers.append(Vector2i(h.start, h.end))
	var rank: int = 0
	for h: Hit in hits:
		var o: Order = Order.create(h.def, u)
		o.named = named
		var heard: int = OrderGrammar.regex("\\w+").search_all(c.masked.substr(h.start, h.end - h.start)).size()
		var sure: float = h.def.precision * set.word_count_precision[clampi(heard, 1, set.word_count_precision.size()) - 1]
		var here: float = lerpf(set.tuning.head_floor, 1.0, place) if h.head else place
		if named:
			o.confidence = sure * lerpf(set.named_floor, 1.0, here)
		else:
			o.confidence = sure * here * set.unnamed_factor
			if h.def.is_order():
				if not h.head:
					o.confidence *= set.tuning.buried_factor
				if c.question and not h.def.exclusive:
					o.confidence *= set.tuning.request_factor if polite else set.question_factor
				if h.word.is_empty() and not h.def.any_object and OrderGrammar.takes_object(c.masked, h.start, h.end):
					o.confidence *= set.tuning.object_factor
		# Dans une même proposition aussi, le premier ordre dit passe devant.
		if h.def.is_order():
			o.confidence *= pow(set.tuning.later_factor, rank)
			rank += 1
		if o.confidence < set.min_confidence:
			continue
		o.tone = clampf((h.def.tone + tone) * (set.loud_tone if u.loud else 1.0), -1.0, 1.0)
		o.target_word = h.def.canonical(h.word)
		out.append(o)
	return out


## La proposition n'est rien d'autre qu'un ordre net.
static func is_net(c: SpeechClauses.Clause, set: OrderSet) -> bool:
	if c.question or c.person or c.story:
		return false
	var fillers: Array[Vector2i] = _spans(c.masked, OrderIndex.of(set).fillers)
	var hits: Array[Hit] = _select(_find(c, set, true, false, fillers))
	var count: Vector2i = _measure(c, hits, fillers)
	return not hits.is_empty() and count.x == count.y


## Baptême, cherché dans la phrase entière ; le nom est rendu tel qu'il a été dit.
static func naming_of(def: OrderDef, text: String, u: Utterance, set: OrderSet) -> Order:
	for m: RegExMatch in OrderGrammar.find_all(text, def.patterns):
		if not m.names.has(WORD_GROUP) or _overlaps(m.get_start(), m.get_end(), _spans(text, def.excludes)) \
				or OrderGrammar.rejects(text, m.get_start(), m.get_end(), false):
			continue
		var o: Order = Order.create(def, u)
		o.confidence = def.precision * set.unnamed_factor
		o.target_word = _original(u.text, m.get_string(WORD_GROUP))
		return o
	return null


static func _find(c: SpeechClauses.Clause, set: OrderSet, named: bool, loud: bool, fillers: Array[Vector2i]) -> Array[Hit]:
	var out: Array[Hit] = []
	for def: OrderDef in set.orders:
		if (def.needs_name and not named) or def.kind == OrderDef.Kind.NAMING:
			continue
		var takes_word: bool = def.target == OrderDef.Target.WORD or def.target == OrderDef.Target.PLAYER
		var text: String = c.plain if takes_word else c.masked
		var found: Array[RegExMatch] = OrderGrammar.find_all(text, def.patterns)
		if named:
			found.append_array(OrderGrammar.find_all(text, def.named_patterns))
		if named or c.alone:
			found.append_array(OrderGrammar.find_all(text, def.alone_patterns))
		if named or loud:
			found.append_array(OrderGrammar.find_all(text, def.loud_patterns))
		var sure: int = found.size()
		if not c.people.is_empty():
			found.append_array(OrderGrammar.find_all(c.with_people(), def.person_patterns))
		if found.is_empty():
			continue
		if def.is_order() and not named and OrderGrammar.is_plural(c.masked):
			continue
		var excluded: Array[Vector2i] = _spans(text, def.excludes)
		for i: int in found.size():
			var m: RegExMatch = found[i]
			var h := Hit.new()
			h.def = def
			h.start = m.get_start()
			h.end = m.get_end()
			if h.end <= h.start or OrderGrammar.rejects(text, h.start, h.end, def.is_order(), c.called) or (i < sure and _overlaps(h.start, h.end, excluded)):
				continue
			h.head = _only_fillers(c.masked, h.start, fillers)
			if takes_word and m.names.has(WORD_GROUP) and m.get_start(WORD_GROUP) >= 0:
				var at: int = m.get_start(WORD_GROUP)
				# « cherche Rex », « cherche mon grand » : le nom du PNJ et les mots sans poids ne sont pas une cible.
				if not (c.masked[at] == "@" or _inside(at, fillers)):
					h.word = m.get_string(WORD_GROUP).to_lower()
			out.append(h)
	return out


## Mots reconnus (x) sur mots qui comptent (y).
static func _measure(c: SpeechClauses.Clause, hits: Array[Hit], fillers: Array[Vector2i]) -> Vector2i:
	var count := Vector2i.ZERO
	for m: RegExMatch in OrderGrammar.regex("\\w+").search_all(c.masked):
		var covered: bool = hits.any(func(h: Hit) -> bool: return m.get_start() >= h.start and m.get_start() < h.end)
		if covered or not _inside(m.get_start(), fillers):
			count += Vector2i(1 if covered else 0, 1)
	return count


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


static func _only_fillers(text: String, end: int, fillers: Array[Vector2i]) -> bool:
	for m: RegExMatch in OrderGrammar.regex("\\w+").search_all(text.left(end)):
		if not _inside(m.get_start(), fillers):
			return false
	return true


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
