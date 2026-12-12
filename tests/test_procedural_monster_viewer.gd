extends TestCase
## Visionneuse de monstres procéduraux : instanciable en headless, toutes les commandes marchent.

const SCENE := "res://monsters/procedural/viewer/monster_viewer.tscn"


func run(tree: SceneTree) -> void:
	var packed: PackedScene = load(SCENE)
	check(packed != null, "scène de visionneuse introuvable")
	if packed == null:
		return
	var viewer: PMMonsterViewer = packed.instantiate() as PMMonsterViewer
	check(viewer != null, "racine de la visionneuse inattendue")
	if viewer == null:
		return
	tree.root.add_child(viewer)
	await _frames(tree, 30)
	check(viewer.monsters.size() >= 1, "aucun monstre affiché")
	check(not viewer.ui.info.text.is_empty(), "panneau vide")
	var first: int = viewer.monsters[0].genome.seed_id
	var cmds: Array[StringName] = [&"next", &"next", &"prev", &"mutate", &"cross", &"lamp", &"attack",
			&"noise", &"group", &"sound", &"sound", &"lamp", &"next"]
	for cmd: StringName in cmds:
		viewer.run_command(cmd)
		await _frames(tree, 20)
		check(not viewer.monsters.is_empty(), "plus de monstre après « %s »" % cmd)
	viewer.run_command(&"group")
	await _frames(tree, 60)
	check(viewer.monsters.size() >= 3, "le groupe n'a pas 3 monstres")
	check(viewer.ui.info.text.contains("Relations"), "relations absentes du panneau")
	# Graine saisie : même graine -> même nom.
	viewer.ui.seed_entered.emit(first)
	await _frames(tree, 5)
	check(viewer.monsters[0].genome.seed_id == first, "la graine saisie n'est pas affichée")
	# Swarm : un monstre « Essaim » vient en nuée.
	for s: int in 400:
		if PMPhenotypeBuilder.build(PMGenome.from_seed(s)).has_fx(&"swarm"):
			viewer.ui.seed_entered.emit(s)
			break
	await _frames(tree, 10)
	check(viewer.monsters.size() > 3, "l'essaim n'apparaît pas en nuée")
	viewer.queue_free()
	await _frames(tree, 2)


func _frames(tree: SceneTree, n: int) -> void:
	for i: int in n:
		await tree.process_frame
