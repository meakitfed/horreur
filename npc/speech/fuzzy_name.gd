class_name FuzzyName
extends RefCounted
## Retrouve un nom (« Rex », « le chien ») dans une phrase normalisée, même mal transcrit
## (« recs », « Rexe », « roquie » pour Rocky). Du plus sûr au moins sûr : mot exact, même son (clé
## phonétique française simple), puis quelques lettres d'écart selon la longueur du nom.

const NOT_FOUND := Vector2i(-1, -1)
## Mots trop courants pour être un nom mal transcrit (le nom exact passe toujours).
const COMMON: Dictionary[String, bool] = {
	"a": true, "ai": true, "allez": true, "aller": true, "as": true, "assis": true, "attaque": true, "attends": true,
	"au": true, "avec": true, "beau": true, "belle": true, "bien": true, "bon": true, "bonne": true, "bouge": true,
	"ca": true, "ce": true, "cherche": true, "chien": true, "chier": true, "chiens": true, "chut": true, "couche": true, "dans": true, "de": true,
	"debout": true, "des": true, "donne": true, "du": true, "elle": true, "en": true, "est": true, "et": true,
	"fait": true, "fais": true, "garde": true, "gentil": true, "grand": true, "ici": true, "il": true, "j": true,
	"je": true, "la": true, "lache": true, "le": true, "les": true, "lui": true, "lune": true, "ma": true,
	"mais": true, "me": true, "mes": true, "mien": true, "moi": true, "mon": true, "mort": true, "nous": true, "non": true,
	"on": true, "ou": true, "oui": true, "par": true, "pas": true, "patte": true, "plus": true, "pour": true,
	"porte": true, "quand": true, "que": true, "qui": true, "quoi": true, "reste": true, "reviens": true,
	"rien": true, "roule": true, "sa": true, "se": true, "ses": true, "si": true, "sit": true, "son": true,
	"stop": true, "suis": true, "sur": true, "ta": true, "te": true, "tes": true, "toi": true, "ton": true,
	"tout": true, "tu": true, "un": true, "une": true, "va": true, "vas": true, "vers": true, "viens": true,
	"vient": true, "vite": true, "voir": true, "vous": true, "y": true,
}
const EXACT := 3
const SOUND := 2
const NEAR := 1
## Écart de longueur au-delà duquel deux mots ne peuvent pas sonner pareil.
const MAX_LENGTH_GAP := 3
const CACHE_MAX := 1024

static var _sounds: Dictionary[String, String] = {}


## Début et fin (exclue) du nom dans la phrase normalisée ; (-1, -1) s'il n'y est pas.
## `ordinary` : autres mots courants, qui ne sont pas un nom mal transcrit (« toutes » n'est pas « toutou »).
static func find(clean: String, names: PackedStringArray, ordinary: Dictionary[String, bool] = {}) -> Vector2i:
	var words: PackedStringArray = clean.split(" ", false)
	var starts := PackedInt32Array()
	var at: int = 0
	for w: String in words:
		at = clean.find(w, at)
		starts.append(at)
		at += w.length()
	var best: Vector2i = NOT_FOUND
	var best_score: int = 0
	for raw: String in names:
		var name: String = TextNormalizer.fold(raw)
		if name.is_empty():
			continue
		var size: int = name.split(" ").size()
		for i: int in words.size():
			# Un nom d'un seul mot peut avoir été coupé en deux par la reconnaissance (« ro ki »).
			for n: int in ([1, 2] if size == 1 else [size]) as Array[int]:
				if i + n > words.size():
					continue
				var heard: String = " ".join(words.slice(i, i + n))
				var q: int = 0 if heard != name and ordinary.has(heard) else _quality(heard, name, n != size)
				var score: int = q * 1000 + heard.length()
				if q > 0 and score > best_score:
					best_score = score
					best = Vector2i(starts[i], starts[i + n - 1] + words[i + n - 1].length())
	return best


## Indice du nom qui ressemble le plus au mot entendu, -1 si aucun (« va voir Paul » -> joueur).
static func best(word: String, names: PackedStringArray) -> int:
	var found: int = -1
	var top: int = 0
	for i: int in names.size():
		var q: int = _quality(TextNormalizer.fold(word), TextNormalizer.fold(names[i]), false)
		if q > top:
			top = q
			found = i
	return found


## Le mot entendu vaut-il ce nom, exact ou mal transcrit ?
static func is_like(word: String, name: String) -> bool:
	return _quality(word, TextNormalizer.fold(name), false) > 0


## Son approché d'un mot (français simplifié, fin muette ôtée).
static func phonetic(word: String) -> String:
	if not _sounds.has(word):
		if _sounds.size() >= CACHE_MAX:
			_sounds.clear()
		_sounds[word] = _sound_of(word)
	return _sounds[word]


static func _sound_of(word: String) -> String:
	var s: String = word.replace(" ", "").replace("ph", "f").replace("sch", "ch").replace("ch", "%")
	for pair: Array in [["wr", "r"], ["qu", "k"], ["gue", "ge"], ["gui", "gi"], ["eau", "o"], ["au", "o"], ["ai", "e"], ["ei", "e"],
			["ey", "i"], ["ce", "se"], ["ci", "si"], ["cy", "si"], ["ck", "k"], ["c", "k"], ["q", "k"], ["x", "ks"],
			["y", "i"], ["ie", "i"], ["w", "v"], ["z", "s"], ["h", ""], ["ou", "u"], ["oo", "u"]]:
		s = s.replace(pair[0], pair[1])
	var out: String = ""
	for c: String in s:
		if not out.ends_with(c):
			out += c
	while out.length() > 2 and out[-1] in "estdp":
		out = out.left(-1)
	return out


static func _quality(heard: String, name: String, joined: bool) -> int:
	if heard.is_empty() or name.is_empty() or heard.contains("@"):
		return 0
	if heard == name:
		return EXACT
	if COMMON.has(heard) or absi(heard.length() - name.length()) > MAX_LENGTH_GAP:
		return 0
	var a: String = phonetic(heard)
	var b: String = phonetic(name)
	if a == b and (not joined or b.length() >= 4):
		return SOUND
	if joined or a.is_empty() or b.is_empty() or a[0] != b[0]:
		return 0
	var allowed: int = 0 if name.length() <= 3 or name.contains(" ") else (1 if name.length() <= 5 else 2)
	return NEAR if allowed > 0 and (_distance(heard, name) <= allowed or _distance(a, b) < allowed) else 0


## Distance d'édition (Levenshtein).
static func _distance(a: String, b: String) -> int:
	var row := PackedInt32Array(range(b.length() + 1))
	for i: int in a.length():
		var diagonal: int = row[0]
		row[0] = i + 1
		for j: int in b.length():
			var up: int = row[j + 1]
			row[j + 1] = mini(mini(up, row[j]) + 1, diagonal + (0 if a[i] == b[j] else 1))
			diagonal = up
	return row[b.length()]
