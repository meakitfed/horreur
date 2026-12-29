class_name CareSituation
extends RefCounted
## Ce qu'il faut savoir du compagnon pour choisir une interaction et écrire l'invite, vu par un joueur.
## L'hôte la lit sur le compagnon ; ailleurs elle vient de l'état diffusé (CompanionCare).

enum Flag { DEAD = 1, DOWNED = 2, HURT = 4, AFRAID = 8, HUNGRY = 16, TIRED = 32 }

var name: String = ""
var flags: int = 0
## Ce qu'il porte dans la gueule (&"ball"), &"" : rien.
var carrying: StringName = &""
## Couché sur le dos.
var on_back: bool = false
## Palier du joueur (null : inconnu).
var level: BondLevel


func has(flag: Flag) -> bool:
	return flags & flag != 0


## Accepte la main de ce joueur.
func trusts() -> bool:
	return level != null and level.allows_petting
