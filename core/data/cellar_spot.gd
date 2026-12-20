class_name CellarSpot
extends RefCounted
## Point d'accès à la cave d'une maison (monde) : sur le palier devant la trappe vers la mine
## (dans la cave) si elle est reliée, sinon en haut de l'escalier du sous-sol, au rez-de-chaussée.
## Rempli par l'étape houses (ctx.cellars) ; lu par le raccourci de debug CellarTour.

## Pieds du joueur (monde).
var position := Vector3.ZERO
## rotation.y du joueur pour regarder la trappe ou la descente (le joueur regarde son -Z local).
var yaw: float = 0.0
## Vrai si la cave a une trappe vers la mine.
var mine: bool = false
var house_seed: int = 0
