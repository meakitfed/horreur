class_name HeatSourceComponent
extends ItemComponent
## Source de chaleur (réchaud) : outil des recettes de cuisson (phase 3, tag heat_source).

## Durée d'utilisation avant épuisement (s ; 0 = illimitée).
@export var fuel_seconds: float = 0.0
## Multiplicateur de vitesse des recettes qui l'utilisent.
@export var speed: float = 1.0
