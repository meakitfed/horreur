extends TestCase
## La créature entre physiquement dans une maison : sol plat percé sous le sous-sol, maison
## procédurale, navigation construite comme dans le monde (sol percé sous l'emprise, maison en
## îlot, liens aux portes). Partie de devant la porte d'entrée, elle doit atteindre à pied chaque
## pièce que le navmesh relie, sur tous les niveaux
## (escaliers et portes intérieures de 0,85 m compris). Une maison à sous-sol et deux étages au moins.

const Ground := preload("res://tests/house_test_ground.gd")
const MONSTER := preload("res://monsters/grand_maigre/grand_maigre.tscn")
const SEEDS: Array[int] = [1, 42]
const TIMEOUT := 40.0


func run(tree: SceneTree) -> void:
	var reached: int = 0
	var total: int = 0
	var blocked: int = 0
	var by_kind: Array[int] = [0, 0, 0]
	var seeds: Array[int] = SEEDS.duplicate()
	seeds.append_array(Ground.pick_seeds(100, 3))
	for s: int in seeds:
		var scene := Node3D.new()
		tree.root.add_child(scene)
		var house := ProceduralHouse.new()
		house.house_seed = s
		scene.add_child(house)
		Ground.make(scene, house.plan)
		var map: RID = scene.get_world_3d().navigation_map
		Ground.make_navigation(scene, house)
		# La carte se met à jour en tâche de fond, en temps réel (plus d'une seconde juste après la
		# libération d'un monde entier) : on attend qu'elle contienne ce navmesh, et plus celui de
		# la maison précédente.
		var mine: Array[RID] = []
		for node: Node in scene.find_children("*", "NavigationRegion3D", false, false):
			mine.append((node as NavigationRegion3D).get_rid())
		var inside: Vector3 = house.get_entrance_transform().origin
		check(await wait_real(tree, func() -> bool:
			return NavigationServer3D.map_get_iteration_id(map) > 0 \
				and mine.has(NavigationServer3D.map_get_closest_point_owner(map, inside)), 30.0),
				"maison %d : carte de navigation jamais mise à jour" % s)
		var monster: Monster = MONSTER.instantiate()
		monster.listen_time_min = 999.0
		monster.listen_time_max = 999.0
		scene.add_child(monster)
		# Arrêt près de la cible : sinon, dans une pièce étroite (cage d'escalier), la créature
		# s'arrête sur le seuil de la porte.
		monster.nav.target_desired_distance = 0.3
		var plan: HousePlan = house.plan
		print(plan.describe().get_slice(" | ", 0))
		for fp: FloorPlan in plan.levels:
			for room: HousePlan.Room in fp.rooms:
				total += 1
				monster.global_position = house.get_entrance_transform().origin + Vector3(0.0, 0.0, 1.0)
				monster.velocity = Vector3.ZERO
				await physics_frames(tree, 2)
				var ok: bool = await _wait(tree, func() -> bool: return monster.nav_ready(), 10.0)
				check(ok, "maison %d : navmesh jamais prêt" % s)
				monster.locomotion.snap_feet()
				monster.change_state(Monster.LISTEN)
				var target: Vector3 = _floor_point(monster, house, fp, room)
				var name: String = "%s pièce %d (%s)" % [FloorPlan.KIND_NAMES[fp.kind], room.id, HousePlan.TYPE_NAMES[room.type]]
				# Pièce fermée par les meubles (aucun chemin sur le navmesh) : hors sujet ici.
				var nav_path: PackedVector3Array = NavigationServer3D.map_get_path(scene.get_world_3d().navigation_map,
						monster.closest_nav_point(monster.global_position), target, true)
				if not target.is_finite() or nav_path.is_empty() or nav_path[nav_path.size() - 1].distance_to(target) > 0.3:
					blocked += 1
					print("    maison %d : %s fermée par les meubles" % [s, name])
					continue
				monster.move_to(target, 3.0)
				ok = ok and await _wait(tree, func() -> bool:
					return Vector2(monster.global_position.x - target.x, monster.global_position.z - target.z).length() < 0.6 \
						and absf(monster.global_position.y - target.y) < 0.6, TIMEOUT)
				var lp: Vector3 = house.to_local(monster.global_position)
				var at: FloorPlan = plan.level_at_height(lp.y + 0.3)
				if ok and at == fp and fp.room_at(Vector2(lp.x, lp.z)) == room.id:
					reached += 1
					by_kind[fp.kind] += 1
				else:
					print("    maison %d : %s non atteinte, créature en %s (%s, pièce %d, bloquée %s)" % [
							s, name, lp, FloorPlan.KIND_NAMES[at.kind], at.room_at(Vector2(lp.x, lp.z)), monster.is_stuck()])
		# Libérée tout de suite : la carte de navigation est celle du monde, partagée d'une maison
		# à l'autre, et ne doit plus contenir le navmesh de la précédente.
		scene.free()
		await physics_frames(tree, 3)
	print("%d/%d pièces atteintes à pied par la créature (%d fermées par les meubles) ; sous-sol %d, rez-de-chaussée %d, étages %d" % [
			reached, total - blocked, blocked, by_kind[0], by_kind[1], by_kind[2]])
	check(reached == total - blocked, "la créature n'atteint que %d/%d pièces accessibles" % [reached, total - blocked])
	check(blocked * 4 < total, "trop de pièces fermées par les meubles (%d/%d)" % [blocked, total])
	check(by_kind[0] > 0 and by_kind[2] > 0, "aucune pièce de sous-sol ou d'étage atteinte")


## Point du navmesh au plancher de la pièce, au plus près de son centre (le dessus d'un meuble
## haut sous un plafond haut peut aussi porter un bout de navmesh : on l'écarte).
func _floor_point(monster: Monster, house: ProceduralHouse, fp: FloorPlan, room: HousePlan.Room) -> Vector3:
	var r: Rect2 = room.rect.grow(-0.4)
	var best := Vector3.INF
	var best_d: float = INF
	for i: int in 9:
		for j: int in 9:
			var l := Vector2(lerpf(r.position.x, r.end.x, i / 8.0), lerpf(r.position.y, r.end.y, j / 8.0))
			var q: Vector3 = house.to_local(monster.closest_nav_point(house.to_global(Vector3(l.x, fp.floor_y, l.y))))
			var d: float = Vector2(q.x, q.z).distance_to(room.rect.get_center())
			if absf(q.y - fp.floor_y) < 0.35 and r.has_point(Vector2(q.x, q.z)) and d < best_d:
				best_d = d
				best = house.to_global(q)
	return best


func _wait(tree: SceneTree, condition: Callable, timeout: float) -> bool:
	for i: int in int(timeout * 120.0):
		if condition.call():
			return true
		await tree.physics_frame
	return condition.call()
