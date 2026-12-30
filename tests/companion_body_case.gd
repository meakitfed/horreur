extends TestCase
## Décor commun aux tests du corps du chien : sol, petit navmesh en L, chien posé dessus, attente.

const SCENE := "res://companions/dog/dog_body.tscn"
const DT := 1.0 / 120.0
const NavigationStep := preload("res://procgen/navigation/navigation_step.gd")

var _tree: SceneTree
var _world: Node3D
var _dog: CharacterBody3D
var _body: CompanionBody
var _orphans: int = 0
var _nodes: int = 0


func _open(tree: SceneTree) -> void:
	_tree = tree
	_orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_nodes = tree.get_node_count()
	_world = Node3D.new()
	tree.root.add_child(_world)
	_ground()
	_dog = (load(SCENE) as PackedScene).instantiate() as CharacterBody3D
	_world.add_child(_dog)
	_body = _dog.get_node(^"Body") as CompanionBody


## Tout libérer, et vérifier qu'il ne reste rien.
func _close() -> void:
	_world.queue_free()
	await physics_frames(_tree, 3)
	check(_tree.get_node_count() == _nodes, "nœuds restés dans l'arbre : %d -> %d" % [_nodes, _tree.get_node_count()])
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= _orphans, "nœuds orphelins")


func _arrive(frames: int) -> bool:
	for i: int in frames:
		if _body.arrived():
			return true
		await _tree.physics_frame
	return _body.arrived()


func _flat(p: Vector3) -> float:
	return Vector2(p.x - _dog.global_position.x, p.z - _dog.global_position.z).length()


func _ground() -> void:
	_box(Vector3(80, 1, 80), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)))


func _box(size: Vector3, at: Transform3D) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	b.transform = at
	_world.add_child(b)
	return b


## Navmesh en L (couloir de 3 m vers -Z puis vers +X) et un îlot relié par un lien.
func _add_navmesh() -> void:
	NavigationStep.setup_map(_world.get_world_3d().navigation_map)
	var nm: NavigationMesh = NavigationStep.new_navmesh()
	nm.vertices = PackedVector3Array([Vector3(-1.5, 0, 1.5), Vector3(1.5, 0, 1.5), Vector3(-1.5, 0, -7.5), Vector3(1.5, 0, -7.5),
			Vector3(-1.5, 0, -10.5), Vector3(1.5, 0, -10.5), Vector3(10.5, 0, -7.5), Vector3(10.5, 0, -10.5),
			Vector3(12.5, 0, -7.5), Vector3(12.5, 0, -10.5), Vector3(16, 0, -7.5), Vector3(16, 0, -10.5)])
	for poly: PackedInt32Array in [PackedInt32Array([2, 3, 1, 0]), PackedInt32Array([4, 5, 3, 2]), PackedInt32Array([5, 7, 6, 3]), PackedInt32Array([9, 11, 10, 8])]:
		nm.add_polygon(poly)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	_world.add_child(region)
	var link := NavigationLink3D.new()
	link.start_position = Vector3(10.3, 0, -9)
	link.end_position = Vector3(12.7, 0, -9)
	_world.add_child(link)
	var ok: bool = await wait_real(_tree, func() -> bool: return _body.mover.nav_ready(), 10.0)
	check(ok, "navmesh de test non prêt")
	await physics_frames(_tree, 10)
