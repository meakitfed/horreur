class_name UndergroundDresser
extends RefCounted
## Habillage d'une case (repère du réseau) : boisage le long des couloirs, voûte de roche sur
## les cases droites (asset seulement), voie ferrée décentrée, wagonnets et caisses. Chaque
## morceau vient du kit (asset importé) ou de sa version provisoire. Sortie : instances
## [maillage, transformation] (regroupées en MultiMesh par le constructeur) et boîtes de collision
## des objets posés (dimensions provisoires fixes : identiques avec ou sans l'asset).

## Décalage de la voie vers un côté du couloir (laisse le passage à côté d'un wagonnet).
const RAIL_OFFSET := 0.35
## Retrait d'une caisse ou d'un wagonnet de salle par rapport au mur (m).
const PROP_INSET := 0.25

var net: UndergroundNetwork
var kit: UndergroundKit
var shapes: UndergroundShapes
## Sorties.
var instances: Array[Array] = []
var props: Array[Array] = []


func _init(p_net: UndergroundNetwork, p_kit: UndergroundKit, p_shapes: UndergroundShapes) -> void:
	net = p_net
	kit = p_kit
	shapes = p_shapes


func dress(c: UndergroundNetwork.Cell) -> void:
	var m: UndergroundModule = UndergroundModules.by_id(c.module)
	if m == null or m.shape == UndergroundModule.Shape.STAIR:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d/%d/%d" % [net.id, c.at.x, c.at.y])
	if not m.scene_path.is_empty() and ResourceLoader.exists(m.scene_path):
		var custom: UndergroundKit.Piece = UndergroundKit.load_piece(m.scene_path)
		if custom != null:
			_place(custom, _cell_xform(c), 1.0)
			return
	var half: float = net.cell * 0.5
	var axis: int = _straight_axis(c)
	if m.shape == UndergroundModule.Shape.TRENCH:
		_timber(c, m, (c.rise_dir + 2) % 4, half - 0.4, half)
		return
	if m.shape != UndergroundModule.Shape.ROOM:
		if axis >= 0:
			_timber(c, m, axis, -half, 0.0)
			_timber(c, m, axis, 0.0, half)
			_shell(c, axis, rng)
			if m.rails:
				_rails(c, m, axis, rng)
		elif c.open_count() == 1:
			var s: int = _first_open(c)
			_timber(c, m, s, -m.half_width, half)
			_shell(c, s, rng)
		else:
			for s: int in 4:
				if c.mask & (1 << s):
					_timber(c, m, s, m.half_width, half)
	if rng.randf() < m.crate_chance:
		_wall_prop(c, m, &"crates", rng)
	if m.shape == UndergroundModule.Shape.ROOM and rng.randf() < m.cart_chance:
		_wall_prop(c, m, &"cart", rng)


## Côté (0 ou 1) d'une case droite (deux ouvertures opposées, ou pente), -1 sinon.
func _straight_axis(c: UndergroundNetwork.Cell) -> int:
	if c.is_slope():
		return c.rise_dir % 2
	if c.mask == (UndergroundNetwork.E | UndergroundNetwork.W):
		return 0
	if c.mask == (UndergroundNetwork.S | UndergroundNetwork.N):
		return 1
	return -1


func _first_open(c: UndergroundNetwork.Cell) -> int:
	for s: int in 4:
		if c.mask & (1 << s):
			return s
	return 0


## Pose le morceau p de u0 à u1 le long du côté s (u vers l'extérieur), au sol de la case.
func _along(c: UndergroundNetwork.Cell, p: UndergroundKit.Piece, s: int, u0: float, u1: float, v: float = 0.0, scale_len: bool = true) -> void:
	var du := Vector2(UndergroundNetwork.DIRS[s])
	var dv := Vector2(-du.y, du.x)
	var center: Vector2 = net.cell_center(c.at)
	var q0: Vector2 = du * u0 + dv * v
	var q1: Vector2 = du * u1 + dv * v
	var p0 := Vector3(center.x + q0.x, shapes.floor_at(c, q0), center.y + q0.y)
	var p1 := Vector3(center.x + q1.x, shapes.floor_at(c, q1), center.y + q1.y)
	var x_axis: Vector3 = p1 - p0
	var length: float = x_axis.length()
	if length < 0.01:
		return
	x_axis /= length
	var z_axis: Vector3 = Vector3(-x_axis.z, 0.0, x_axis.x).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	var k: float = length / p.length if scale_len else 1.0
	var basis := Basis(x_axis * k, y_axis, z_axis)
	var xf := Transform3D(basis, p0) * Transform3D(Basis.IDENTITY, Vector3(-p.x0, 0.0, 0.0))
	_place(p, xf, 1.0)


func _place(p: UndergroundKit.Piece, xf: Transform3D, _w: float) -> void:
	for i: int in p.meshes.size():
		instances.append([p.meshes[i], xf * p.xforms[i]])


func _piece(id: StringName, m: UndergroundModule) -> UndergroundKit.Piece:
	var path: String = ""
	match id:
		&"timber":
			path = kit.timber
		&"rails":
			path = kit.rails
		&"cart":
			path = kit.cart
		&"crates":
			path = kit.crates
	var p: UndergroundKit.Piece = UndergroundKit.load_piece(path)
	return p if p != null else UndergroundPlaceholders.piece(id, m.half_width, m.ceiling)


func _timber(c: UndergroundNetwork.Cell, m: UndergroundModule, s: int, u0: float, u1: float) -> void:
	_along(c, _piece(&"timber", m), s, u0, u1)


## Voûte de roche (asset seulement : sans lui, l'enveloppe provisoire suffit).
func _shell(c: UndergroundNetwork.Cell, s: int, rng: RandomNumberGenerator) -> void:
	if kit.rock_shells.is_empty():
		return
	var p: UndergroundKit.Piece = UndergroundKit.load_piece(kit.rock_shells[rng.randi_range(0, kit.rock_shells.size() - 1)])
	if p == null:
		return
	var half: float = net.cell * 0.5
	_along(c, p, s, -half, half)


func _rails(c: UndergroundNetwork.Cell, m: UndergroundModule, axis: int, rng: RandomNumberGenerator) -> void:
	var p: UndergroundKit.Piece = _piece(&"rails", m)
	var half: float = net.cell * 0.5
	var n: int = maxi(1, roundi(net.cell / p.length))
	var seg: float = net.cell / n
	for i: int in n:
		_along(c, p, axis, -half + i * seg, -half + (i + 1) * seg, -RAIL_OFFSET)
	if c.is_slope() or rng.randf() >= m.cart_chance:
		return
	var cart: UndergroundKit.Piece = _piece(&"cart", m)
	var u0: float = rng.randf_range(-half, half - UndergroundPlaceholders.CART.x)
	_along(c, cart, axis, u0, u0 + UndergroundPlaceholders.CART.x, -RAIL_OFFSET)
	_prop_box(c, axis, u0, u0 + UndergroundPlaceholders.CART.x, -RAIL_OFFSET, UndergroundPlaceholders.CART)


## Objet contre un mur fermé (ou dans un coin de salle).
func _wall_prop(c: UndergroundNetwork.Cell, m: UndergroundModule, id: StringName, rng: RandomNumberGenerator) -> void:
	var closed: Array[int] = []
	for s: int in 4:
		if c.mask & (1 << s) == 0:
			closed.append(s)
	if closed.is_empty():
		return
	var s: int = closed[rng.randi_range(0, closed.size() - 1)]
	var size: Vector3 = UndergroundPlaceholders.CART if id == &"cart" else Vector3(2.0 * UndergroundPlaceholders.CRATE + 0.05, 2.0 * UndergroundPlaceholders.CRATE, UndergroundPlaceholders.CRATE)
	# Le long du mur : axe perpendiculaire au côté s, contre lui.
	var along: int = (s + 1) % 4
	var v: float = -(m.half_width - PROP_INSET - size.z * 0.5)
	var span: float = m.half_width - PROP_INSET - size.x * 0.5
	if span < 0.0:
		return
	var mid: float = rng.randf_range(-span, span) if m.shape == UndergroundModule.Shape.ROOM else 0.0
	var u0: float = mid - size.x * 0.5
	# v est mesuré vers la gauche du sens « along » ; le mur s est à droite (côté -v).
	_along(c, _piece(id, m), along, u0, u0 + size.x, v, false)
	_prop_box(c, along, u0, u0 + size.x, v, size)


func _prop_box(c: UndergroundNetwork.Cell, s: int, u0: float, u1: float, v: float, size: Vector3) -> void:
	var du := Vector2(UndergroundNetwork.DIRS[s])
	var dv := Vector2(-du.y, du.x)
	var q: Vector2 = du * (u0 + u1) * 0.5 + dv * v
	var center: Vector2 = net.cell_center(c.at)
	var pos := Vector3(center.x + q.x, shapes.floor_at(c, q) + size.y * 0.5, center.y + q.y)
	var basis := Basis(Vector3(du.x, 0.0, du.y), Vector3.UP, Vector3(dv.x, 0.0, dv.y))
	props.append([Transform3D(basis, pos), size])


func _cell_xform(c: UndergroundNetwork.Cell) -> Transform3D:
	var center: Vector2 = net.cell_center(c.at)
	return Transform3D(Basis(Vector3.UP, -c.turn * PI * 0.5), Vector3(center.x, net.level_y(c.level), center.y))
