extends OrderBehaviour
## Lâche ce qu'il tient ; rien dans la gueule : il ne comprend pas.


func tick(_delta: float) -> bool:
	if mind.carrying == &"":
		return give_up()
	mind.drop_toy()
	mind.fulfil()
	return false
