class_name OrderTuning
extends Resource
## Réglages de compréhension communs à tous les PNJ (order_tuning.tres). Confiances et ressemblances : 0..1.

@export var lexicon: FrenchLexicon

@export_group("Place de l'ordre")
## Part de confiance gardée par un ordre en tête de proposition, quelle que soit la suite (« reste là, je reviens »).
@export var head_floor: float = 0.8
## L'ordre porte sur autre chose que ce qu'il connaît, sans nommer le PNJ (« garde la lampe sur toi »).
@export var object_factor: float = 0.4
## Ordre précédé d'autre chose, sans nommer le PNJ (« le chien garde la porte »).
@export var buried_factor: float = 0.6
## Ordre de politesse sous forme de question (« tu peux lâcher ça ? »), sans nommer le PNJ.
@export var request_factor: float = 0.8
## Chaque ordre suivant dans la même phrase : le premier dit passe devant.
@export var later_factor: float = 0.82

@export_group("Nom mal entendu")
## Écart de son (part de la longueur) toléré quand la phrase est, par ailleurs, exactement un ordre.
@export var weak_name_gap: float = 0.4

@export_group("Ressemblance")
## Coût d'un son mangé au début ou à la fin (un son faux : 1).
@export var cut_cost: float = 0.3
## Ressemblance de son exigée, PNJ nommé ou non.
@export var sound_min: float = 0.69
@export var sound_min_unnamed: float = 0.88
## La même, quand aucun mot de la phrase n'est suspect : quasi le même son.
@export var sound_min_plain: float = 0.97
## Sons au moins, PNJ non nommé.
@export var sound_length_unnamed: int = 5
## Ressemblance des mots exigée (PNJ nommé seulement).
@export var words_min: float = 0.6
## Avance exigée sur la deuxième intention.
@export var margin: float = 0.04
## La confiance rendue est la ressemblance, multipliée par ceci.
@export var confidence: float = 0.75
