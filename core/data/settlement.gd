class_name Settlement
extends RefCounted
## Établissement : maison isolée, hameau ou village. Ses lots, les rues qu'il demande
## (construites par l'étape des routes) et ses points de raccordement au réseau.

enum Kind { ISOLATED, HAMLET, VILLAGE }
const KIND_NAMES: PackedStringArray = ["maison isolée", "hameau", "village"]

var id: int = 0
var kind: int = Kind.ISOLATED
var center := Vector2.ZERO
var radius: float = 12.0
var lots: Array[Lot] = []
## Rues internes demandées (polylignes x, z).
var streets: Array[PackedVector2Array] = []
## Points où une route du réseau peut se raccorder.
var anchors := PackedVector2Array()


func describe() -> String:
	return "%s #%d (%d maison%s)" % [KIND_NAMES[kind], id, lots.size(), "s" if lots.size() > 1 else ""]
