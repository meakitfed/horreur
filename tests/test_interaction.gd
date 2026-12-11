extends TestCase
## Système d'interaction : un rayon (InteractionRay) sous la caméra d'un personnage vise un corps
## porteur d'un Interactable ; invite affichée avec le verbe, appel sur l'action « interact »,
## rien hors de portée, derrière un mur (couche 1) ou si l'objet est désactivé ; le joueur
## (player.tscn) porte bien le rayon.


func run(tree: SceneTree) -> void:
	check(InputMap.has_action(&"interact"), "action « interact » absente")
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var user := CharacterBody3D.new()
	var user_shape := CollisionShape3D.new()
	user_shape.shape = CapsuleShape3D.new()
	user.add_child(user_shape)
	scene.add_child(user)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.6, 0.0)
	user.add_child(cam)
	var ray := InteractionRay.new()
	cam.add_child(ray)

	var body := StaticBody3D.new()
	body.collision_layer = Interactable.LAYER
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 0.3, 0.1)
	cs.shape = box
	body.add_child(cs)
	var it := Interactable.new()
	it.prompt = "Allumer"
	body.add_child(it)
	body.position = Vector3(0.0, 1.6, -1.5)
	scene.add_child(body)
	var calls: Array[Node3D] = []
	it.interacted.connect(func(by: Node3D) -> void: calls.append(by))

	await physics_frames(tree, 3)
	check(ray.target == it, "objet visé non détecté")
	check(ray.prompt != null and ray.prompt.is_shown() and ray.prompt.label.text.contains("Allumer"), "invite absente ou sans verbe")
	await _press(tree)
	check(calls.size() == 1 and calls[0] == user, "interact non appelé (ou mauvais auteur) : %d appel(s)" % calls.size())

	# Hors de portée.
	body.position.z = -3.0
	await physics_frames(tree, 3)
	check(ray.target == null and not ray.prompt.is_shown(), "objet visé hors de portée")
	await _press(tree)
	check(calls.size() == 1, "interaction hors de portée")

	# Derrière un mur (couche 1).
	body.position.z = -1.5
	var wall := StaticBody3D.new()
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(2.0, 2.0, 0.1)
	wcs.shape = wbox
	wall.add_child(wcs)
	wall.position = Vector3(0.0, 1.6, -0.8)
	scene.add_child(wall)
	await physics_frames(tree, 3)
	check(ray.target == null, "objet visé à travers un mur")
	wall.queue_free()
	await physics_frames(tree, 3)
	check(ray.target == it, "objet non retrouvé après retrait du mur")

	# Désactivé.
	it.enabled = false
	await physics_frames(tree, 3)
	check(ray.target == null, "objet désactivé encore visé")
	await _press(tree)
	check(calls.size() == 1, "interaction avec un objet désactivé")

	# Le joueur porte le rayon sous sa caméra.
	var player: Node = (load("res://player/player.tscn") as PackedScene).instantiate()
	check(player.get_node_or_null("Head/Camera3D/InteractionRay") is InteractionRay, "player.tscn sans InteractionRay")
	player.free()
	scene.queue_free()
	await tree.process_frame


func _press(tree: SceneTree) -> void:
	Input.action_press(&"interact")
	await physics_frames(tree, 2)
	Input.action_release(&"interact")
	await physics_frames(tree, 2)
