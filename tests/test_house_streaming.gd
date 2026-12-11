extends TestCase
## Streaming du détail des maisons (HouseStreamer) : structure et collisions toujours présentes,
## détail chargé à l'approche (< load_distance), gardé dans la bande d'hystérésis, déchargé au-delà
## de unload_distance ; une maison à la fois, par tranches de temps ; le détail rechargé est le même.


func run(tree: SceneTree) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var streamer := HouseStreamer.new()
	streamer.check_interval = 0.0
	var target := Node3D.new()
	scene.add_child(target)
	target.position = Vector3(30.0, 0.0, 400.0)
	streamer.target = target
	scene.add_child(streamer)
	var houses: Array[ProceduralHouse] = []
	for i: int in 3:
		var h := ProceduralHouse.new()
		h.house_seed = 40 + i
		h.build_on_ready = false
		streamer.add_house(h)
		h.position = Vector3(i * 30.0, 0.0, 0.0)
		scene.add_child(h)
		await h.rebuild_async(func() -> void: await tree.process_frame)
		houses.append(h)
		check(h.get_node_or_null("Generated") != null and not h.detail_loaded, "maison %d : structure absente ou détail chargé d'emblée" % i)
		check(h.find_child("PropCollision", true, false) != null, "maison %d : collisions des meubles absentes sans détail" % i)
	# Loin de tout : rien.
	await physics_frames(tree, 5)
	for h: ProceduralHouse in houses:
		check(not h.detail_loaded, "détail chargé loin de tout")
	# Entrée dans la zone : toutes à moins de 45 m du bord.
	target.position = Vector3(30.0, 0.0, 20.0)
	var ok: bool = await wait_real(tree, func() -> bool: return houses.all(func(h: ProceduralHouse) -> bool: return h.detail_loaded), 20.0)
	check(ok, "détail non chargé à l'approche")
	check(streamer.loads == 3, "%d chargements pour 3 maisons" % streamer.loads)
	var sig: String = _detail(houses[1])
	check(houses[1].get_node("Detail").find_children("*", "Decal", true, false).size() > 0 or houses[1].ctx.props.size() > 0, "détail vide")
	# Bande d'hystérésis (entre 45 et 60 m du bord de la maison du milieu) : rien ne bouge.
	var b: Rect2 = houses[1].plan.bounds()
	target.position = Vector3(30.0, 0.0, b.end.y + 52.0)
	await physics_frames(tree, 10)
	check(houses[1].detail_loaded and streamer.unloads == 0, "détail déchargé dans la bande d'hystérésis")
	# Sortie de zone.
	target.position = Vector3(30.0, 0.0, b.end.y + 90.0)
	await physics_frames(tree, 5)
	for h: ProceduralHouse in houses:
		check(not h.detail_loaded and h.get_node_or_null("Detail") == null, "détail gardé hors zone")
		check(h.find_child("PropCollision", true, false) != null, "collisions retirées avec le détail")
	# Retour : même détail.
	target.position = Vector3(30.0, 0.0, 0.0)
	ok = await wait_real(tree, func() -> bool: return houses[1].detail_loaded, 20.0)
	check(ok and _detail(houses[1]) == sig, "détail rechargé différent")
	scene.queue_free()
	await tree.process_frame


func _detail(h: ProceduralHouse) -> String:
	var parts: PackedStringArray = []
	for n: Node in h.get_node("Detail").find_children("*", "", true, false):
		parts.append("%s %s" % [n.name, (n as Node3D).transform if n is Node3D else ""])
	return "|".join(parts)
