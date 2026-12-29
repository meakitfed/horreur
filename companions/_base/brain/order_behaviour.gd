class_name OrderBehaviour
extends Behaviour
## Base des comportements qui exécutent un ordre : possibles seulement quand une règle les désigne.


func score() -> float:
	return 1.0 if mind.rule != null and mind.rule.behaviour == def.id else 0.0


## Celui qui a donné l'ordre (null s'il n'est plus là).
func speaker() -> Node3D:
	return mind.player_of(mind.order.utterance.peer) if mind.order != null else null


## Paramètre de la règle de l'ordre, à défaut celui du comportement.
func rp(key: StringName, default: Variant) -> Variant:
	return mind.rule.params.get(key, p(key, default)) if mind.rule != null else p(key, default)


func exit() -> void:
	body.pose(&"")


## Impossible (rien trouvé, rien visé) : il le montre comme un refus.
func give_up() -> bool:
	mind.refusal = mind.order
	return false
