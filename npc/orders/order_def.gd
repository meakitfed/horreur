class_name OrderDef
extends Resource
## Une intention qu'un PNJ comprend (ordre ou parole), en données. Voir OrderParser pour les règles.
## Motifs : expressions régulières sur le texte normalisé (minuscules, sans accents, sans « ne »), en mots
## entiers sans avoir à l'écrire. « @+ » : le nom du PNJ (le motif exige alors d'être nommé), sauf pour les
## cibles WORD et PLAYER, qui voient la phrase d'origine et capturent leur mot avec (?<mot>…).

enum Kind { ORDER, PRAISE, SCOLD, CALL, NAMING, AFFECTION }
enum Target { NONE, AIM, SPEAKER, PLAYER, WORD }

@export var id: StringName
@export var name: String
@export var kind: Kind = Kind.ORDER
@export var target: Target = Target.NONE
@export var patterns: PackedStringArray = PackedStringArray()
## Motifs trop vagues pour compter sans le nom du PNJ (« passe », « deux bouts »).
@export var named_patterns: PackedStringArray = PackedStringArray()
## Motifs qui ne comptent que dits fort, ou avec le nom (« non ! »).
@export var loud_patterns: PackedStringArray = PackedStringArray()
## Motifs larges dont le mot capturé doit être le nom de quelqu'un (« va réconforter Léo ») :
## les noms de personnes y sont en majuscules, (?<mot>[A-Z]+).
@export var person_patterns: PackedStringArray = PackedStringArray()
## Motifs qui, sans le nom, ne comptent que seuls dans la phrase : « attends » mais pas « attends, je cherche ».
@export var alone_patterns: PackedStringArray = PackedStringArray()
## Tournures qui annulent un motif qu'elles recouvrent (« viens de », « est assis »).
@export var excludes: PackedStringArray = PackedStringArray()
## Peut porter sur n'importe quoi (« arrête de lécher ma lampe ») : l'objet qui suit ne rend pas l'ordre douteux.
@export var any_object: bool = false
## Ne se dit pas entre joueurs (« tu me donnes la patte ? ») : une question reste un ordre.
@export var exclusive: bool = false
## À longueur égale, l'intention prioritaire gagne.
@export var priority: int = 0
## Fiabilité des motifs, 0..1 : basse pour des mots courants entre joueurs.
@export_range(0.0, 1.0) var precision: float = 1.0
## Ton de la parole : -1 dur, 1 tendre.
@export_range(-1.0, 1.0) var tone: float = 0.0
## Ignorée si le PNJ n'est pas nommé.
@export var needs_name: bool = false
## Le sifflet vaut cette intention.
@export var on_whistle: bool = false
## Mots cibles regroupés : identifiant -> synonymes normalisés (« food » : manger, viande…).
@export var word_groups: Dictionary[StringName, PackedStringArray] = {}
## Phrases qui doivent donner cette intention en premier, et phrases qui ne doivent pas la donner (tests).
@export var examples: PackedStringArray = PackedStringArray()
@export var counter_examples: PackedStringArray = PackedStringArray()


func is_order() -> bool:
	return kind == Kind.ORDER


## Identifiant du groupe du mot, ou le mot lui-même.
func canonical(word: String) -> String:
	for key: StringName in word_groups:
		if word_groups[key].has(word):
			return key
	return word
