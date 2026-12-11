extends TestCase
## Collisions de la végétation streamées (VegetationCollision) : tout en place pendant la
## génération, puis seules les régions proches d'une caméra ou d'un joueur restent dans l'arbre.


func run(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var ctx: GenContext = await GenPipeline.run(1, root, tree)
	var streamer: VegetationCollision = root.get_node_or_null("Vegetation/CollisionStreamer") as VegetationCollision
	check(streamer != null, "pas de CollisionStreamer sous la végétation")
	if streamer == null:
		root.queue_free()
		return
	var total: int = streamer.body_count()
	check(total > 0, "aucun corps de collision de végétation")
	# Génération finie, cible pas encore évaluée : tout est encore en place.
	check(streamer.active_count() == total, "corps retirés avant la première évaluation")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.global_position = ctx.spawn.origin + Vector3.UP * 1.6
	streamer.update()
	var near: int = streamer.active_count()
	check(near > 0 and near < total, "streaming : %d corps actifs sur %d" % [near, total])
	# Loin de tout (hors carte) : tout sort ; retour : les mêmes reviennent.
	cam.global_position = Vector3(5000.0, 0.0, 5000.0)
	streamer.update()
	check(streamer.active_count() == 0, "corps restés loin de la cible")
	cam.global_position = ctx.spawn.origin + Vector3.UP * 1.6
	streamer.update()
	check(streamer.active_count() == near, "corps non revenus à l'approche")
	print("végétation : %d corps de collision, %d actifs à l'apparition" % [total, near])
	root.queue_free()
	await tree.process_frame
