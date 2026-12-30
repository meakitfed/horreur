class_name OrderGrammar
extends RefCounted
## Règles du français communes à tous les ordres : distingue « assis ! » de « on est assis », « reste » de
## « il reste » ou « le reste », « viens » de « viens pas ». Travaille autour d'un motif trouvé.

## Quelqu'un d'autre fait l'action : « je viens », « on va se coucher », « il s'est assis ».
const SUBJECT := "(?:^| )(?:je|j|on|il|elle|ils|elles|nous|qui|ca|faut)(?: (?:te|t|me|m|se|s|l|le|la|les|lui|y|en|nous|vais|va|vont|peux|peut|veux|veut|dois|doit|faut|faudrait|suis|est|es|sont|ai|a|ont|etais|etait|fait|deja|juste|bien|tous|toutes))* $"
const WE := "^(?:@+ )*on (?:se |s )?$"
## Le mot n'est pas un verbe à l'impératif : « le reste », « une attaque », « de trouver », « t as trouvé ».
const NOT_COMMAND := "(?:^| )(?:le|les|un|une|des|du|au|aux|ce|cet|cette|ces|son|sa|ses|notre|votre|nos|vos|leur|leurs|quel|quelle|(?<!essaie )(?<!essaye )(?<!toi )de|d|pour|sans|en|a|as|avez|avons|ont|est|etait|sont|es) $"
## « c'est pas bien », « pas assis » ; mais « t'inquiète pas, viens » passe.
const NOT_BEFORE := "(?:^|(?:^| )(?:est|es|etait|suis) )(?:pas|plus|jamais)(?: (?:un|une|le|la|tres|vraiment|si))? $"
const NOT_AFTER := "^ (?:pas(?! (?:boug|mal|touch|bruit|peur))|jamais|plus(?: @+)?$)"

## Ordre rapporté, conditionnel ou de circonstance : « il a dit reste là », « aboie si tu vois », « pendant que ».
const REPORTED := "(?:^| )(?:(?:a|ont|as|avait|faut|on|il|elle|qui|quand je|quand on) (?:pas )?(?:dit|dire|disait)|pour que|pendant qu[e ]?|parce qu[e ]?|quand|lorsque|si (?!tu (?:veux|peux))|chaque fois que|le temps que|avant que|jusqu a ce que)(?: |$)"
## L'article qui suit un verbe annonce un objet que le motif ne connaît pas : « garde la lampe ».
const OBJECT_AFTER := "^ (?!la (?:bas|dedans|dessus|dehors|haut|dessous)|l[ea] (?:chien|clebs|clebard|toutou|cabot|gros|sac a puces))(?:le|la|les|l|un|une|des|du|ton|ta|tes|mon|ma|mes|son|sa|ses|ce|cette|ces|notre|votre|leur) \\w"
const PRONOUN_END := "(?<!viens|vient|reste|assis|couche|bouge)(?<!toi|moi|par|bas|vas)(?<! va|^va) (?:le|la|les|l)$"
const AFTER_PRONOUN := "^ (?!(?:je|j|tu|t|il|elle|on|ils|et|puis|mais|avant|vite|allez|maintenant|tout|la|ici|c|ca|y|bien|fort|encore|mon|ma|s|qui|par|stp|la bas|putain|merde|bordel|doucement|pas|plus)(?: |$))\\w"

## « restez », « marchez » : dit à plusieurs joueurs. « Couchez » n'est que « couché » mal écrit.
const POLITE := "(?:^| )tu (?:peux|veux|voudrais|pourrais|vas|dois|devrais|saurais|sais)(?: |$)|(?:^| )(?:veux|peux|vas|pourrais|voudrais) tu "
const PLURAL := "(?:^| )(?!(?:allez|couchez|chez|assez|nez) )\\w{2,}ez "
## « faut le laisser dormir » : une règle générale, pas un ordre.
const RULE := "^(?:@+ )*(?:il )?(?:faut|faudrait) (?!que tu? )"

## Même au PNJ nommé : « faut le laisser dormir ». « Rex, faut te taire » passe.
const RULE_ABOUT := "^(?:@+ )*(?:il )?(?:faut|faudrait) (?:le|la|les|lui|qu il|qu elle) "

static var _cache: Dictionary[String, RegEx] = {}
## Motifs compilés d'une liste (clé : la liste elle-même), et leur réunion pour écarter vite.
static var _lists: Dictionary[PackedStringArray, Array] = {}
static var _unions: Dictionary[PackedStringArray, RegEx] = {}


## Vrai si ce qui entoure le motif [start, end[ interdit d'y lire l'intention.
## Dit au PNJ par son nom, « on » lui parle (« on attend ici, Rex »).
static func rejects(text: String, start: int, end: int, is_order: bool, named: bool = false) -> bool:
	var before: String = text.left(start)
	if regex(NOT_BEFORE).search(before) != null or regex(NOT_AFTER).search(text.substr(end)) != null:
		return true
	if is_order and regex(RULE_ABOUT if named else RULE).search(before) != null:
		return true
	if regex(REPORTED).search(before) != null:
		return true
	return is_order and ((regex(SUBJECT).search(before) != null and not (named and regex(WE).search(before) != null)) or regex(NOT_COMMAND).search(before) != null)


static func is_plural(text: String) -> bool:
	return regex(PLURAL).search(text + " ") != null


## Vrai si le verbe [start, end[ porte sur un objet que le motif n'a pas pris.
static func takes_object(text: String, start: int, end: int) -> bool:
	var after: String = text.substr(end)
	if regex(OBJECT_AFTER).search(after) != null and regex("^ (?:mon|ma) (?:grand|beau|gros|petit|loulou|belle|chien)").search(after) == null:
		return true
	return regex(PRONOUN_END).search(text.substr(start, end - start)) != null and regex(AFTER_PRONOUN).search(after) != null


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
