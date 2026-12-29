class_name UndergroundBuilder
extends RefCounted
## Nœuds d'un réseau : racine placée dans le monde (repère du réseau), un tronçon par bloc de
## CHUNK x CHUNK cases (parois de terre maillées depuis le champ UndergroundField, collision
## de la même surface, cadres de portail vers les escaliers, habillage en MultiMesh, portée de
## visibilité), escaliers des caves (volumes en planches), zone intérieure (audio) et îlot de
## navigation. Avec ou sans l'asset, la surface et les collisions sont les mêmes.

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
## Cadre de portail vers un escalier de cave : épaisseur, débord autour de la porte (m).
const PORTAL_T := 0.25
const PORTAL_SIDE := 1.0
const PORTAL_TOP := 0.9

var net: UndergroundNetwork
var tuning: UndergroundTuning
var kit: UndergroundKit
var field: UndergroundField
var stairs: UndergroundStairShapes
var corridor: UndergroundModule
## Vrai si le boisage de l'asset est importé (rendu « kit »).
var real: bool = false
## Relief du terrain (ctx.height) : les murs des tranchées et des puits s'arrêtent à terrain +
## trench_curb (null : à ground_top, plat).
var terrain: MapGrid
## Surfaces de terre déjà calculées (ou à noter).
var memo := WorldMemo.new()


func _init(p_net: UndergroundNetwork, p_tuning: UndergroundTuning, p_kit: UndergroundKit) -> void:
	net = p_net
	tuning = p_tuning
	kit = p_kit
	field = UndergroundField.new(net)
	stairs = UndergroundStairShapes.new(net, tuning)
	corridor = UndergroundModules.by_id(&"couloir")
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
	var mesher := UndergroundChunkSurfaces.new()
	mesher.net = net
	mesher.memo = memo
	mesher.y_range = y_range
	mesher.clip = _clip_height if terrain != null else Callable()
	var surfaces: Dictionary[Vector2i, UndergroundSurface] = mesher.build(chunks)
	for key: Vector2i in chunks:
		_chunk(root, key, chunks[key], surfaces[key])
	for l: UndergroundNetwork.Link in net.links:
		_stair(root, l)
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var sc: UndergroundNetwork.Cell = net.get_cell(at)
		if sc.shaft > 0.0:
			root.add_child(_ladder(sc))
	root.add_child(_zone())
	return root


func _chunk(root: Node3D, key: Vector2i, cells: Array, surf: UndergroundSurface) -> void:
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [key.x, key.y]
	root.add_child(node)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.set_meta(&"surface", &"stone")
	node.add_child(body)
	var dresser := UndergroundDresser.new(net, kit, field)
	var portals: Array[UndergroundShapes.Solid] = []
	for at: Vector2i in cells:
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if not UndergroundField.meshed(c):
			continue
		dresser.dress(c)
		_portals(c, portals)
	var mesh: ArrayMesh = surf.mesh(UndergroundPlaceholders.earth(kit))
	if mesh != null:
		var cs := CollisionShape3D.new()
		cs.name = "Earth"
		cs.shape = surf.shape()
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_earth"
		mi.mesh = mesh
		mi.visibility_range_end = VISIBLE
		mi.visibility_range_end_margin = VISIBLE_MARGIN
		node.add_child(mi)
	UndergroundMesher.add_collisions(body, portals)
	var groups: Dictionary[StringName, Array] = {}
	if not portals.is_empty():
		groups[&"planks"] = portals
	for p: Array in dresser.props:
		var pcs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = p[1]
		pcs.shape = b
		pcs.transform = p[0]
		body.add_child(pcs)
	_meshes(node, groups)
	_multimeshes(node, dresser.instances)


## Hauteurs (y monde) à mailler pour une case : sous son sol le plus bas, au-dessus de la plus
## haute voûte qui l'atteint ; jusqu'en haut des murs d'une tranchée (et de son mur de tête).
func y_range(c: UndergroundNetwork.Cell) -> Vector2:
	var lo: float = INF
	var hi: float = -INF
	var half: float = net.cell * 0.5
	for q: Vector2 in [Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]:
		var y: float = UndergroundShapes.new(net).floor_at(c, q)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	var top: float = c.ceil
	var trench_top: float = -INF
	for s: int in 4:
		var nb: UndergroundNetwork.Cell = net.get_cell(c.at + UndergroundNetwork.DIRS[s])
		if not UndergroundField.meshed(nb):
			continue
		top = maxf(top, nb.ceil)
		if nb.role == UndergroundNetwork.Role.TRENCH:
			trench_top = maxf(trench_top, nb.ground_top)
	var y_hi: float = hi + top + UndergroundField.CEIL_AMP + 2.0 * UndergroundField.V
	if c.role == UndergroundNetwork.Role.TRENCH:
		y_hi = maxf(c.ground_top, hi + 0.5)
	if c.shaft > 0.0:
		y_hi = maxf(y_hi, c.ground_top)
	y_hi = maxf(y_hi, trench_top)
	return Vector2(lo - 2.0 * UndergroundField.V, y_hi)


## Cadre de planches au bord d'une case qui donne sur un escalier de cave : ferme l'anneau entre
## la paroi de terre et la porte de l'escalier (largeur et hauteur d'un couloir).
func _portals(c: UndergroundNetwork.Cell, out: Array[UndergroundShapes.Solid]) -> void:
	var half: float = net.cell * 0.5
	var hw: float = corridor.half_width
	var top: float = corridor.ceiling
	for s: int in 4:
		var nb: UndergroundNetwork.Cell = net.get_cell(c.at + UndergroundNetwork.DIRS[s])
		if c.mask & (1 << s) == 0 or nb == null or nb.role != UndergroundNetwork.Role.LINK:
			continue
		for sg: float in [-1.0, 1.0]:
			out.append(_slab(c, s, half - PORTAL_T, half, sg * hw, sg * (hw + PORTAL_SIDE), -0.3, top + PORTAL_TOP))
		out.append(_slab(c, s, half - PORTAL_T, half, -hw - PORTAL_SIDE, hw + PORTAL_SIDE, top, top + PORTAL_TOP))


## Boîte dans le repère du côté s (u vers l'extérieur, v en travers), hauteurs depuis le sol.
func _slab(c: UndergroundNetwork.Cell, s: int, u0: float, u1: float, v0: float, v1: float, b: float, t: float) -> UndergroundShapes.Solid:
	var du := Vector2(UndergroundNetwork.DIRS[s])
	var dv := Vector2(-du.y, du.x)
	var p: Vector2 = du * u0 + dv * v0
	var q: Vector2 = du * u1 + dv * v1
	var lo := Vector2(minf(p.x, q.x), minf(p.y, q.y))
	var hi := Vector2(maxf(p.x, q.x), maxf(p.y, q.y))
	var center: Vector2 = net.cell_center(c.at)
	var y: float = net.level_y(c.level)
	var sol := UndergroundShapes.Solid.new()
	sol.role = UndergroundShapes.CAP
	for layer: float in [b, t]:
		for k: Vector2 in [lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)]:
			sol.pts.append(Vector3(center.x + k.x, y + layer, center.y + k.y))
	return sol


func _group(groups: Dictionary[StringName, Array], mat: StringName) -> Array:
	if not groups.has(mat):
		groups[mat] = []
	return groups[mat]


func _material(id: StringName) -> Material:
	if id == &"kit_ground":
		return UndergroundPlaceholders.ground_from(kit)
	if id == &"planks":
		return UndergroundPlaceholders.planks()
	if id == &"earth":
		return UndergroundPlaceholders.earth(kit)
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
		# Puits cuvelé de planches, sol de terre battue au pied.
		var mat: StringName = &"wood" if s.role == UndergroundStairShapes.RAIL else (&"earth" if s.role == UndergroundShapes.FLOOR else &"planks")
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
		# Un puits ne se descend qu'à l'échelle : pas de lien pour les monstres.
		if e.kind != UndergroundEntranceType.Kind.SHAFT:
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
		var offs: Array[Vector2] = [walk_offset(c, Vector2.ZERO)]
		for s: int in 4:
			if c.mask & (1 << s):
				offs.append(Vector2(UndergroundNetwork.DIRS[s]) * PROBE_REACH)
		for o: Vector2 in offs:
			var w: Vector2 = net.to_world(net.cell_center(at) + o)
			pts.append(Vector3(w.x, field.floor_at(c, o) + PROBE_LIFT, w.y))
		island.probes.append(pts)
	return island


## Point de passage d'une case (repère de la case) : son centre, ou le milieu de l'arc d'un
## virage (le centre d'un virage est contre la paroi extérieure). o non nul : rendu tel quel.
func walk_offset(c: UndergroundNetwork.Cell, o: Vector2) -> Vector2:
	if o != Vector2.ZERO:
		return o
	return field.walk_point(c)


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
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var sc: UndergroundNetwork.Cell = net.get_cell(at)
		if sc.shaft <= 0.0:
			continue
		var sq := PackedVector2Array()
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			sq.append(net.to_world(net.cell_center(at) + k * sc.shaft))
		out.append(sq)
	return out


## Haut des murs d'une tranchée ou d'un puits en (x, z) (repère du réseau) : terrain + margelle.
func _clip_height(x: float, z: float) -> float:
	return terrain.sample(net.to_world(Vector2(x, z))) + tuning.trench_curb


## Échelle d'un puits : contre la paroi du fond (opposée à la galerie), du sol à la margelle.
func _ladder(c: UndergroundNetwork.Cell) -> Node3D:
	var back := Vector2.ZERO
	for s: int in 4:
		if c.mask & (1 << s):
			back = -Vector2(UndergroundNetwork.DIRS[s])
	var center: Vector2 = net.cell_center(c.at)
	var foot: Vector2 = center + back * (c.shaft - 0.08)
	var y0: float = field.floor_at(c, foot - center)
	var bottom := Vector3(foot.x, y0, foot.y)
	var face := Vector3(-back.x, 0.0, -back.y)
	return UndergroundLadder.make(bottom, c.ground_top - y0 + 0.15, face, Vector3(back.x, 0.0, back.y))
