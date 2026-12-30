extends TestCase
## Portes et joueur : une porte fermée ne s'ouvre jamais parce que le joueur (groupe "player")
## marche dedans (le battant le bloque) ; elle ne s'ouvre que par l'interaction (touche E), qui
## passe sur le réseau comme un état voulu (net_set_open, rejoué tel quel : pas de bascule qui
## diverge) ; l'interrupteur et la porte annoncent leur geste ; le rayon d'interaction joue le
## geste du joueur avant d'agir.

const Ground := preload("res://tests/house_test_ground.gd")


func run(tree: SceneTree) -> void:
	await _check_player_does_not_push(tree, 7)
	await _check_ray_gesture(tree)


func _check_player_does_not_push(tree: SceneTree, s: int) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var house := ProceduralHouse.new()
	house.house_seed = s
	scene.add_child(house)
	Ground.make(scene, house.plan)
	var info: OpeningsData.DoorInfo = null
	for d: OpeningsData.DoorInfo in OpeningsData.of(house.ctx).doors:
		if d.door != null and not d.door.fixed and d.role == &"interior" and d.opening.room_b >= 0:
			info = d
			break
	check(info != null, "graine %d : aucune porte intérieure à battant" % s)
	if info == null:
		scene.queue_free()
		return
	var door: HouseDoor = info.door
	door.snap(0.0)
	var it: Interactable = Interactable.of(door)
	check(it != null and it.gesture == &"door", "la porte n'annonce pas le geste « door »")
	# Un joueur marche droit dans la porte fermée, des deux côtés.
	var walker := CharacterBody3D.new()
	walker.add_to_group(&"player")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	walker.add_child(cs)
	scene.add_child(walker)
	var o: HousePlan.Opening = info.opening
	var fp: FloorPlan = house.plan.levels[o.level]
	for dir: float in [1.0, -1.0]:
		var n := Vector3(0, 0, dir) if o.along_x else Vector3(dir, 0, 0)
		var c := Vector3(o.center, fp.floor_y + 0.02, o.line) if o.along_x else Vector3(o.line, fp.floor_y + 0.02, o.center)
		walker.global_position = house.to_global(c - n * 0.8)
		walker.velocity = Vector3.ZERO
		await physics_frames(tree, 2)
		var gn: Vector3 = house.global_transform.basis * n
		for f: int in 150:
			walker.velocity = Vector3(gn.x * 2.4, walker.velocity.y - 9.8 / 120.0, gn.z * 2.4)
			walker.move_and_slide()
			await tree.physics_frame
		check(door.angle < deg_to_rad(2.0) and door.target < 0.01, "porte ouverte par le joueur qui marche dedans (%.0f°)" % rad_to_deg(door.angle))
		var lp: Vector3 = house.to_local(walker.global_position)
		var crossed: bool = (Vector2(lp.x, lp.z) - Vector2(c.x, c.z)).dot(Vector2(n.x, n.z)) > 0.3
		check(not crossed, "le joueur a traversé la porte fermée")
	# Interaction : état voulu envoyé sur le réseau (ouvrir), idempotent.
	var route: Array = door.net_route_interact(it)
	check(route.size() == 3 and route[0] == door and route[1] == &"net_set_open" and route[2] == [true], "adresse réseau de la porte : %s" % [route])
	Interactable.request(it, walker)
	await physics_frames(tree, 240)
	check(door.angle > deg_to_rad(60.0), "porte non ouverte par l'interaction (%.0f°)" % rad_to_deg(door.angle))
	door.net_set_open(true)
	await physics_frames(tree, 30)
	check(door.is_open(), "net_set_open(true) a refermé une porte ouverte")
	check(door.net_route_interact(it)[2] == [false], "porte ouverte : l'interaction ne demande pas de fermer")
	Interactable.request(it, walker)
	await physics_frames(tree, 240)
	check(door.angle < deg_to_rad(1.0), "porte non refermée par l'interaction (%.0f°)" % rad_to_deg(door.angle))
	# Entrouverte : E l'ouvre en grand ; grande ouverte : E la ferme.
	for part: float in [0.1, 0.5, 0.8]:
		door.snap(door.open_angle * part)
		check(door.net_route_interact(it)[2] == [true] and it.prompt == "Ouvrir la porte", "entrouverte à %.0f %% : E ne l'ouvre pas" % (part * 100.0))
	Interactable.request(it, walker)
	await physics_frames(tree, 240)
	check(door.angle > door.open_angle - deg_to_rad(5.0), "entrouverte, pas ouverte en grand (%.0f°)" % rad_to_deg(door.angle))
	check(it.prompt == "Fermer la porte" and door.net_route_interact(it)[2] == [false], "grande ouverte : E ne la ferme pas")
	scene.queue_free()
	await tree.process_frame


## Le rayon fait jouer le geste du joueur, puis agit quand la main arrive (après le délai rendu).
func _check_ray_gesture(tree: SceneTree) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var user := GestureUser.new()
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
	var bcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 0.3, 0.1)
	bcs.shape = box
	body.add_child(bcs)
	var it := Interactable.new()
	it.gesture = &"switch"
	body.add_child(it)
	body.position = Vector3(0.0, 1.6, -1.2)
	scene.add_child(body)
	var calls: Array[int] = []
	it.interacted.connect(func(_by: Node3D) -> void: calls.append(1))
	await physics_frames(tree, 3)
	Input.action_press(&"interact")
	await physics_frames(tree, 2)
	Input.action_release(&"interact")
	check(user.gestures == [&"switch"], "geste non joué : %s" % [user.gestures])
	check(calls.is_empty(), "interaction avant que la main n'arrive")
	await physics_frames(tree, 60)
	check(calls.size() == 1, "interaction jamais faite après le geste (%d)" % calls.size())
	scene.queue_free()
	await tree.process_frame


class GestureUser extends CharacterBody3D:
	var gestures: Array[StringName] = []

	func begin_gesture(kind: StringName) -> float:
		gestures.append(kind)
		return 0.25
