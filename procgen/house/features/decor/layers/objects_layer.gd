extends DecorLayer
## Petits objets en couches : règles du décor de la pièce (RoomDecor.rules : plateaux, sol, murs),
## puis celles de son histoire (DecorStory.rules : repas abandonné, tiroirs arrachés, jouets...).


func id() -> StringName:
	return &"objects"


func plan_room(job: DecorJob) -> void:
	var rng: RandomNumberGenerator = job.rng_for(id())
	for rule: DecorRule in job.decor.rules:
		job.apply(rule, rng)
	if job.story != null:
		for rule: DecorRule in job.story.rules:
			job.apply(rule, rng)
