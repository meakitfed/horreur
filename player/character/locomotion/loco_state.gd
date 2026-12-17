class_name LocoState
extends Resource
## Un état du corps (debout, accroupi, chute…) : ses clips et sa façon d'y entrer. Ajouter un état :
## un .tres dans states/ + une ligne dans locomotion_default.tres (docs/personnages/LOCOMOTION.md).

@export var id: StringName
## Clip à l'arrêt, ou seul clip d'un état sans allure.
@export var clip: StringName
@export var loop: bool = true
@export var speed: float = 1.0
## Instant du clip où commence l'état (s).
@export var start: float = 0.0
## Allures de la plus lente à la plus rapide (préfixes de clips en 8 directions, GAITS de la cuisson).
@export var gaits: Array[StringName] = []
## Temps de fondu pour entrer dans l'état (s).
@export var blend_time: float = 0.25
## Les pieds se posent au sol (faux : en l'air, ni appui ni IK de terrain).
@export var grounded: bool = true
