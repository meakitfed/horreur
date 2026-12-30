class_name OrderParser
extends RefCounted
## Phrase -> intentions. Déterministe : tout vient de l'OrderSet et de son OrderTuning.
## 1. SpeechClauses coupe la phrase en propositions, corrige les mots mal entendus (WordRepair), masque le nom
##    du PNJ par des « @ » et repère à qui l'on parle.
## 2. OrderHits cherche les motifs dans chaque proposition. Confiance = fiabilité du motif × place dans la
##    proposition (entière en tête : « reste là, je reviens »), réduite si le PNJ n'est pas nommé.
## 3. Rien de dit à un joueur ne compte ; après « non, pardon », le dernier ordre remplace les précédents ; sinon
##    le premier passe devant.
## 4. Sans aucun motif : OrderSimilarity cherche l'exemple le plus proche.


## Intentions de la parole, la plus sûre d'abord ; vide si rien n'est compris. Note dans `u.addressed` si la
## phrase lui était adressée. `players` (facultatif) : noms des joueurs présents, pour savoir quand on leur
## parle ; sans eux, les prénoms répandus et les mots inconnus à majuscule sont repérés.
static func parse(u: Utterance, set: OrderSet, names: PackedStringArray, players: PackedStringArray = PackedStringArray()) -> Array[Order]:
	var out: Array[Order] = []
	u.addressed = false
	u.with_player = false
	if u.kind == Utterance.WHISTLE:
		u.addressed = true
		for def: OrderDef in set.orders:
			if def.on_whistle:
				var o: Order = Order.create(def, u)
				o.confidence = 1.0
				o.named = true
				out.append(o)
		return out
	var index: OrderIndex = OrderIndex.of(set)
	var clauses: Array[SpeechClauses.Clause] = SpeechClauses.build(u.text, names, players, index, set.tuning)
	var called: bool = false
	for c: SpeechClauses.Clause in clauses:
		called = called or c.called
	var person: bool = _spread_people(clauses, called)
	if not called and not person:
		called = _accept_weak(clauses, set, u.loud)
		person = not called and clauses.any(func(c: SpeechClauses.Clause) -> bool: return c.weak.x >= 0 and c.weak.y - c.weak.x > 2)
	u.addressed = called
	u.with_player = person
	_naming(u, set, names, called, out)
	if person and not called:
		return out
	_understand(clauses, u, set, called, out)
	if out.is_empty() and clauses.size() > 1:
		# Ponctuation mal placée (« Fais, le mort. ») : la phrase d'un seul tenant.
		var whole: Array[SpeechClauses.Clause] = SpeechClauses.build(OrderGrammar.regex("[.!?…,;:\\n]+").sub(u.text, " ", true), names, players, index, set.tuning)
		if not _spread_people(whole, called) or called:
			if u.text.contains("?"):
				for c: SpeechClauses.Clause in whole:
					c.question = true
			_understand(whole, u, set, called, out)
	if out.is_empty():
		_nearest(clauses, u, set, called, out)
	out.sort_custom(func(a: Order, b: Order) -> bool:
		return a.confidence > b.confidence if not is_equal_approx(a.confidence, b.confidence) else a.def.priority > b.def.priority)
	return out


## Prépare lexique, exemples et motifs (une centaine de ms, gardés ensuite) : à appeler pendant un chargement.
static func warm_up(set: OrderSet) -> void:
	for text: String in ["%s, assis !" % set.example_name, "%s, machin bidule truc" % set.example_name, "on va par où maintenant ?"]:
		parse(Utterance.create(text), set, PackedStringArray([set.example_name]))


## Un prénom seul entre virgules vaut pour la proposition d'à côté. Rend vrai si un joueur est interpellé.
static func _spread_people(clauses: Array[SpeechClauses.Clause], called: bool) -> bool:
	var any: bool = false
	for i: int in clauses.size():
		if not clauses[i].person:
			continue
		any = true
		if called and clauses.size() > 1 and not clauses[i].plain.contains(" "):
			clauses[i - 1 if i > 0 else 1].person = true
	return any


## « Alex, attaque ! » : un mot qui ressemble au nom ne compte que si le reste est exactement un ordre.
static func _accept_weak(clauses: Array[SpeechClauses.Clause], set: OrderSet, loud: bool) -> bool:
	for i: int in clauses.size():
		var c: SpeechClauses.Clause = clauses[i]
		if c.weak.x < 0:
			continue
		var before: String = c.masked
		var was_bare: bool = c.bare
		c.masked = before.left(c.weak.x) + "@".repeat(c.weak.y - c.weak.x) + before.substr(c.weak.y)
		c.bare = OrderIndex.of(set).is_bare(c.masked)
		var accepted: bool = false
		if not c.only_name():
			accepted = OrderHits.is_net(c, set)
		elif clauses.size() == 1:
			accepted = loud and c.weak.y <= 2
		else:
			accepted = (i > 0 and OrderHits.is_net(clauses[i - 1], set)) or (i + 1 < clauses.size() and OrderHits.is_net(clauses[i + 1], set))
		if accepted:
			c.called = true
			return true
		c.masked = before
		c.bare = was_bare
	return false


static func _understand(clauses: Array[SpeechClauses.Clause], u: Utterance, set: OrderSet, called: bool, out: Array[Order]) -> void:
	var rank: int = 0
	var corrects: bool = false
	# « Rex, viens » : le nom seul n'est un appel que si rien d'autre n'est dit.
	var only_names: bool = clauses.all(func(c: SpeechClauses.Clause) -> bool: return c.bare)
	for c: SpeechClauses.Clause in clauses:
		corrects = corrects or c.corrects
		if c.person or c.story or (c.bare and not only_names):
			continue
		var found: Array[Order] = OrderHits.orders_of(c, u, set, called)
		if found.is_empty():
			continue
		if corrects:
			corrects = false
			out.assign(out.filter(func(o: Order) -> bool: return o.kind == OrderDef.Kind.NAMING))
			rank = 0
		for o: Order in found:
			o.confidence *= pow(set.tuning.later_factor, rank)
			if o.confidence >= set.min_confidence:
				_keep_best(out, o)
		rank += 1


## Le nom à donner peut être loin derrière une pause (« tu t'appelles… euh… Caramel ») : phrase entière.
static func _naming(u: Utterance, set: OrderSet, names: PackedStringArray, called: bool, out: Array[Order]) -> void:
	var text: String = ""
	for def: OrderDef in set.orders:
		if def.kind != OrderDef.Kind.NAMING:
			continue
		if text.is_empty():
			text = TextNormalizer.clean(u.text)
		var o: Order = OrderHits.naming_of(def, text, u, set)
		if o != null:
			o.named = called or FuzzyName.find(text, names).x >= 0
			_keep_best(out, o)


static func _nearest(clauses: Array[SpeechClauses.Clause], u: Utterance, set: OrderSet, called: bool, out: Array[Order]) -> void:
	var index: OrderIndex = OrderIndex.of(set)
	var best: OrderSimilarity.Match = null
	for c: SpeechClauses.Clause in clauses:
		if c.person or c.story or c.only_name() or (c.question and not called):
			continue
		var m: OrderSimilarity.Match = OrderSimilarity.find(c, called, index, set.tuning)
		if m != null and (best == null or m.score > best.score):
			best = m
	if best == null:
		return
	var o: Order = Order.create(best.def, u)
	o.named = called
	o.confidence = maxf(best.score * set.tuning.confidence * (1.0 if called else set.unnamed_factor), set.min_confidence)
	out.append(o)


static func _keep_best(orders: Array[Order], o: Order) -> void:
	for i: int in orders.size():
		if orders[i].id == o.id:
			if o.confidence > orders[i].confidence:
				orders[i] = o
			return
	orders.append(o)
