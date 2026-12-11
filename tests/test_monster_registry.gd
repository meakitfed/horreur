extends TestCase
## Registre des monstres : chaque def est complète (scène Monster, dossier avec SPEC.md) et
## l'étape monster fait apparaître chacun selon sa def, de façon déterministe.
## Monstre minimal (tests/minimal_monster/, quelques lignes) : branché par une simple MonsterDef,
## il apparaît, reçoit ses réglages, utilise les nœuds et les états de base, et attaque.

const MonsterStep := preload("res://procgen/monster/monster_step.gd")
const NavTest := preload("res://tests/test_navigation.gd")
const MINIMAL := preload("res://tests/minimal_monster/minimal_monster.tscn")
const SEED: int = 42


func run(tree: SceneTree) -> void:
	_check_defs()
	var root := Node3D.new()
	tree.root.add_child(root)
	var ctx: GenContext = await GenPipeline.run(SEED, root)
	_check_registry_spawn(ctx)
	await _check_minimal(tree, ctx, root)
	root.queue_free()
	await tree.process_frame


func _check_defs() -> void:
	var ids: Dictionary[StringName, bool] = {}
	for def: MonsterDef in MonsterRegistry.DEFS:
		check(def != null and def.id != &"", "def sans id")
		if def == null:
			continue
		check(not ids.has(def.id), "id en double : %s" % def.id)
		ids[def.id] = true
		check(def.count >= 1, "%s : count = %d" % [def.id, def.count])
		check(FileAccess.file_exists("res://monsters/%s/SPEC.md" % def.id), "%s : pas de monsters/%s/SPEC.md" % [def.id, def.id])
		var node: Node = def.scene.instantiate() if def.scene != null else null
		check(node is Monster, "%s : la racine de la scène n'est pas un Monster" % def.id)
		if node != null:
			node.free()
	print("%d monstre(s) enregistré(s) : %s" % [ids.size(), ", ".join(ids.keys())])


## Les exemplaires de chaque def, dans l'ordre du registre, sous le nœud de l'étape.
func _check_registry_spawn(ctx: GenContext) -> void:
	var i: int = 0
	for def: MonsterDef in MonsterRegistry.DEFS:
		for k: int in def.count:
			check(i < ctx.monsters.size(), "%s n°%d absent" % [def.id, k])
			if i >= ctx.monsters.size():
				return
			var m: Monster = ctx.monsters[i]
			i += 1
			check(m.is_inside_tree() and m.get_parent().name == &"Monster", "%s n°%d hors du nœud de l'étape" % [def.id, k])
			check(m.scene_file_path == def.scene.resource_path, "%s n°%d : scène %s" % [def.id, k, m.scene_file_path])
			print("%s n°%d : %s, à %.0f m du joueur" % [def.id, k, m.name, _flat(m.global_position, ctx.spawn.origin)])
	check(i == ctx.monsters.size(), "%d monstres en trop" % (ctx.monsters.size() - i))


func _check_minimal(tree: SceneTree, ctx: GenContext, root: Node3D) -> void:
	# Brancher un nouveau monstre : une def (ici en code, d'habitude un .tres) et c'est tout.
	var def := MonsterDef.new()
	def.id = &"minimal"
	def.scene = MINIMAL
	def.count = 2
	def.min_player_distance = 40.0
	def.min_spacing = 20.0
	def.settings = {"chase_speed": 5.5, "Perception:sight_range": 12.0}
	var out := Node3D.new()
	out.name = "Minimal"
	root.add_child(out)
	var before: int = ctx.monsters.size()
	var spawned: Array[Monster] = MonsterStep.spawn(ctx, out, def)
	check(spawned.size() == 2 and ctx.monsters.size() == before + 2, "monstre minimal : %d exemplaire(s)" % spawned.size())
	if spawned.size() != 2:
		return
	var a: Monster = spawned[0]
	var b: Monster = spawned[1]
	var placed: String = "%s %s" % [a.global_position, b.global_position]
	for m: Monster in spawned:
		check(_flat(m.global_position, ctx.spawn.origin) >= 40.0, "monstre minimal à %.1f m du joueur" % _flat(m.global_position, ctx.spawn.origin))
		check(ctx.roads.edge_distance(Vector2(m.global_position.x, m.global_position.z)) < 0.0, "monstre minimal hors route")
		for other: Monster in ctx.monsters:
			if other != m:
				check(_flat(m.global_position, other.global_position) >= 20.0, "monstre minimal à %.1f m de %s" % [
						_flat(m.global_position, other.global_position), other.name])
	check(a.chase_speed == 5.5 and a.perception.sight_range == 12.0, "réglages de la def non appliqués")
	check(a.locomotion != null and a.locomotion.get_script() == MonsterLocomotion and a.nav != null and a.audio != null
			and a.attack != null and a.lamp_fx != null, "nœuds de base non créés")

	# Déterminisme : mêmes positions en refaisant l'apparition avec la même graine.
	for m: Monster in spawned:
		ctx.monsters.erase(m)
		m.free()
	spawned = MonsterStep.spawn(ctx, out, def)
	a = spawned[0]
	b = spawned[1]
	check("%s %s" % [a.global_position, b.global_position] == placed, "monstre minimal placé différemment")

	# États : WANDER remplacé (immobile), les autres sont ceux de base.
	var map: RID = root.get_world_3d().navigation_map
	await NavTest.wait_navigation(tree, map, root.find_children("*", "NavigationRegion3D", true, false))
	var start: Vector3 = a.global_position
	await physics_frames(tree, 120)
	check(a.get_state_name() == "WANDER" and a.nav_ready(), "monstre minimal : état %s, navmesh %s" % [a.get_state_name(), a.nav_ready()])
	check(_flat(a.global_position, start) < 0.05, "l'état WANDER remplacé ne devrait pas bouger (%.2f m)" % _flat(a.global_position, start))
	start = a.global_position
	a.change_state(Monster.SEARCH)
	a.move_to(a.random_point_near(start, 6.0), 2.5)
	await physics_frames(tree, 240)
	check(_flat(a.global_position, start) > 1.0, "monstre minimal immobile en SEARCH (%.2f m)" % _flat(a.global_position, start))

	# Attaque avec un joueur simulé : séquence de base, capture, puis RECOVER.
	var player := CharacterBody3D.new()
	player.add_to_group(&"player")
	out.add_child(player)
	player.global_position = a.global_position + Vector3(1.2, 0.0, 0.0)
	var caught: Array[int] = [0]
	a.player_caught.connect(func(_p: Node3D) -> void: caught[0] += 1)
	await physics_frames(tree, 2)
	a.change_state(Monster.ATTACK)
	var ok: bool = false
	for i: int in 8 * 120:
		await tree.physics_frame
		if caught[0] > 0 and a.state == Monster.RECOVER:
			ok = true
			break
	check(ok, "monstre minimal : capture %d, état %s (RECOVER attendu)" % [caught[0], a.get_state_name()])
	print("monstre minimal : 2 exemplaires (%s), réglages, états de base et remplacé, capture : OK" % placed)


static func _flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()
