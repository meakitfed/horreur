extends TestCase
## ORD-1, ORD-3 à ORD-6 : phrases -> intentions. Les exemples et contre-exemples vivent dans les données
## (OrderDef, OrderSet) ; ce test les parcourt tous, nommés ou non, puis vérifie confiance, ton et cibles.

const SET: OrderSet = preload("res://companions/dog/orders/dog_orders.tres")
const EXPECTED: Array[StringName] = [&"come", &"follow", &"stay", &"sit", &"down", &"stand", &"paw", &"play_dead",
	&"go_there", &"search", &"fetch", &"drop", &"guard", &"attack", &"bark", &"quiet", &"sneak", &"go_to_player", &"go_away",
	&"stop", &"praise", &"scold", &"affection", &"call", &"naming"]
var names := PackedStringArray(["Rex"])
## Comme en jeu : le nom et les mots d'appel.
var names_and_calls := PackedStringArray(["Rex", "le chien", "chien", "le toutou", "toutou"])


func run(_tree: SceneTree) -> void:
	_test_normalizer()
	_test_fuzzy_name()
	_test_all_examples()
	_test_conversation()
	_test_confidence()
	_test_intentions()
	_test_targets()
	_test_speed()
	_test_traps()


func _parse(text: String, who: PackedStringArray = names) -> Array[Order]:
	return OrderParser.parse(Utterance.create(text), SET, who)


func _describe(orders: Array[Order]) -> String:
	var out := PackedStringArray()
	for o: Order in orders:
		out.append("%s %.2f %s" % [o.id, o.confidence, o.target_word])
	return "[" + ", ".join(out) + "]"


func _ids(orders: Array[Order]) -> Array[StringName]:
	var out: Array[StringName] = []
	for o: Order in orders:
		out.append(o.id)
	return out


func _test_normalizer() -> void:
	var cases: Dictionary[String, String] = {
		"Euh… Ne bouge PAS, s'il te plaît !": "bouge pas", "Couché, là-bas": "couche la bas", "viens là viens là": "viens la",
		"Viiiiens": "viens", "N'attaque pas": "attaque pas", "  ": "", "œuf ÇA": "oeuf ca", "@@@": ""}
	for text: String in cases:
		check(TextNormalizer.clean(text) == cases[text], "clean(%s) = « %s »" % [text, TextNormalizer.clean(text)])


func _test_fuzzy_name() -> void:
	check(FuzzyName.find("viens rex assis", names) == Vector2i(6, 9), "nom exact mal placé")
	for heard: String in ["recs", "rexe", "rhex", "reks", "rex"]:
		check(FuzzyName.find(heard + " viens", names).x == 0, "« %s » n'est pas reconnu comme Rex" % heard)
	for other: String in ["reste la", "regarde", "le roi", "est assis", "rien", "ex"]:
		check(FuzzyName.find(other, names).x == -1, "« %s » pris pour Rex" % other)
	for heard: String in ["roquie", "rocki", "roqui", "ro ki"]:
		check(FuzzyName.find("viens " + heard, PackedStringArray(["Rocky"])).x == 6, "« %s » n'est pas reconnu comme Rocky" % heard)
	check(FuzzyName.find("ou est le chien", names_and_calls) == Vector2i(7, 15), "mot d'appel « le chien » non trouvé")
	check(FuzzyName.find("reste", PackedStringArray(["Resta"])).x == -1, "mot courant pris pour un nom")
	check(FuzzyName.best("leah", PackedStringArray(["Paul", "Léa"])) == 1, "joueur Léa non retrouvé")
	check(FuzzyName.find("viens", PackedStringArray()).x == -1, "nom trouvé dans une liste vide")


## Chaque OrderDef : ses exemples la donnent en premier (parmi les ordres si c'en est un), pas ses contre-exemples.
func _test_all_examples() -> void:
	var seen: Dictionary[StringName, bool] = {}
	var good: int = 0
	var bad: int = 0
	for def: OrderDef in SET.orders:
		check(not seen.has(def.id), "identifiant en double : %s" % def.id)
		seen[def.id] = true
		check(def.examples.size() >= 8 and def.counter_examples.size() >= 4, "%s : trop peu d'exemples" % def.id)
		for p: String in def.patterns + def.excludes:
			check(OrderGrammar.words(p) != null and OrderGrammar.words(p).is_valid(), "%s : motif invalide %s" % [def.id, p])
		for who: PackedStringArray in [names, names_and_calls] as Array[PackedStringArray]:
			for text: String in def.examples:
				var orders: Array[Order] = _parse(text, who)
				var first: Order = null
				for o: Order in orders:
					if first == null and (o.is_order() or not def.is_order()):
						first = o
				# « reste assis », « viens là couché » : plusieurs ordres, celui-ci doit y être.
				check(first != null and (first.id == def.id or (orders.size() > 1 and _ids(orders).has(def.id))),
					"%s : « %s » (%s) -> %s" % [def.id, text, who, _describe(orders)])
				good += 1
			for text: String in def.counter_examples:
				var orders: Array[Order] = _parse(text, who)
				check(not _ids(orders).has(def.id), "%s : « %s » (%s) ne devait pas compter -> %s" % [def.id, text, who, _describe(orders)])
				bad += 1
	for id: StringName in EXPECTED:
		check(seen.has(id), "intention absente : %s" % id)
	print("   %d exemples, %d contre-exemples vérifiés" % [good, bad])


func _test_conversation() -> void:
	check(SET.counter_examples.size() >= 40, "trop peu de conversations ordinaires")
	for text: String in SET.counter_examples:
		for o: Order in _parse(text):
			check(not o.is_order(), "conversation « %s » -> %s" % [text, _describe(_parse(text))])


func _conf(text: String, id: StringName) -> float:
	for o: Order in _parse(text):
		if o.id == id:
			return o.confidence
	return 0.0


func _test_confidence() -> void:
	var alone: float = _conf("assis", &"sit")
	check(alone > 0.0 and _conf("Rex assis", &"sit") > alone + 0.15, "le nom n'augmente pas assez la confiance")
	check(_conf("Rex assis", &"sit") > _conf("Rex assis parce que la voiture arrive bientôt", &"sit"), "une phrase longue n'est pas moins sûre")
	check(_conf("Rex tais-toi", &"quiet") > _conf("Rex chut", &"quiet"), "un motif plus précis n'est pas plus sûr")
	for def: OrderDef in SET.orders:
		for text: String in def.examples:
			for o: Order in _parse(text):
				check(o.confidence >= SET.min_confidence and o.confidence <= 1.0, "confiance hors bornes : « %s »" % text)
				check(absf(o.tone) <= 1.0, "ton hors bornes : « %s »" % text)


func _test_intentions() -> void:
	var two: Array[StringName] = _ids(_parse("Rex, assis ! bon chien"))
	check(two.has(&"sit") and two.has(&"praise") and two.size() == 2, "« assis ! bon chien » -> %s" % [two])
	two = _ids(_parse("Rex assis bon chien", names_and_calls))
	check(two.has(&"sit") and two.has(&"praise"), "sans ponctuation : « assis bon chien » -> %s" % [two])
	check(_parse("").is_empty() and _parse("... !?").is_empty() and _parse("@@@ (?<mot>").is_empty(), "texte vide ou étrange")
	var u: Utterance = Utterance.create("", Utterance.WHISTLE)
	var w: Array[Order] = OrderParser.parse(u, SET, names)
	check(w.size() == 1 and w[0].id == &"come" and w[0].confidence == 1.0, "le sifflet n'est pas un rappel (ORD-2)")
	var kind: Order = _parse("Rex viens mon grand")[0]
	var rude: Order = _parse("Rex viens putain !")[0]
	check(kind.tone > 0.1 and rude.tone < -0.1, "ton non perçu (%.2f / %.2f)" % [kind.tone, rude.tone])
	check(_parse("bon chien")[0].tone > 0.5 and _parse("mauvais chien")[0].tone < -0.5, "ton des paroles (ORD-5)")


func _test_targets() -> void:
	var u: Utterance = Utterance.create("Rex va là-bas")
	u.aim_point = Vector3(4, 0, 7)
	u.position = Vector3(1, 1, 1)
	check(OrderParser.parse(u, SET, names)[0].target_point == Vector3(4, 0, 7), "« va là-bas » n'a pas le point visé")
	u.text = "Rex viens"
	check(OrderParser.parse(u, SET, names)[0].target_point == Vector3(1, 1, 1), "« viens » ne vise pas celui qui parle")
	var words: Dictionary[String, String] = {
		"va chercher à manger": "food", "cherche quelque chose à manger": "food", "cherche des croquettes": "food", "Rex cherche la clé": "key", "cherche": "",
		"cherche Rex": "", "cherche mon chien": "", "rapporte la balle": "ball", "va chercher la balle": "ball",
		"va voir Paul": "paul", "Rex, va voir Léa": "lea", "tu t'appelles Zoé": "Zoé", "TU T'APPELLES REX": "Rex",
		"Rex, je vais t'appeler biscuit": "Biscuit"}
	for text: String in words:
		var orders: Array[Order] = _parse(text)
		check(not orders.is_empty() and orders[0].target_word == words[text], "cible de « %s » -> %s" % [text, _describe(orders)])


## Une phrase longue doit rester sans effet sur la fluidité.
func _test_speed() -> void:
	var text: String = "Rex allez viens là mon chien on va chercher à manger dans la maison au bout du chemin et après tu restes assis devant la porte sans bouger".left(160)
	_parse(text)
	var t0: int = Time.get_ticks_usec()
	for i: int in 20:
		_parse(text, names_and_calls)
	var ms: float = (Time.get_ticks_usec() - t0) / 20000.0
	print("   analyse d'une phrase longue : %.2f ms" % ms)
	check(ms < 25.0, "analyse trop lente : %.1f ms" % ms)


## Phrases d'un client malveillant, faites pour affoler une expression régulière : l'hôte les analyse aussi vite.
func _test_traps() -> void:
	var starts: PackedStringArray = ["ton nom", "toi c'est", "je te baptise", "tu t'appelles", "Rex", "bon chien", "va chercher", "c'est"]
	var loops: PackedStringArray = ["a non", "et plutot", "plutot non b", "c'est maintenant", "mon la", "assis", "bon alors", "un gros petit", "@", "va te"]
	var worst: float = 0.0
	var which: String = ""
	for start: String in starts:
		for loop: String in loops:
			var text: String = (start + (" " + loop).repeat(60)).left(154) + " zz qq"
			var t0: int = Time.get_ticks_usec()
			_parse(text, names_and_calls)
			var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
			if ms > worst:
				worst = ms
				which = text
	print("   phrase piégée la plus lente : %.1f ms" % worst)
	check(worst < 40.0, "analyse de %.0f ms : « %s »" % [worst, which])
