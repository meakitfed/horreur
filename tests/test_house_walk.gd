extends TestCase
## Joueur simulé (Input.action_press) autour d'une maison posée sur un sol percé sous son sous-sol :
## il entre par la porte d'entrée (perron compris ; bus audio intérieur activé), franchit chaque
## porte intérieure de chaque niveau dans les deux sens, puis monte et descend chaque volée.
## Graines choisies pour couvrir plain-pied, sous-sols partiel et total, un et deux étages.
## Le joueur ne pousse pas les portes : elles sont ouvertes d'abord (comme avec la touche E).

const Ground := preload("res://tests/house_test_ground.gd")
const SEEDS: Array[int] = [1, 7, 42]


func run(tree: SceneTree) -> void:
	var seeds: Array[int] = SEEDS.duplicate()
	seeds.append_array(Ground.pick_seeds(100, 6))
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	var fs: AudioStreamPlayer3D = player.get_node("Footsteps")
	var crossings: int = 0
	var climbs: int = 0
	for s: int in seeds:
		var scene := Node3D.new()
		tree.root.add_child(scene)
		var house := ProceduralHouse.new()
		house.house_seed = s
		scene.add_child(house)
		Ground.make(scene, house.plan)
		scene.add_child(player)
		player.global_position = house.get_entrance_transform().origin  # Hors du débattement des portes.
		for d: OpeningsData.DoorInfo in OpeningsData.of(house.ctx).doors:
			if d.door != null and not d.door.fixed:
				d.door.net_set_open(true)
		await physics_frames(tree, 120)
		IndoorAudio.set_player_indoor(player, false)
		var plan: HousePlan = house.plan
		# 1) Entrée par la porte d'entrée (et le perron d'un rez-de-chaussée surélevé).
		player.global_position = house.get_entrance_transform().origin
		player.rotation.y = 0.0
		player.velocity = Vector3.ZERO
		await physics_frames(tree, 40)
		await _walk(tree, (plan.stoop_depth() + 3.6) / 2.0)
		var local: Vector3 = house.to_local(player.global_position)
		var g: FloorPlan = plan.ground()
		var rid: int = g.room_at(Vector2(local.x, local.z))
		var entered: bool = rid >= 0 and local.z < plan.front_door().line - 0.5 and absf(local.y - g.floor_y) < 0.15
		check(entered, "graine %d : entrée ratée (pièce %d, pos %s)" % [s, rid, local])
		check(fs.bus == &"SFXIndoor", "graine %d : bus des pas pas passé en intérieur" % s)
		# 2) Chaque porte intérieure de chaque niveau, dans les deux sens.
		for fp: FloorPlan in plan.levels:
			for o: HousePlan.Opening in fp.openings:
				if not o.is_door() or o.room_b < 0:
					continue
				for dir: float in [1.0, -1.0]:
					var n := Vector3(0, 0, dir) if o.along_x else Vector3(dir, 0, 0)
					var y: float = fp.floor_y + 0.05
					var c := Vector3(o.center, y, o.line) if o.along_x else Vector3(o.line, y, o.center)
					var start: Vector3 = c - n * 0.75
					var from_room: int = fp.room_at(Vector2(start.x, start.z))
					_place(player, house.to_global(start), atan2(-n.x, -n.z))
					await physics_frames(tree, 6)
					await _walk(tree, 0.75)
					var lp: Vector3 = house.to_local(player.global_position)
					var to_room: int = fp.room_at(Vector2(lp.x, lp.z))
					var other: int = o.room_b if from_room == o.room_a else o.room_a
					crossings += 1
					check(to_room == other and absf(lp.y - fp.floor_y) < 0.15, "graine %d, %s : porte %d->%d (%.2f, %.2f) non franchie, arrivé pièce %d à y %.2f" % [
							s, FloorPlan.KIND_NAMES[fp.kind], from_room, other, o.center, o.line, to_room, lp.y])
		# 3) Chaque volée : montée depuis le palier du bas, puis descente.
		for f: HousePlan.Flight in plan.flights:
			var xb: float = plan.flight_bottom_x()
			var xt: float = plan.flight_top_x()
			var up: float = plan.flight_up
			var zc: float = plan.flight.get_center().y
			var time: float = (absf(xt - xb) + 1.8) / 2.0
			_place(player, house.to_global(Vector3(xb - up * 0.45, f.y0 + 0.05, zc)), -up * PI * 0.5)
			await physics_frames(tree, 6)
			await _walk(tree, time)
			var lp: Vector3 = house.to_local(player.global_position)
			var ok_up: bool = absf(lp.y - f.y1) < 0.15 and up * (lp.x - xt) > 0.1
			check(ok_up, "graine %d : volée %d non montée (arrivé en %s, palier à y %.2f)" % [s, f.lower, lp, f.y1])
			_place(player, player.global_position, up * PI * 0.5)
			await physics_frames(tree, 6)
			await _walk(tree, time)
			lp = house.to_local(player.global_position)
			var ok_down: bool = absf(lp.y - f.y0) < 0.15 and up * (xb - lp.x) > 0.1
			check(ok_down, "graine %d : volée %d non descendue (arrivé en %s, palier à y %.2f)" % [s, f.lower, lp, f.y0])
			climbs += 1
		print(plan.describe().get_slice(" | ", 0))
		scene.remove_child(player)
		scene.queue_free()
		await tree.process_frame
	print("%d traversées de portes, %d volées montées et descendues" % [crossings, climbs])
	player.free()


func _place(player: CharacterBody3D, pos: Vector3, yaw: float) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw


func _walk(tree: SceneTree, seconds: float) -> void:
	Input.action_press(&"move_forward")
	await physics_frames(tree, int(120 * seconds))
	Input.action_release(&"move_forward")
	await physics_frames(tree, 10)
