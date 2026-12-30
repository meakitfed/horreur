class_name OrderSet
extends Resource
## Tout ce que comprend une espèce de PNJ, et les réglages de confiance communs.

@export var orders: Array[OrderDef] = []
## Compréhension : lexique, seuils de ressemblance (commun à tous les PNJ).
@export var tuning: OrderTuning
## Nom du PNJ employé dans les exemples.
@export var example_name: String = "Rex"

@export_group("Confiance")
## En dessous, l'intention n'est pas rendue.
@export_range(0.0, 1.0) var min_confidence: float = 0.35
## Facteur d'une phrase qui n'est pas adressée par le nom.
@export_range(0.0, 1.0) var unnamed_factor: float = 0.7
## Part de confiance gardée par une phrase nommée, même noyée dans le reste.
@export_range(0.0, 1.0) var named_floor: float = 0.35
## Ordre au milieu d'une question sans le nom (« tu viens ? » : dit à un joueur).
@export_range(0.0, 1.0) var question_factor: float = 0.5
## Fiabilité selon le nombre de mots reconnus : un, deux, trois et plus.
@export var word_count_precision: PackedFloat32Array = PackedFloat32Array([0.85, 0.95, 1.0])

@export_group("Ton")
@export var soft_words: PackedStringArray = PackedStringArray()
@export var harsh_words: PackedStringArray = PackedStringArray()
@export var soft_tone: float = 0.25
@export var harsh_tone: float = -0.5
## Dit fort : le ton est multiplié.
@export var loud_tone: float = 1.3

@export_group("Phrase")
## Mots sans poids autour d'un ordre (« allez », « mon grand », « maintenant ») : expressions régulières.
@export var fillers: PackedStringArray = PackedStringArray()
## Conversations ordinaires entre joueurs : aucune ne doit donner d'ordre (tests).
@export var counter_examples: PackedStringArray = PackedStringArray()


func find(id: StringName) -> OrderDef:
	for d: OrderDef in orders:
		if d.id == id:
			return d
	return null
