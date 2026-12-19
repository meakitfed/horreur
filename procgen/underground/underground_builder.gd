class_name UndergroundBuilder
extends RefCounted
## Nœuds d'un réseau : racine placée dans le monde (repère du réseau), un tronçon par bloc de
## CHUNK x CHUNK cases (collisions, maillage fusionné par matériau, habillage en MultiMesh, portée
## de visibilité), escaliers des caves, zone intérieure (audio) et îlot de navigation.
## Sans l'asset : les volumes de collision sont rendus avec les matériaux provisoires. Avec : sol,
## enveloppe de roche et parois non couvertes par le boisage, le reste vient du kit.

## Cases par côté d'un tronçon.
const CHUNK := 4
## Portée de visibilité d'un tronçon (m) et marge de fondu.
const VISIBLE := 55.0
const VISIBLE_MARGIN := 5.0
## Points de contrôle de navigation : écart vers les ouvertures, hauteur au-dessus du sol.
const PROBE_REACH := 2.0
const PROBE_LIFT := 0.1
## Hauteur de la zone intérieure au-dessus du sol.
const ZONE_H := 2.4

var net: UndergroundNetwork
var tuning: UndergroundTuning
var kit: UndergroundKit
var shapes: UndergroundShapes
var stairs: UndergroundStairShapes
## Vrai si le boisage de l'asset est importé (rendu « kit »).
var real: bool = false


func _init(p_net: UndergroundNetwork, p_tuning: UndergroundTuning, p_kit: UndergroundKit) -> void:
	net = p_net
	tuning = p_tuning
	kit = p_kit
	shapes = UndergroundShapes.new(net)
	stairs = UndergroundStairShapes.new(net, tuning)
	real = UndergroundKit.load_piece(kit.timber) != null


## Construit le réseau sous parent. Renvoie la racine (repère du réseau).
func build(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Network_%d" % net.id
	root.transform = net.transform()
	parent.add_child(root)
	var chunks: Dictionary[Vector2i, Array] = {}
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var key := Vector2i(floori(at.x / float(CHUNK)), floori(at.y / float(CHUNK)))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(at)
	for key: Vector2i in chunks:
		_chunk(root, key, chunks[key])
	for l: UndergroundNetwork.Link in net.links:
		_stair(root, l)
	root.add_child(_zone())
	return root


func _chunk(root: Node3D, key: Vector2i, cells: Array) -> void:
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [key.x, key.y]
	root.add_child(node)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.set_meta(&"surface", &"stone")
	node.add_child(body)
	var groups: Dictionary[StringName, Array] = {}
	var dresser := UndergroundDresser.new(net, kit, shapes)
	for at: Vector2i in cells:
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c.role == UndergroundNetwork.Role.LINK:
			continue
		var solids: Array[UndergroundShapes.Solid] = shapes.cell_solids(c)
		UndergroundMesher.add_collisions(body, solids)
		for s: UndergroundShapes.Solid in solids:
			var mat: StringName = _render_material(c, s)
			if mat != &"":
				_group(groups, mat).append(s)
		if real:
			for s: UndergroundShapes.Solid in shapes.envelope_solids(c):
				_group(groups, &"kit_ground").append(s)
		dresser.dress(c)
	for p: Array in dresser.props:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = p[1]
		cs.shape = b
		cs.transform = p[0]
		body.add_child(cs)
	_meshes(node, groups)
	_multimeshes(node, dresser.instances)


## Matériau de rendu d'un volume de collision (&"" : invisible, l'habillage le couvre).
func _render_material(c: UndergroundNetwork.Cell, s: UndergroundShapes.Solid) -> StringName:
	if s.role == UndergroundShapes.FLOOR:
		return &"kit_ground" if real else &"ground"
	if not real:
		return &"wood_dark" if s.role == UndergroundShapes.CEIL_CORE or s.role == UndergroundShapes.CEIL_ARM else &"rock"
	var m: UndergroundModule = UndergroundModules.by_id(c.module)
	var open_cell: bool = m != null and (m.shape == UndergroundModule.Shape.ROOM or m.shape == UndergroundModule.Shape.TRENCH)
	if open_cell:
		return &"kit_ground"
	var straight: bool = c.is_slope() or c.open_count() == 2 and (c.mask == 5 or c.mask == 10)
	if straight:
		return &""
	if c.open_count() == 1:
		# Cul-de-sac : seul le mur du fond reste visible.
		return &"kit_ground" if s.role == UndergroundShapes.CAP and _is_end_cap(c, s) else &""
	if s.role == UndergroundShapes.CAP or s.role == UndergroundShapes.CEIL_CORE or s.role == UndergroundShapes.LINTEL:
		return &"kit_ground"
	return &""


## Le volume est-il le mur du fond (côté opposé à l'unique ouverture) ?
func _is_end_cap(c: UndergroundNetwork.Cell, s: UndergroundShapes.Solid) -> bool:
	var open: int = 0
	for k: int in 4:
		if c.mask & (1 << k):
			open = k
	var back := Vector2(UndergroundNetwork.DIRS[(open + 2) % 4])
	var mid := Vector2.ZERO
	for p: Vector3 in s.pts:
		mid += Vector2(p.x, p.z)
	mid = mid / 8.0 - net.cell_center(c.at)
	return mid.dot(back) > net.cell * 0.1


func _group(groups: Dictionary[StringName, Array], mat: StringName) -> Array:
	if not groups.has(mat):
		groups[mat] = []
	return groups[mat]


func _material(id: StringName) -> Material:
	if id == &"kit_ground":
		return UndergroundPlaceholders.ground_from(kit)
	return UndergroundPlaceholders.material(id)


func _meshes(node: Node3D, groups: Dictionary[StringName, Array]) -> void:
	for mat: StringName in groups:
		var solids: Array[UndergroundShapes.Solid] = []
		solids.assign(groups[mat])
		var mesh: ArrayMesh = UndergroundMesher.mesh(solids, _material(mat))
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_%s" % mat
		mi.mesh = mesh
		mi.visibility_range_end = VISIBLE
		mi.visibility_range_end_margin = VISIBLE_MARGIN
		node.add_child(mi)


func _multimeshes(node: Node3D, instances: Array[Array]) -> void:
	var by_mesh: Dictionary[Mesh, Array] = {}
	for inst: Array in instances:
		var m: Mesh = inst[0]
		if not by_mesh.has(m):
			by_mesh[m] = []
		(by_mesh[m] as Array).append(inst[1])
	var k: int = 0
	for m: Mesh in by_mesh:
		var xfs: Array = by_mesh[m]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = xfs.size()
		for i: int in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Dress_%d" % k
		mmi.multimesh = mm
		mmi.visibility_range_end = VISIBLE
		mmi.visibility_range_end_margin = VISIBLE_MARGIN
		node.add_child(mmi)
		k += 1


func _stair(root: Node3D, l: UndergroundNetwork.Link) -> void:
	var node := Node3D.new()
	node.name = "Stair_%d" % l.house_seed
	root.add_child(node)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.set_meta(&"surface", &"wood")
	node.add_child(body)
	var solids: Array[UndergroundShapes.Solid] = stairs.solids(l)
	UndergroundMesher.add_collisions(body, solids)
	var groups: Dictionary[StringName, Array] = {}
	for s: UndergroundShapes.Solid in solids:
		if s.role == UndergroundStairShapes.RAMP:
			continue
		var mat: StringName = &"wood" if s.role == UndergroundStairShapes.RAIL else (&"ground" if s.role == UndergroundShapes.FLOOR else &"rock")
		if s.role == UndergroundShapes.CEIL_ARM:
			mat = &"wood_dark"
		_group(groups, mat).append(s)
	for s: UndergroundShapes.Solid in stairs.steps(l):
		_group(groups, &"wood").append(s)
	_meshes(node, groups)


## Zone intérieure (audio intérieur : pas, vent filtré) : une boîte par case couverte. Les
## escaliers des caves et les tranchées n'en ont pas : entre la maison et la mine, le joueur
## passe un instant « dehors », jamais dans deux zones à la fois.
func _zone() -> Area3D:
	var zone := Area3D.new()
	zone.name = "IndoorZone"
	zone.monitorable = false
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c.role == UndergroundNetwork.Role.LINK or c.role == UndergroundNetwork.Role.TRENCH:
			continue
		var box := BoxShape3D.new()
		var w: float = net.cell - 2.0 * UndergroundShapes.WALL_T
		box.size = Vector3(w, ZONE_H + c.rise, w)
		var cs := CollisionShape3D.new()
		cs.shape = box
		var center: Vector2 = net.cell_center(at)
		cs.position = Vector3(center.x, net.level_y(c.level) + (ZONE_H + c.rise) * 0.5, center.y)
		zone.add_child(cs)
	zone.body_entered.connect(_on_zone.bind(true))
	zone.body_exited.connect(_on_zone.bind(false))
	return zone


static func _on_zone(body: Node3D, inside: bool) -> void:
	if body.is_in_group(&"player"):
		IndoorAudio.set_player_indoor(body, inside)


## Îlot de navigation : collisions du réseau, trous des tranchées, liens vers le terrain et
## vers les caves, un point de contrôle par case.
func nav_island(root: Node3D, holes: Array[PackedVector2Array]) -> NavIsland:
	var island := NavIsland.new()
	island.root = root
	island.holes = holes
	for e: UndergroundNetwork.Entrance in net.entrances:
		island.links.append(PackedVector3Array([e.inside, e.outside]))
	for l: UndergroundNetwork.Link in net.links:
		island.links.append(PackedVector3Array([l.top, l.basement]))
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c.role == UndergroundNetwork.Role.LINK:
			continue
		# Centre et vers chaque ouverture : sur une pente, un long polygone a une hauteur moyenne
		# éloignée du centre, l'un des points tombe près d'elle.
		var pts := PackedVector3Array()
		var offs: Array[Vector2] = [Vector2.ZERO]
		for s: int in 4:
			if c.mask & (1 << s):
				offs.append(Vector2(UndergroundNetwork.DIRS[s]) * PROBE_REACH)
		for o: Vector2 in offs:
			var w: Vector2 = net.to_world(net.cell_center(at) + o)
			pts.append(Vector3(w.x, shapes.floor_at(c, o) + PROBE_LIFT, w.y))
		island.probes.append(pts)
	return island


## Trous du terrain au-dessus des tranchées (quadrilatères monde).
func trench_holes() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var half: float = net.cell * 0.5
	var corridor: UndergroundModule = UndergroundModules.by_id(&"couloir")
	var hw: float = corridor.half_width + UndergroundShapes.WALL_T
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c.role != UndergroundNetwork.Role.TRENCH:
			continue
		var along: bool = c.rise_dir % 2 == 0
		var ext := Vector2(half, hw) if along else Vector2(hw, half)
		var center: Vector2 = net.cell_center(at)
		var q := PackedVector2Array()
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			q.append(net.to_world(center + ext * k))
		out.append(q)
	return out
