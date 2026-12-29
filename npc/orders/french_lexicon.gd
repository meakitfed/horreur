class_name FrenchLexicon
extends Resource
## Mots français courants, communs à tous les PNJ. Un mot absent d'ici et des ordres est suspect : mal
## transcrit (WordRepair) ou prénom de quelqu'un (Vocative). Tout est normalisé (TextNormalizer.fold).

## Mots ordinaires, séparés par des espaces : jamais corrigés, jamais pris pour un prénom.
@export_multiline var common: String = ""
## Prénoms répandus : reconnus même en minuscules et en début de phrase. Pas de mots ordinaires (« Pierre »).
@export_multiline var first_names: String = ""
## Mots anglais des ordres : ils ne servent pas à recoller ou découper du français.
@export_multiline var english: String = ""
## Façons d'interpeller des joueurs sans les nommer (expressions régulières).
@export var people: PackedStringArray = PackedStringArray()
## Mots jetés autour d'une phrase, sans sens (expressions régulières).
@export var interjections: PackedStringArray = PackedStringArray()
## Mots d'appui qui s'intercalent sans rien changer (« surtout », « donc ») : ôtés.
@export var padding: PackedStringArray = PackedStringArray()
## Mots après lesquels un prénom est un complément (« va voir Léo »), pas une interpellation.
@export var object_openers: PackedStringArray = PackedStringArray()
## Mots qui, juste après un prénom, en font le sujet d'un récit (« Léo est là », « Rex a mordu »).
@export var story_openers: PackedStringArray = PackedStringArray()
## Mots par lesquels on se reprend : « assis, non, couché ».
@export var corrections: PackedStringArray = PackedStringArray()
## Mots qui ouvrent une nouvelle proposition.
@export var joiners: PackedStringArray = PackedStringArray()
## Débuts de question ou de demande qui précèdent un ordre poli (« tu peux », « je voudrais que tu »).
@export var requests: PackedStringArray = PackedStringArray()
