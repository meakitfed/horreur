class_name BarricadeComponent
extends ItemComponent
## Barricade posée sur la porte d'entrée d'un abri (phase 4).

## Durée de pose (s ; 0 = tuning.barricade_seconds).
@export var seconds: float = 0.0
## Solidité (coups encaissés avant de céder).
@export var strength: float = 100.0
