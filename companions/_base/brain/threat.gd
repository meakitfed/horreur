class_name Threat
extends RefCounted
## Un monstre senti par le compagnon.

var node: Node3D
var distance: float = INF
## Vitesse (m/s) à laquelle il se rapproche du compagnon.
var approach: float = 0.0
## 0 : rien ; 1 : senti ; 2 : inquiétant ; 3 : danger immédiat.
var level: int = 0
## Joueur visé (null : aucun).
var target: Node3D
var chasing: bool = false
var grabbing: bool = false
## Étourdi ou en fuite : plus une menace pour l'instant.
var beaten: bool = false
## Sacrifice : tirage unique par poursuite.
var drawn: bool = false
var accepted: bool = false
var last := Vector3.INF
## Branché sur le début de saisie du monstre ; à débrancher quand il est oublié.
var on_grab := Callable()


func alive() -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion()


## Distance entre le monstre et sa victime.
func gap() -> float:
	return node.global_position.distance_to(target.global_position) if is_instance_valid(target) else INF
