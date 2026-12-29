class_name OrderGrammar
extends RefCounted
## Règles du français communes à tous les ordres : distingue « assis ! » de « on est assis », « reste » de
## « il reste » ou « le reste », « viens » de « viens pas ». Travaille autour d'un motif trouvé.

## Quelqu'un d'autre fait l'action : « je viens », « on va se coucher », « il s'est assis ».
const SUBJECT := "(?:^| )(?:je|j|on|il|elle|ils|elles|nous|qui|ca|faut)(?: (?:te|t|me|m|se|s|l|le|la|les|lui|y|en|nous|vais|va|vont|peux|peut|veux|veut|dois|doit|faut|faudrait|suis|est|es|sont|ai|a|ont|etais|etait|fait|deja|juste|bien|tous|toutes))* $"
## Le mot n'est pas un verbe à l'impératif : « le reste », « une attaque », « de trouver », « t as trouvé ».
const NOT_COMMAND := "(?:^| )(?:le|les|un|une|des|du|au|aux|ce|cet|cette|ces|son|sa|ses|notre|votre|nos|vos|leur|leurs|quel|quelle|de|d|pour|sans|en|a|as|avez|avons|ont|est|etait|sont|es) $"
## « c'est pas bien », « pas assis » ; mais « t'inquiète pas, viens » passe.
const NOT_BEFORE := "(?:^|(?:^| )(?:est|es|etait|suis) )(?:pas|plus|jamais)(?: (?:un|une|le|la|tres|vraiment|si))? $"
const NOT_AFTER := "^ (?:pas(?! (?:boug|mal|touch|bruit|peur))|jamais|plus(?: @+)?$)"

static var _cache: Dictionary[String, RegEx] = {}
## Motifs compilés d'une liste (clé : la liste elle-même), et leur réunion pour écarter vite.
static var _lists: Dictionary[PackedStringArray, Array] = {}
static var _unions: Dictionary[PackedStringArray, RegEx] = {}


## Vrai si ce qui entoure le motif [start, end[ interdit d'y lire l'intention.
static func rejects(text: String, start: int, end: int, is_order: bool) -> bool:
	var before: String = text.left(start)
	if regex(NOT_BEFORE).search(before) != null or regex(NOT_AFTER).search(text.substr(end)) != null:
		return true
	return is_order and (regex(SUBJECT).search(before) != null or regex(NOT_COMMAND).search(before) != null)


## Expression compilée une fois.
static func regex(pattern: String) -> RegEx:
	if not _cache.has(pattern):
		_cache[pattern] = RegEx.create_from_string(pattern)
	return _cache[pattern]


## Toutes les occurrences d'une liste de motifs. Leur réunion est testée d'abord : la plupart des intentions
## sont absentes d'une phrase, une seule recherche suffit à le savoir.
static func find_all(text: String, patterns: PackedStringArray) -> Array[RegExMatch]:
	var out: Array[RegExMatch] = []
	if patterns.is_empty():
		return out
	if not _unions.has(patterns):
		var list: Array[RegEx] = []
		for p: String in patterns:
			list.append(words(p))
		_lists[patterns] = list
		_unions[patterns] = regex("(?J)(?<![\\w@])(?:%s)(?![\\w@])" % "|".join(patterns))
	if _unions[patterns].search(text) != null:
		for r: RegEx in _lists[patterns]:
			out.append_array(r.search_all(text))
	return out


## Motif en mots entiers (« @ » compris : le nom masqué est un mot).
static func words(pattern: String) -> RegEx:
	return regex("(?<![\\w@])(?:%s)(?![\\w@])" % pattern)
