class_name LookSource
extends Resource
## Source d'attention : des points du monde sur lesquels les yeux peuvent se poser un instant.
## En ajouter une : un script dans sources/ qui surcharge points(), et une ligne dans look_default.tres.

## La plus haute gagne ; à égalité, l'élément le plus près du centre du regard.
@export var priority: int = 0
## Portée (m).
@export var reach: float = 10.0


## Points visibles depuis eye. dir : direction exacte du regard ; who : le joueur qui regarde.
func points(_eye: Vector3, _dir: Vector3, _who: Node3D) -> PackedVector3Array:
	return PackedVector3Array()
