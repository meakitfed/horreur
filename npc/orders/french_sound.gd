class_name FrenchSound
extends RefCounted
## Son approché d'un mot ou d'une phrase française, une lettre par son, pour comparer ce que la reconnaissance
## vocale a écrit avec ce qui a été dit : « à raide » et « arrête », « rat porte » et « rapporte ».
## 1, 2, 3 : voyelles nasales (in, an, on) ; S : ch ; w : oi ; les fins muettes disparaissent.

const SPECIAL: Dictionary[String, String] = {
	"ca": "sa", "est": "e", "et": "e", "es": "e", "ai": "e", "les": "le", "des": "de", "mes": "me", "tes": "te", "ses": "se",
	"ces": "se", "six": "sis", "dix": "dis", "ex": "eks", "cher": "Ser", "de": "de", "le": "le", "me": "me", "te": "te", "se": "se", "je": "je", "y": "i", "eux": "e", "chut": "Sut",
}
## Suites de lettres, de la plus longue à la plus courte. « ~ » : seulement si ni voyelle, ni n, ni m ne suit.
const GRAPHEMES: Array[Dictionary] = [
	{"ouill": "uy", "euill": "ey"},
	{"eaux": "o", "ouil": "uy", "euil": "ey", "oeil": "ey", "eill": "ey", "aill": "ay", "tion": "si3", "oin~": "w1", "ouar": "war"},
	{"eau": "o", "oeu": "e", "eil": "ey", "ail": "ay", "ill": "iy", "oin": "w1", "ien~": "i1", "ain~": "1", "ein~": "1",
		"aim~": "1", "sch": "S", "sce": "s", "sci": "si", "gue": "g", "gui": "gi", "oua": "wa"},
	{"ch": "S", "sh": "S", "ph": "f", "th": "t", "qu": "k", "ck": "k", "gn": "n", "ou": "u", "oi": "wa", "oy": "way", "au": "o",
		"ai": "e", "ay": "e", "ei": "e", "ey": "e", "eu": "e", "oe": "e", "an~": "2", "am~": "2", "en~": "2", "em~": "2",
		"on~": "3", "om~": "3", "in~": "1", "im~": "1", "un~": "1", "um~": "1", "ce": "se", "ci": "si", "cy": "si", "ge": "je",
		"gi": "ji", "wr": "r", "wa": "wa", "oa": "wa"},
	{"c": "k", "q": "k", "x": "ks", "y": "i", "w": "v", "z": "s", "h": ""},
]
## Sons que la reconnaissance confond volontiers : la substitution coûte moitié moins.
const CLOSE: Array[String] = ["bp", "dt", "gk", "vf", "jS", "sS", "ei", "ea", "eo", "12", "23", "13", "2a", "3o", "uo", "lr", "mn", "wu", "iy", "1e"]
const CACHE_MAX := 4096

static var _words: Dictionary[String, String] = {}
static var _near: Dictionary[String, bool] = {}


## Son d'une phrase normalisée, espaces et sons doublés ôtés.
static func of(text: String) -> String:
	var out: String = ""
	for w: String in text.split(" ", false):
		for c: String in word(w):
			if not out.ends_with(c):
				out += c
	return out


static func word(w: String) -> String:
	if SPECIAL.has(w):
		return SPECIAL[w]
	if not _words.has(w):
		if _words.size() >= CACHE_MAX:
			_words.clear()
		_words[w] = _encode(w)
	return _words[w]


static func _encode(w: String) -> String:
	var s: String = w
	var tail: String = ""
	var n: int = s.length()
	if n > 3 and s.ends_with("es"):
		s = s.left(-2)
	elif n > 1 and s.ends_with("e") and not s.ends_with("ee"):
		s = s.left(-1)
	elif n > 3 and (s.ends_with("er") or s.ends_with("ez")):
		s = s.left(-2)
		tail = "e"
	else:
		# Le x s'entend dans « Rex », pas dans « deux ».
		while s.length() > 2 and s[-1] in "sdtxzp" and not s[-2] + s[-1] in ["ex", "ax", "st"]:
			s = s.left(-1)
	# « garde » : le e muet ôté laisse un c ou un g doux (« place », « dégage »).
	if s.length() < n and w[s.length()] == "e" and s[-1] in "cg" and not s.ends_with("gu"):
		s = s.left(-1) + ("s" if s[-1] == "c" else "j")
	var out: String = ""
	var i: int = 0
	while i < s.length():
		var step: int = 1
		var sound: String = s[i]
		for size: int in [5, 4, 3, 2, 1]:
			if i + size > s.length():
				continue
			var part: String = s.substr(i, size)
			var table: Dictionary = GRAPHEMES[5 - size]
			var found: String = part
			if table.has(part + "~") and (i + size >= s.length() or not s[i + size] in "aeiouynm"):
				found = part + "~"
			if table.has(found):
				sound = table[found]
				step = size
				break
		for c: String in sound:
			if not out.ends_with(c):
				out += c
		i += step
	return out if out.ends_with(tail) else out + tail


## Coût pour passer du son entendu à celui attendu. Les bouts mangés de l'attendu coûtent `cut` par son ;
## s'arrête (rend INF) dès que `limit` est dépassé.
static func distance(heard: String, wanted: String, cut: float = 1.0, limit: float = INF) -> float:
	var m: int = wanted.length()
	var row := PackedFloat32Array()
	row.resize(m + 1)
	for j: int in m + 1:
		row[j] = j * cut
	for i: int in heard.length():
		var diagonal: float = row[0]
		row[0] = i + 1.0
		var least: float = row[0]
		var extra: float = 0.4 if heard[i] == "e" else 1.0  # Un « e » de trop : muet, écrit « eux » ou « et ».
		var h: String = heard[i]
		for j: int in m:
			var up: float = row[j + 1]
			var w: String = wanted[j]
			var change: float = 0.0 if h == w else (0.5 if _is_near(h, w) else 1.0)
			row[j + 1] = minf(minf(up + extra, row[j] + (0.4 if wanted[j] == "e" else 1.0)), diagonal + change)
			diagonal = up
			least = minf(least, row[j + 1])
		if least > limit:
			return INF
	var best: float = INF
	for j: int in m + 1:
		best = minf(best, row[j] + (m - j) * cut)
	return best


static func _is_near(a: String, b: String) -> bool:
	if _near.is_empty():
		for pair: String in CLOSE:
			_near[pair] = true
			_near[pair[1] + pair[0]] = true
	return _near.has(a + b)
