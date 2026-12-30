extends TestCase
## Le Grand Maigre et le chien visitent chaque pièce de vraies maisons : ni leur centre ni leurs os ne passent
## à travers un mur, un meuble ou une rampe.

const Ground := preload("res://tests/house_test_ground.gd")
const MONSTER := preload("res://monsters/grand_maigre/grand_maigre.tscn")
const DEF: CompanionDef = preload("res://companions/dog/dog.tres")
const DT := 1.0 / 120.0


func run(tree: SceneTree) -> void:
	for s: int in [42]:
		for kind: String in ["chien", "monstre"]:
			await _tour(tree, s, kind)


func _tour(tree: SceneTree, s: int, kind: String) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var house := ProceduralHouse.new()
	house.house_seed = s
	scene.add_child(house)
	Ground.make(scene, house.plan)
	Ground.make_navigation(scene, house)
	for d: OpeningsData.DoorInfo in OpeningsData.of(house.ctx).doors:
		if d.door != null and not d.door.fixed:
			d.door.snap(d.door.open_angle)
	var map: RID = scene.get_world_3d().navigation_map
	var start: Vector3 = house.get_entrance_transform().origin + Vector3(0, 0.1, 1.0)
	var players := Node3D.new()
	scene.add_child(players)
	var who: CharacterBody3D
	if kind == "chien":
		var dog: Companion = Companion.create(DEF, players, null)
		dog.name = "Chien"
		who = dog
	else:
		who = MONSTER.instantiate()
	scene.add_child(who)
	who.global_position = start
	await wait_real(tree, func() -> bool: return NavigationServer3D.map_get_iteration_id(map) > 0 \
			and NavigationServer3D.map_get_closest_point(map, start).distance_to(start) < 1.0, 30.0)
	await physics_frames(tree, 10)
	var skel: Skeleton3D = who.find_children("*", "Skeleton3D", true, false)[0]
	if kind == "chien":
		(who as Companion).set_physics_process(false)
	else:
		(who as Monster).perception.enabled = false
		(who as Monster).listen_time_min = 999.0
		(who as Monster).listen_time_max = 999.0
		(who as Monster).change_state(Monster.LISTEN)
	var crossed: int = 0
	var frames: int = 0
	var bad: int = 0
	var worst: Dictionary = {}
	var by: Dictionary = {}
	var deepest: float = 0.0
	var space := scene.get_world_3d().direct_space_state
	var last: Vector3 = who.global_position
	for fp: FloorPlan in house.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			var c: Vector2 = room.rect.get_center()
			var target: Vector3 = NavigationServer3D.map_get_closest_point(map, house.to_global(Vector3(c.x, fp.floor_y, c.y)))
			for f: int in 720:
				if kind == "chien":
					(who as Companion).body.go_to(target, &"trot", 0.4)
				elif f == 0:
					(who as Monster).move_to(target, 3.0)
				await tree.physics_frame
				var up := Vector3.UP * (0.35 if kind == "chien" else 0.9)
				var here: Vector3 = who.global_position
				if here.distance_to(last) < 1.0 and here.distance_to(last) > 0.0001 and not _solid(space, last + up, here + up).is_empty():
					crossed += 1
				last = here
				if f % 6 == 0:
					frames += 1
					var deep: float = 0.0
					var bone: String = ""
					for b: int in skel.get_bone_count():
						var parent: int = skel.get_bone_parent(b)
						if parent < 0:
							continue
						var at: Vector3 = skel.global_transform * skel.get_bone_global_pose(b).origin
						var from: Vector3 = skel.global_transform * skel.get_bone_global_pose(parent).origin
						var hit: Dictionary = _solid(space, from, at)
						if not hit.is_empty():
							var d: float = at.distance_to(hit.position)
							var wall: String = str((hit.collider as Node).name).left(8)
							by[wall] = int(by.get(wall, 0)) + (1 if d > 0.05 else 0)
							if d > deep and d > 0.03:
								deep = d
								bone = skel.get_bone_name(b)
					if deep > 0.05:
						bad += 1
						worst[bone] = int(worst.get(bone, 0)) + 1
					deepest = maxf(deepest, deep)
				if Vector2(here.x - target.x, here.z - target.z).length() < 0.5 and absf(here.y - target.y) < 0.6:
					break
	print("    %s maison %d : centre à travers %d fois ; relevés où un os coupe un obstacle %d/%d relevés, max %.2f m ; os %s ; obstacles %s" % [
			kind, s, crossed, bad, frames, deepest, worst, by])
	check(frames > 100, "%s maison %d : pas assez de relevés (%d)" % [kind, s, frames])
	check(crossed == 0, "%s maison %d : son corps traverse un mur (%d fois)" % [kind, s, crossed])
	check(bad <= frames * (0.06 if kind == "chien" else 0.01) and deepest < 0.35,
			"%s maison %d : membres dans un mur (%d/%d, %.2f m)" % [kind, s, bad, frames, deepest])
	scene.free()
	await physics_frames(tree, 3)


func _solid(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty() and (hit.collider is HouseDoor or hit.collider is CharacterBody3D or absf((hit.normal as Vector3).y) > 0.5):
		return {}
	return hit
