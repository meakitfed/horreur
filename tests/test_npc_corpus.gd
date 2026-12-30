extends TestCase
## Compréhension du chien sur le corpus de phrases (tests/corpus/) : planchers à ne pas passer sous, et temps
## d'analyse. Le détail des ratés : tests/corpus/mesurer_ordres.gd. Puis ce qui dépend du contexte : noms des
## joueurs, nom mal entendu, autre nom de chien, phrase adressée mais incomprise, journal.

const SET: OrderSet = preload("res://companions/dog/orders/dog_orders.tres")
const CORPORA: Array[String] = ["res://tests/corpus/chien_phrases.tsv", "res://tests/corpus/chien_voisines.tsv"]
const NOTHING: String = "-"
const RESERVE_EVERY: int = 5
## Part minimale d'ordres compris, par lot.
const MIN_ORDERS: Dictionary[String, float] = {"dev": 0.97, "reserve": 0.84, "voisines": 0.96}
## Part maximale de faux déclenchements, par lot.
const MAX_FALSE: Dictionary[String, float] = {"dev": 0.015, "reserve": 0.05, "voisines": 0.015}
const MAX_MEAN_MS: float = 5.0
const LOG_PATH: String = "user://test_phrases_incomprises.txt"

var _names := PackedStringArray(["Rex", "le chien", "chien", "le toutou", "toutou"])


func run(tree: SceneTree) -> void:
	_test_corpus()
	_test_people()
	_test_dog_names()
	_test_addressed(tree)
	_test_log()


func _parse(text: String, who: PackedStringArray, players: PackedStringArray = PackedStringArray()) -> String:
	var orders: Array[Order] = OrderParser.parse(Utterance.create(text, Utterance.VOICE), SET, who, players)
	return NOTHING if orders.is_empty() else String(orders[0].id)


func _test_corpus() -> void:
	var good: Dictionary[String, int] = {}
	var total: Dictionary[String, int] = {}
	var spent: int = 0
	var count: int = 0
	_parse("Rex viens", _names)  # L'index se construit à la première phrase.
	for path: String in CORPORA:
		var row: int = 0
		for line: String in FileAccess.get_file_as_string(path).split("\n", false).slice(1):
			var cells: PackedStringArray = line.strip_edges(false).split("\t")
			row += 1
			var lot: String = "reserve" if cells[0] == "dev" and row % RESERVE_EVERY == 0 else cells[0]
			var wanted: PackedStringArray = cells[1].split("|")
			var start: int = Time.get_ticks_usec()
			var got: String = _parse(cells[2], _names)
			spent += Time.get_ticks_usec() - start
			count += 1
			var key: String = lot + (NOTHING if wanted[0] == NOTHING else "")
			total[key] = total.get(key, 0) + 1
			good[key] = good.get(key, 0) + (1 if got in wanted else 0)
	for lot: String in MIN_ORDERS:
		var share: float = float(good[lot]) / total[lot]
		var wrong: float = 1.0 - float(good[lot + NOTHING]) / total[lot + NOTHING]
		print("   %s : %.1f %% d'ordres compris, %.1f %% de faux déclenchements" % [lot, share * 100.0, wrong * 100.0])
		check(share >= MIN_ORDERS[lot], "%s : %.1f %% d'ordres compris" % [lot, share * 100.0])
		check(wrong <= MAX_FALSE[lot], "%s : %.1f %% de faux déclenchements" % [lot, wrong * 100.0])
	var mean: float = spent / 1000.0 / count
	print("   %d phrases, %.2f ms en moyenne" % [count, mean])
	check(mean < MAX_MEAN_MS, "analyse : %.2f ms par phrase" % mean)


func _expect(text: String, id: String, who: PackedStringArray, players: PackedStringArray = PackedStringArray()) -> void:
	var got: String = _parse(text, who, players)
	check(got == id, "« %s » (%s, joueurs %s) -> %s au lieu de %s" % [text, who[0], players, got, id])


## Un pseudo quelconque n'est reconnu comme un joueur que si on donne les noms.
func _test_people() -> void:
	var players := PackedStringArray(["Zorglub", "Kévin"])
	_expect("Zorglub, viens ici", NOTHING, _names, players)
	_expect("couche-toi Zorglub", NOTHING, _names, players)
	_expect("Rex va voir Zorglub", "go_to_player", _names, players)
	_expect("Rex viens ici", "come", _names, players)


func _test_dog_names() -> void:
	_expect("Alex, attaque !", "attack", _names)
	_expect("Alex vient jouer ce soir ?", NOTHING, _names)
	for dog: String in ["Rocky", "Brume", "Max", "Loup"]:
		var who: PackedStringArray = _names.duplicate()
		who[0] = dog
		_expect("%s assis" % dog, "sit", who)
		_expect("viens ici %s" % dog, "come", who)
		_expect("%s est parti dans la cave" % dog, NOTHING, who)


func _test_addressed(tree: SceneTree) -> void:
	var listener := NpcListener.new()
	listener.names = _names
	listener.order_set = SET
	tree.root.add_child(listener)
	var lost: Array[String] = []
	listener.misunderstood.connect(func(u: Utterance) -> void: lost.append(u.text))
	for text: String in ["Rex, abracadabra", "Rex assis", "on mange quoi ce soir", "Léo, abracadabra"]:
		listener.hear(Utterance.create(text, Utterance.VOICE))
	check(lost.size() == 1 and lost[0] == "Rex, abracadabra", "adressé mais incompris : %s" % [lost])
	listener.free()
	var mixed: Utterance = Utterance.create("Rex, abracadabra. Léo, ouvre la porte", Utterance.VOICE)
	OrderParser.parse(mixed, SET, _names)
	check(mixed.with_player, "une phrase dite aussi à un joueur est signalée (jamais notée au journal)")


func _test_log() -> void:
	DirAccess.remove_absolute(LOG_PATH)
	var book := MisheardLog.new(LOG_PATH, 3)
	for text: String in ["Rex un", "Rex deux", "Rex deux", "Rex trois", "Rex quatre"]:
		book.add(Utterance.create(text, Utterance.VOICE))
	MisheardLog.new(LOG_PATH, 3).add(Utterance.create("Rex quatre", Utterance.VOICE))
	var lines: PackedStringArray = FileAccess.get_file_as_string(LOG_PATH).split("\n", false)
	check(lines == PackedStringArray(["rex deux", "rex trois", "rex quatre"]), "journal borné, sans doublon : %s" % [lines])
	DirAccess.remove_absolute(LOG_PATH)
