class_name CharacterChoice
extends RefCounted
## Personnage choisi par chaque joueur (index dans CharacterRoster), lisible sans autoload (les
## tests lancés avec -s n'en ont pas). Rempli par l'autoload CharacterSync (net/) : l'hôte tient la
## liste et la diffuse. Deux joueurs peuvent choisir le même personnage (choix volontairement simple).

## Choix du joueur de cette machine.
static var mine: int = 0
## Choix connus : id de pair -> index de personnage.
static var by_peer: Dictionary[int, int] = {}
## Incrémenté à chaque changement (les avatars s'y comparent pour se reconstruire).
static var version: int = 0


## Personnage du pair id (local : le choix de cette machine).
static func of(id: int, local: bool) -> int:
	if local:
		return mine
	return by_peer.get(id, 0)


static func set_mine(index: int) -> void:
	mine = clampi(index, 0, CharacterRoster.count() - 1)
	version += 1


static func set_all(list: Dictionary) -> void:
	by_peer.clear()
	for id: Variant in list:
		by_peer[int(id)] = clampi(int(list[id]), 0, CharacterRoster.count() - 1)
	version += 1
