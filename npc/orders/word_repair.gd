class_name WordRepair
extends RefCounted
## Corrige, mot à mot, ce que la reconnaissance vocale a mal écrit : mot inconnu qui sonne comme un mot de
## commande (« attak »), mots collés (« vachercher », « Rexassis »). Un mot connu n'est jamais touché.

const CACHE_MAX := 2048
const MAX_PIECES := 4
## Mots d'une lettre permis dans un collage.
const LETTERS := "atl"


## Recolle les mots coupés en deux : « sur veille », « de bout », « a taque ».
static func join(clean: String, index: OrderIndex) -> String:
	var out := PackedStringArray()
	for w: String in clean.split(" ", false):
		var whole: String = (out[-1] + w) if not out.is_empty() else ""
		if whole.length() >= 5 and index.commands.has(whole):
			out[-1] = whole
		elif whole.length() >= 5 and not index.known.has(w) and not index.known.has(whole) and index.by_sound.has(FrenchSound.word(whole)):
			out[-1] = index.by_sound[FrenchSound.word(whole)]
		else:
			out.append(w)
	return " ".join(out)


static func repair(word: String, index: OrderIndex, names: PackedStringArray) -> String:
	if index.known.has(word) or index.first_names.has(word) or word.length() < 3:
		return word
	var key: String = word + "|" + "|".join(names)
	if not index.repaired.has(key):
		if index.repaired.size() >= CACHE_MAX:
			index.repaired.clear()
		index.repaired[key] = _repair(word, index, names)
	return index.repaired[key]


static func _repair(word: String, index: OrderIndex, names: PackedStringArray) -> String:
	# « poussez » : dit à plusieurs, à garder tel quel.
	if word.ends_with("ez"):
		return word
	var sound: String = FrenchSound.word(word)
	if sound.length() >= 2 and index.by_sound.has(sound):
		return index.by_sound[sound]
	if word.length() < 4:
		return word
	# « appeler » : une autre forme d'un mot connu, pas un collage.
	for s: String in OrderIndex.stems(word):
		if index.known_stems.has(s):
			return word
	var folded := PackedStringArray()
	for n: String in names:
		folded.append(TextNormalizer.fold(n))
	var best := PackedStringArray()
	_split(word, index, folded, PackedStringArray(), best)
	# « médocs » n'est pas « me doc » : il faut au moins un vrai mot.
	return " ".join(best) if best.size() > 1 and (_longest(best) >= 4 or word.length() <= 5) else word


## Découpage en le moins de morceaux possible, chacun étant un nom ou un mot de commande (écrit ou au son).
static func _split(rest: String, index: OrderIndex, names: PackedStringArray, done: PackedStringArray, best: PackedStringArray) -> void:
	if rest.is_empty():
		if best.is_empty() or done.size() < best.size() or (done.size() == best.size() and _longest(done) > _longest(best)):
			best.clear()
			best.append_array(done)
		return
	if done.size() >= (MAX_PIECES if best.is_empty() else best.size()):
		return
	for size: int in range(rest.length(), 0, -1):
		if size == 1 and not done.is_empty():
			return
		var piece: String = _piece(rest.left(size), index, names)
		if not piece.is_empty():
			_split(rest.substr(size), index, names, done + PackedStringArray([piece]), best)


## « tassis » : « t assis » plutôt que « ta is ».
static func _longest(pieces: PackedStringArray) -> int:
	var size: int = 0
	for p: String in pieces:
		size = maxi(size, p.length())
	return size


static func _piece(part: String, index: OrderIndex, names: PackedStringArray) -> String:
	# « rest » n'est pas « re-st » : un mot court ne se coupe qu'en mots bien écrits.
	if part.length() == 1:
		return part if part in LETTERS else ""
	if names.has(part) or (index.commands.has(part) and not index.english.has(part)):
		return part
	var found: String = index.by_sound.get(FrenchSound.word(part), "")
	return found if not found.is_empty() and (found[0] == part[0] or found[0] + part[0] in ["cs", "sc"]) else ""
