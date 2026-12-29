class_name World
extends Node3D
## Nœud racine du monde généré : lance le pipeline et remplace l'ancien monde.

signal generated(ctx: GenContext)

var ctx: GenContext
var busy: bool = false


## Régénère tout le monde avec cette graine (coroutine : `await world.generate(s)`).
func generate(world_seed: int) -> void:
	if busy:
		return
	busy = true
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	ctx = await GenPipeline.run(world_seed, self, get_tree(), WorldLibrary.open(world_seed))
	busy = false
	generated.emit(ctx)
