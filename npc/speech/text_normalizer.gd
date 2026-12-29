class_name TextNormalizer
extends RefCounted
## Met une phrase parlée ou tapée sous une forme stable, sur laquelle travaillent les motifs d'ordres :
## « Euh… Ne bouge PAS, s'il te plaît ! » -> « bouge pas ».
## Le « ne » disparaît : le français parlé l'omet, la négation se lit sur « pas », « plus », « jamais ».

const ACCENTS: Dictionary[String, String] = {
	"à": "a", "â": "a", "ä": "a", "á": "a", "ã": "a", "å": "a", "ç": "c", "é": "e", "è": "e", "ê": "e", "ë": "e",
	"î": "i", "ï": "i", "í": "i", "ì": "i", "ñ": "n", "ô": "o", "ö": "o", "ó": "o", "ò": "o", "õ": "o",
	"ù": "u", "û": "u", "ü": "u", "ú": "u", "ÿ": "y", "ý": "y", "œ": "oe", "æ": "ae",
}
## Politesse et hésitations : retirées, elles ne changent pas le sens.
const POLITE := "s il (?:te|vous) plait|s te plait|stp|svp|please|je t en prie|je t en supplie|si tu veux bien"
const HESITATIONS := "euh+|heu+|hum+|hm+|mh+|bah|beh|ben|hein|du coup|en fait|quoi que|tu vois|genre|ne|n"

static var _cache: Dictionary[String, RegEx] = {}


## Forme normalisée complète.
static func clean(text: String) -> String:
	var s: String = fold(text)
	s = _rx("([a-z])\\1{2,}").sub(s, "$1", true)  # « viiiens » -> « viens »
	s = _rx("(?<![\\w])(?:%s)(?![\\w])" % POLITE).sub(s, " ", true)
	s = _rx("(?<![\\w])(?:%s)(?![\\w])" % HESITATIONS).sub(s, " ", true)
	s = _spaces(s)
	# Répétitions d'un à trois mots : « viens là viens là » -> « viens là ».
	return _rx("(?<!\\w)(\\w+(?: \\w+){0,2})(?: \\1(?!\\w))+").sub(s, "$1", true)


## Minuscules, sans accents, ponctuation et apostrophes changées en espaces. Garde tous les mots.
static func fold(text: String) -> String:
	var out: String = ""
	for c: String in text.to_lower():
		var code: int = c.unicode_at(0)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			out += c
		elif ACCENTS.has(c):
			out += ACCENTS[c]
		elif code < 0x300 or code > 0x36F:  # Accents combinants (texte décomposé) : ignorés.
			out += " "
	return _spaces(out)


static func _spaces(s: String) -> String:
	return " ".join(s.split(" ", false))


static func _rx(pattern: String) -> RegEx:
	if not _cache.has(pattern):
		_cache[pattern] = RegEx.create_from_string(pattern)
	return _cache[pattern]
