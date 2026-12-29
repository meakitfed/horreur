extends SceneTree
## Mesure ce que l'interpréteur d'ordres comprend du corpus de phrases parlées au chien.
## Lancer : godot --headless --path . -s res://tests/corpus/mesurer_ordres.gd
## Une phrase sur cinq du lot « dev » forme le lot « reserve ». Les phrases ratées des lots « reserve » et
## « controle » ne sont jamais montrées : ils servent de juges. « voisines » : écrit par l'auteur des motifs.

## Lot « controle » : dans son propre fichier (facultatif), à ne pas lire quand on améliore les motifs.
const CORPORA: Array[String] = ["res://tests/corpus/chien_phrases.tsv", "res://tests/corpus/chien_voisines.tsv", "res://tests/corpus/chien_controle.tsv"]
const ORDERS: String = "res://companions/dog/orders/dog_orders.tres"
const FAILURES: String = "res://build/corpus_echecs_dev.txt"
const NAMES: Array[String] = ["Rex", "le chien", "mon chien"]
const NOTHING: String = "-"
const LOTS: Array[String] = ["dev", "reserve", "voisines", "controle"]
const RESERVE_EVERY: int = 5


## Compteur de réussites d'une catégorie.
class Score:
	extends RefCounted
	var good: int = 0
	var total: int = 0

	func add(ok: bool) -> void:
		total += 1
		good += 1 if ok else 0

	func text() -> String:
		return "%4d / %4d  %5.1f %%" % [good, total, 100.0 * good / maxi(total, 1)]


# Catégorie -> { nom -> { lot -> Score } }
var _tables: Dictionary[String, Dictionary] = {"lot": {}, "id": {}, "note": {}, "échecs": {}}
var _failures: PackedStringArray = []


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	var orders: Resource = load(ORDERS)
	var start: int = Time.get_ticks_msec()
	for path: String in CORPORA:
		if FileAccess.file_exists(path) and not _read(path, orders):
			return 1
	_print_table("PAR LOT", "lot")
	_print_table("PAR ID ATTENDU (« - » = ne doit rien déclencher)", "id")
	_print_table("PAR TYPE DE DÉFAUT (une phrase peut en cumuler)", "note")
	_print_table("ÉCHECS (colonne de droite de chaque lot : nombre)", "échecs")
	_print_false_triggers()
	print("Durée : %d ms" % (Time.get_ticks_msec() - start))
	return _write_failures()


func _read(path: String, orders: Resource) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	file.get_line()  # En-tête.
	var row: int = 0
	while not file.eof_reached():
		var line: String = file.get_line()
		if line.is_empty():
			continue
		var cells: PackedStringArray = line.split("\t")
		if cells.size() != 4 or cells[0] not in LOTS:
			printerr("Ligne mal formée : ", line)
			return false
		row += 1
		if cells[0] == "dev" and row % RESERVE_EVERY == 0:
			cells[0] = "reserve"
		_measure(cells, orders, PackedStringArray(NAMES))
	return true


func _measure(cells: PackedStringArray, orders: Resource, names: PackedStringArray) -> void:
	var lot: String = cells[0]
	var expected: PackedStringArray = cells[1].split("|")
	var found: Array[Order] = OrderParser.parse(Utterance.create(cells[2], &"voice"), orders, names)
	var got: String = NOTHING if found.is_empty() else String(found[0].id)
	var ok: bool = got in expected
	_add("lot", "tout", lot, ok)
	_add("lot", "rien attendu" if expected[0] == NOTHING else "ordres au chien", lot, ok)
	_add("id", expected[0], lot, ok)
	if not ok:
		_add("échecs", "%s, %s" % ["rien compris" if got == NOTHING else ("faux" if expected[0] == NOTHING else "confondu"),
			"nommé" if FuzzyName.find(TextNormalizer.clean(cells[2]), names).x >= 0 else "sans nom"], lot, false)
	for tag: String in cells[3].split("+"):
		_add("note", tag, lot, ok)
	if not ok and lot in ["dev", "voisines"]:
		var confidence: float = 0.0 if found.is_empty() else float(found[0].confidence)
		_failures.append("%s\t%s\t%.2f\t%s\t%s" % [cells[1], got, confidence, cells[2], cells[3]])


func _add(table: String, key: String, lot: String, ok: bool) -> void:
	var rows: Dictionary = _tables[table]
	if not rows.has(key):
		rows[key] = {}
		for name: String in LOTS:
			rows[key][name] = Score.new()
	var score: Score = rows[key][lot]
	score.add(ok)


func _print_table(title: String, table: String) -> void:
	var head: String = "\n== %s ==\n%-18s" % [title, ""]
	for lot: String in LOTS:
		head += " %-24s" % lot
	print(head)
	var rows: Dictionary = _tables[table]
	for key: String in rows:
		var line: String = "%-18s" % key
		for lot: String in LOTS:
			var score: Score = rows[key][lot]
			line += " %-24s" % score.text()
		print(line)


func _print_false_triggers() -> void:
	print("\n== FAUX DÉCLENCHEMENTS ==")
	for lot: String in LOTS:
		var score: Score = _tables["id"][NOTHING][lot]
		var wrong: int = score.total - score.good
		print("%-10s %d / %d  %.1f %%" % [lot, wrong, score.total, 100.0 * wrong / maxi(score.total, 1)])


func _write_failures() -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FAILURES.get_base_dir()))
	var file: FileAccess = FileAccess.open(FAILURES, FileAccess.WRITE)
	if file == null:
		printerr("Impossible d'écrire ", FAILURES)
		return 1
	file.store_line("attendu\tobtenu\tconfiance\tphrase\tnote")
	for line: String in _failures:
		file.store_line(line)
	print("Échecs montrés (dev et voisines) : %d, écrits dans %s" % [_failures.size(), FAILURES])
	return 0
