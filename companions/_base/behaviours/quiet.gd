extends OrderBehaviour
## « Chut » : il se tait pour la durée de l'ordre, et reprend ce qu'il faisait.


func tick(_delta: float) -> bool:
	mind.silent = mind.order_time
	body.hush()
	mind.fulfil()
	return false
