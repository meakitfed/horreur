extends TestCase
## Cas réel : le vrai joueur (player.tscn) marche vers chaque porte fermée jusqu'au contact (ou
## s'arrête à distance), vise le centre, la poignée et les bords du battant, appuie sur E
## (Input.action_press, interactions routées par NetInteract comme en partie) : la porte doit
## s'ouvrir, puis se refermer au second appui. Toutes les portes à battant de plusieurs maisons ;
## l'invite « [E]  Ouvrir la porte » suit l'état et la touche remappée.

const Ground := preload("res://tests/house_test_ground.gd")
const SEEDS: Array[int] = [1, 7, 42, 3]


func run(tree: SceneTree) -> void:
	var tried: int = 0
	for s: int in SEEDS:
		tried += await _house(tree, s)
	check(tried >= 8, "trop peu de portes essayées (%d)" % tried)
	_check_remap()


## Touche remappée : l'invite montre la vraie touche.
func _check_remap() -> void:
	var saved: Array[InputEvent] = InputMap.action_get_events(&"interact")
	InputMap.action_erase_events(&"interact")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F
	InputMap.action_add_event(&"interact", ev)
	var p := InteractionPrompt.new()
	p._ready()
	p.show_for("Allumer")
	check(p.text() == "[F]  Allumer", "touche remappée non affichée : « %s »" % p.text())
	p.free()
	InputMap.action_erase_events(&"interact")
	for e: InputEvent in saved:
		InputMap.action_add_event(&"interact", e)


func _house(tree: SceneTree, s: int) -> int:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var house := ProceduralHouse.new()
	house.house_seed = s
	scene.add_child(house)
	Ground.make(scene, house.plan)
	var net := NetInteract.new()
	net.root = scene
	scene.add_child(net)
	var old_router: Callable = Interactable.router
	Interactable.router = net.route
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	scene.add_child(player)
	var ray: InteractionRay = player.get_node("Head/Camera3D/InteractionRay")
	var doors: Array[OpeningsData.DoorInfo] = []
	for d: OpeningsData.DoorInfo in OpeningsData.of(house.ctx).doors:
		if d.door != null and not d.door.fixed:
			d.door.snap(0.0)
			doors.append(d)
	var n_tried: int = 0
	for d: OpeningsData.DoorInfo in doors:
		var o: HousePlan.Opening = d.opening
		var fp: FloorPlan = house.plan.levels[o.level]
		for side: float in [1.0, -1.0]:
			var n := Vector3(0, 0, side) if o.along_x else Vector3(side, 0, 0)
			var c := Vector3(o.center, fp.floor_y, o.line) if o.along_x else Vector3(o.line, fp.floor_y, o.center)
			var start: Vector3 = house.to_global(c - n * 1.3 + Vector3.UP * 0.05)
			if not _free_spot(player, start):
				continue
			for contact: bool in [true, false]:
				d.door.snap(0.0)
				player.global_position = start
				player.velocity = Vector3.ZERO
				_aim(player, house.to_global(c + Vector3.UP * (1.2 + fp.floor_y * 0.0)))
				await physics_frames(tree, 4)
				if contact:
					Input.action_press(&"move_forward")
					await physics_frames(tree, 90)
					Input.action_release(&"move_forward")
					await physics_frames(tree, 10)
				var tag: String = "graine %d porte %d (%s) côté %+d %s" % [s, doors.find(d), d.role, int(side), "au contact" if contact else "à 1,3 m"]
				for p: Vector3 in _targets(d.door):
					_aim(player, p)
					await physics_frames(tree, 2)
					var it: Interactable = ray.probe()
					check(it != null and it.get_parent() == d.door, "%s : rayon ne voit pas la porte (vise %s, touche %s)" % [tag, p, _hit_name(ray)])
				_aim(player, _targets(d.door)[0])
				await physics_frames(tree, 2)
				check(ray.prompt.is_shown() and ray.prompt.text() == "[E]  Ouvrir la porte", "%s : invite « %s »" % [tag, ray.prompt.text()])
				await _press(tree)
				await physics_frames(tree, 150)
				check(d.door.angle > deg_to_rad(40.0), "%s : porte non ouverte par E (%.0f°)" % [tag, rad_to_deg(d.door.angle)])
				n_tried += 1
				if d.door.angle > deg_to_rad(40.0):
					# Refermer depuis le seuil : viser le battant ouvert.
					_aim(player, d.door.global_transform * _leaf_point(d.door, 0.5, 1.2))
					await physics_frames(tree, 2)
					if ray.probe() != null and ray.probe().get_parent() == d.door:
						await _press(tree)
						await physics_frames(tree, 200)
						check(d.door.angle < deg_to_rad(20.0), "%s : porte non refermée par E (%.0f°)" % [tag, rad_to_deg(d.door.angle)])
			break  # Un côté libre suffit par porte (et l'autre si le premier est encombré).
	Interactable.router = old_router
	scene.queue_free()
	await tree.process_frame
	return n_tried


func _press(tree: SceneTree) -> void:
	Input.action_press(&"interact")
	await physics_frames(tree, 2)
	Input.action_release(&"interact")


## Points visés sur le battant fermé : centre, poignée, bords, haut et bas.
func _targets(door: HouseDoor) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for uv: Vector2 in [Vector2(0.5, 1.2), Vector2(0.9, 1.0), Vector2(0.1, 1.5), Vector2(0.5, 0.4), Vector2(0.8, 1.8)]:
		pts.append(door.global_transform * _leaf_point(door, uv.x, uv.y))
	return pts


func _leaf_point(door: HouseDoor, u: float, y: float) -> Vector3:
	return Vector3(door.hand * door.size.x * u, y, -door.size.z * 0.5)


func _aim(player: CharacterBody3D, p: Vector3) -> void:
	var head: Node3D = player.get_node("Head")
	var eye: Vector3 = player.global_position + Vector3.UP * head.position.y
	var d: Vector3 = (p - eye).normalized()
	player.rotation.y = atan2(-d.x, -d.z)
	head.rotation.x = asin(clampf(d.y, -1.0, 1.0))


func _free_spot(player: CharacterBody3D, at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.5
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.9)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _hit_name(ray: InteractionRay) -> String:
	var from: Vector3 = ray.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - ray.global_transform.basis.z * 3.0, ray.mask, [(ray.get_parent().get_parent().get_parent() as CollisionObject3D).get_rid()])
	q.collide_with_areas = true
	var hit: Dictionary = ray.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "rien"
	var col: Node = hit["collider"] as Node
	return "%s à %.2f m" % [col.name if col != null else "?", from.distance_to(hit["position"])]
