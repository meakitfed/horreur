class_name OrderIndex
extends RefCounted
## Ce qu'on tire une fois pour toutes d'un OrderSet et de son lexique : mots connus, mots de commande par leur
## son, phrases d'exemple préparées pour OrderSimilarity, listes du lexique réunies en motifs. En cache.

## Un exemple prêt à comparer.
class Phrase:
	var def: OrderDef
	var sound: String
	var stems: PackedStringArray
	var weight: float
	var negative: bool
	## L'exemple nomme le PNJ, ou lui dit un mot doux : sans lui, il ne prouve rien (« merci »).
	var needs_call: bool

static var _of: Dictionary[OrderSet, OrderIndex] = {}

## Mots qu'on ne corrige pas : lexique, motifs, exemples.
var known: Dictionary[String, bool] = {}
## Ceux d'entre eux qu'on dit vraiment (lexique, exemples) : jamais le nom du PNJ mal entendu.
var ordinary: Dictionary[String, bool] = {}
## Mots des exemples -> nombre d'emplois.
var commands: Dictionary[String, int] = {}
## Son -> mot de commande le plus employé.
var english: Dictionary[String, bool] = {}
var by_sound: Dictionary[String, String] = {}
## Racines des mots connus d'au moins cinq lettres.
var known_stems: Dictionary[String, bool] = {}
var first_names: Dictionary[String, bool] = {}
var phrases: Array[Phrase] = []
## Racine -> rareté dans les exemples (un mot propre à un ordre pèse plus que « le »).
var rarity: Dictionary[String, float] = {}
var rarity_unknown: float = 1.0
## Mots corrigés (WordRepair) : le même mot revient sans cesse.
var repaired: Dictionary[String, String] = {}
## Mots sans poids : ceux de l'ordre et les mots jetés du lexique ; puis avec les débuts de demande.
var fillers := PackedStringArray()
var openers: RegEx
var story: RegEx
var people: RegEx
var correction: RegEx
var joiner: RegEx
var edges: RegEx
var padding: RegEx


static func of(set: OrderSet) -> OrderIndex:
	if not _of.has(set):
		_of[set] = OrderIndex.new(set)
	return _of[set]


func _init(set: OrderSet) -> void:
	var lex: FrenchLexicon = set.tuning.lexicon
	for w: String in lex.common.replace("\n", " ").split(" ", false):
		known[w] = true
		ordinary[w] = true
	for w: String in lex.first_names.replace("\n", " ").split(" ", false):
		first_names[w] = true
	for w: String in lex.english.split(" ", false):
		english[w] = true
	fillers = set.fillers + lex.interjections
	openers = OrderGrammar.regex("(?:^| )(?:%s) $" % "|".join(lex.object_openers))
	story = OrderGrammar.regex("^ (?:%s)(?: |$)" % "|".join(lex.story_openers))
	people = OrderGrammar.regex("(?<![\\w@])(?<!\\b(?:le|un|ce|la|de|du) )(?:%s)(?![\\w@])" % "|".join(lex.people))
	correction = OrderGrammar.regex("(?<![\\w@])(?:%s)(?![\\w@])" % "|".join(lex.corrections))
	joiner = OrderGrammar.regex(" (?:%s) (?=\\S)" % "|".join(lex.joiners))
	padding = OrderGrammar.regex("(?<![\\w@])(?:%s)(?![\\w@])" % "|".join(lex.padding))
	edges = OrderGrammar.regex("^(?:(?:%s)(?: |$))+|(?: (?:%s))+$" % ["|".join(lex.interjections), "|".join(lex.interjections)])
	for def: OrderDef in set.orders:
		_learn(def, TextNormalizer.fold(set.example_name))
	for text: String in set.counter_examples:
		_know(text)
	for w: String in ordinary:
		if w.length() >= 5:
			known_stems[stems(w)[0]] = true
	_weigh()


func _learn(def: OrderDef, example_name: String) -> void:
	for p: String in def.patterns + def.named_patterns + def.person_patterns:
		for m: RegExMatch in OrderGrammar.regex("(?<![\\w\\\\?])[a-z]{3,}").search_all(p):
			known[m.get_string()] = true
	for text: String in def.counter_examples:
		_know(text)
	for group: StringName in def.word_groups:
		for w: String in def.word_groups[group]:
			known[w] = true
	var open: bool = def.kind == OrderDef.Kind.NAMING or def.target == OrderDef.Target.PLAYER
	for text: String in def.examples:
		var words: PackedStringArray = TextNormalizer.clean(text).split(" ", false)
		var kept := PackedStringArray()
		for w: String in words:
			if FuzzyName.is_like(w, example_name) or first_names.has(w):
				continue
			if not open or known.has(w):
				kept.append(w)
				commands[w] = commands.get(w, 0) + 1
				known[w] = true
				ordinary[w] = true
		if not open and not kept.is_empty():
			var ph := Phrase.new()
			ph.def = def
			var bare: String = strip(" ".join(kept))
			ph.needs_call = kept.size() < words.size() or bare != " ".join(kept)
			ph.sound = FrenchSound.of(bare)
			ph.stems = stems(bare)
			ph.negative = is_negative(bare)
			if ph.sound.length() >= 3:
				phrases.append(ph)


func _know(text: String) -> void:
	for w: String in TextNormalizer.fold(text).split(" ", false):
		if not first_names.has(w):
			known[w] = true


func _weigh() -> void:
	for w: String in commands:
		var s: String = FrenchSound.word(w)
		if s.length() >= 2 and not english.has(w) and commands[w] > commands.get(by_sound.get(s, ""), 0):
			by_sound[s] = w
	var uses: Dictionary[String, Dictionary] = {}
	for ph: Phrase in phrases:
		for s: String in ph.stems:
			if not uses.has(s):
				uses[s] = {}
			uses[s][ph.def] = true
	rarity_unknown = 0.6
	for s: String in uses:
		rarity[s] = 1.0 / (1.0 + 0.5 * (uses[s].size() - 1))
	for ph: Phrase in phrases:
		ph.weight = weigh(ph.stems)


func weigh(list: PackedStringArray) -> float:
	var sum: float = 0.0
	for s: String in list:
		sum += rarity.get(s, rarity_unknown)
	return sum


## Phrase sans les mots jetés de ses deux bouts (« allez, viens mon grand » -> « viens »).
func strip(text: String) -> String:
	var bare: String = edges.sub(text, "", true).strip_edges()
	return bare if not bare.is_empty() else text


## Rien que des mots jetés autour du nom du PNJ : « allez Rex ».
func is_bare(masked: String) -> bool:
	return edges.sub(OrderGrammar.regex(" *@[@ ]*").sub(masked, " ", true).strip_edges(), "", true).strip_edges().is_empty()


## « approche pas » ne ressemble pas à « approche ».
static func is_negative(text: String) -> bool:
	return OrderGrammar.regex("(?:^| )(?:pas|plus|jamais)(?: |$)").search(text) != null


## Racines des mots, sans doublon ; les mots d'une ou deux lettres ne disent rien.
static func stems(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w: String in text.split(" ", false):
		if w.length() < 3 or w.contains("@"):
			continue
		var s: String = w
		for end: String in ["er", "ez", "es", "e", "s", "t", "r"]:
			if s.length() - end.length() >= 3 and s.ends_with(end):
				s = s.left(-end.length())
				break
		if not out.has(s):
			out.append(s)
	return out
