class_name BondState
extends RefCounted
## Relation avec un joueur. Données seules : BondBook les fait évoluer.

## −100..100.
var affection: float = 0.0
## 0..100.
var trust: float = 0.0
## 0..100 : temps passé près de lui.
var familiarity: float = 0.0
## 0..100 : soins récents, s'effacent en quelques minutes.
var care: float = 0.0
## Planchers acquis, vers lesquels l'oubli ramène affection et confiance.
var floor: float = 0.0
var trust_floor: float = 0.0
## Soin -> répétitions non oubliées.
var repeats: Dictionary[StringName, float] = {}
## Rang du palier dans CompanionDef.levels.
var level: int = 0
## Secondes depuis le dernier contact.
var absent: float = 0.0
## Secondes passées tout près depuis le dernier soin de présence.
var presence: float = 0.0


func to_dict() -> Dictionary:
	return {
		"affection": affection, "trust": trust, "familiarity": familiarity, "care": care,
		"floor": floor, "trust_floor": trust_floor, "level": level,
	}
