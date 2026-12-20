class_name UndergroundDresser
extends RefCounted
## Habillage d'une case (repère du réseau) : cadres de boisage là où la galerie est boisée
## (Cell.timbered, bouches de tunnel, dépôts), voie ferrée décentrée, wagonnets et caisses
## (chances du module, ou de l'archétype pour une salle). Les parois de terre viennent du champ
## (UndergroundField), pas d'ici. Chaque morceau vient du kit (asset importé) ou de sa version
## provisoire. Sortie : instances [maillage, transformation] (regroupées en MultiMesh par le
## constructeur) et boîtes de collision des objets posés (dimensions provisoires fixes).

## Décalage de la voie vers un côté du couloir (laisse le passage à côté d'un wagonnet).
const RAIL_OFFSET := 0.35
## Retrait d'une caisse ou d'un wagonnet de salle par rapport au mur (m).
const PROP_INSET := 0.25
## Pas de quantification des profils de boisage provisoire (m) : limite le nombre de maillages.
const TIMBER_Q := 0.1

var net: UndergroundNetwork
var kit: UndergroundKit
var field: UndergroundField
## Sorties.
var instances: Array[Array] = []
var props: Array[Array] = []


func _init(p_net: UndergroundNetwork, p_kit: UndergroundKit, p_field: UndergroundField) -> void:
	net = p_net
	kit = p_kit
	field = p_field


func dress(c: UndergroundNetwork.Cell) -> void:
	var m: UndergroundModule = UndergroundModules.by_id(c.module)
	# Pied d'un puits : rien (l'échelle et le passage restent libres).
	if m == null or m.shape == UndergroundModule.Shape.STAIR or c.shaft > 0.0:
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
	# Tranchée à ciel ouvert : pas de cadre (rien à soutenir).
	if m.shape == UndergroundModule.Shape.TRENCH:
		return
	var crate: float = m.crate_chance
	var cart: float = m.cart_chance
	if c.room_id >= 0:
		var t: UndergroundRoomType = UndergroundRoomTypes.by_id(net.rooms[c.room_id].type)
		if t != null:
			crate = t.crate_chance
			cart = t.cart_chance
		if c.timbered:
			_timber(c, 0, -half, half, _wall(c) - 0.1, c.ceil - c.arch)
	else:
		var top: float = c.ceil - c.arch * 0.6
		if axis >= 0:
			if c.timbered:
				_timber(c, axis, -half, 0.0, c.hw, top)
				_timber(c, axis, 0.0, half, c.hw, top)
			if m.rails:
				_rails(c, m, axis, rng)
		# Pas de cadres dans les culs-de-sac ni les croisements : seulement les tronçons droits
		# (et les pentes), où un boisage soutient vraiment la galerie.
	if rng.randf() < crate:
		_wall_prop(c, &"crates", rng)
	if c.room_id >= 0 and rng.randf() < cart:
		_wall_prop(c, &"cart", rng)


## Distance du centre de la case à sa paroi nominale (m).
func _wall(c: UndergroundNetwork.Cell) -> float:
	return net.cell * 0.5 - UndergroundRoomPlacer.INSET if c.room_id >= 0 else c.hw


## Côté (0 ou 1) d'une case droite (deux ouvertures opposées, ou pente), -1 sinon.
func _straight_axis(c: UndergroundNetwork.Cell) -> int:
	if c.is_slope():
		return c.rise_dir % 2
	if c.mask == (UndergroundNetwork.E | UndergroundNetwork.W):
		return 0
	if c.mask == (UndergroundNetwork.S | UndergroundNetwork.N):
		return 1
	return -1


## Pose le morceau p de u0 à u1 le long du côté s (u vers l'extérieur), au sol de la case.
func _along(c: UndergroundNetwork.Cell, p: UndergroundKit.Piece, s: int, u0: float, u1: float, v: float = 0.0, scale_len: bool = true, scale_zy := Vector2.ONE) -> void:
	var du := Vector2(UndergroundNetwork.DIRS[s])
	var dv := Vector2(-du.y, du.x)
	var center: Vector2 = net.cell_center(c.at)
	var q0: Vector2 = du * u0 + dv * v
	var q1: Vector2 = du * u1 + dv * v
	var p0 := Vector3(center.x + q0.x, field.floor_at(c, q0), center.y + q0.y)
	var p1 := Vector3(center.x + q1.x, field.floor_at(c, q1), center.y + q1.y)
	var x_axis: Vector3 = p1 - p0
	var length: float = x_axis.length()
	if length < 0.01:
		return
	x_axis /= length
	var z_axis: Vector3 = Vector3(-x_axis.z, 0.0, x_axis.x).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	var k: float = length / p.length if scale_len else 1.0
	var basis := Basis(x_axis * k, y_axis * scale_zy.y, z_axis * scale_zy.x)
	var xf := Transform3D(basis, p0) * Transform3D(Basis.IDENTITY, Vector3(-p.x0, 0.0, 0.0))
	_place(p, xf, 1.0)


func _place(p: UndergroundKit.Piece, xf: Transform3D, _w: float) -> void:
	for i: int in p.meshes.size():
		instances.append([p.meshes[i], xf * p.xforms[i]])


func _piece(id: StringName, hw: float, h: float) -> UndergroundKit.Piece:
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
	return p if p != null else UndergroundPlaceholders.piece(id, hw, h)


## Cadres de boisage de u0 à u1 le long du côté s, à la demi-largeur hw et à la hauteur h.
func _timber(c: UndergroundNetwork.Cell, s: int, u0: float, u1: float, hw: float, h: float) -> void:
	var qhw: float = snappedf(hw, TIMBER_Q)
	var qh: float = snappedf(h, TIMBER_Q)
	var p: UndergroundKit.Piece = UndergroundKit.load_piece(kit.timber)
	if p == null:
		_along(c, UndergroundPlaceholders.piece(&"timber", qhw, qh), s, u0, u1)
		return
	# Asset : mis à l'échelle du profil de la galerie (largeur, hauteur).
	var k := Vector2(qhw / maxf(p.half_z, 0.01), qh / maxf(p.height, 0.01))
	_along(c, p, s, u0, u1, 0.0, true, k)


func _rails(c: UndergroundNetwork.Cell, m: UndergroundModule, axis: int, rng: RandomNumberGenerator) -> void:
	var p: UndergroundKit.Piece = _piece(&"rails", c.hw, c.ceil)
	var half: float = net.cell * 0.5
	var n: int = maxi(1, roundi(net.cell / p.length))
	var seg: float = net.cell / n
	for i: int in n:
		_along(c, p, axis, -half + i * seg, -half + (i + 1) * seg, -RAIL_OFFSET)
	if c.is_slope() or rng.randf() >= m.cart_chance:
		return
	var cart: UndergroundKit.Piece = _piece(&"cart", c.hw, c.ceil)
	var u0: float = rng.randf_range(-half, half - UndergroundPlaceholders.CART.x)
	_along(c, cart, axis, u0, u0 + UndergroundPlaceholders.CART.x, -RAIL_OFFSET)
	_prop_box(c, axis, u0, u0 + UndergroundPlaceholders.CART.x, -RAIL_OFFSET, UndergroundPlaceholders.CART)


## Objet contre un mur fermé (ou dans un coin de salle).
func _wall_prop(c: UndergroundNetwork.Cell, id: StringName, rng: RandomNumberGenerator) -> void:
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
	var wall: float = _wall(c)
	var v: float = -(wall - PROP_INSET - size.z * 0.5)
	var span: float = wall - PROP_INSET - size.x * 0.5
	if span < 0.0:
		return
	var mid: float = rng.randf_range(-span, span) if c.room_id >= 0 else 0.0
	var u0: float = mid - size.x * 0.5
	# v est mesuré vers la gauche du sens « along » ; le mur s est à droite (côté -v).
	_along(c, _piece(id, c.hw, c.ceil), along, u0, u0 + size.x, v, false)
	_prop_box(c, along, u0, u0 + size.x, v, size)


func _prop_box(c: UndergroundNetwork.Cell, s: int, u0: float, u1: float, v: float, size: Vector3) -> void:
	var du := Vector2(UndergroundNetwork.DIRS[s])
	var dv := Vector2(-du.y, du.x)
	var q: Vector2 = du * (u0 + u1) * 0.5 + dv * v
	var center: Vector2 = net.cell_center(c.at)
	var pos := Vector3(center.x + q.x, field.floor_at(c, q) + size.y * 0.5, center.y + q.y)
	var basis := Basis(Vector3(du.x, 0.0, du.y), Vector3.UP, Vector3(dv.x, 0.0, dv.y))
	props.append([Transform3D(basis, pos), size])


func _cell_xform(c: UndergroundNetwork.Cell) -> Transform3D:
	var center: Vector2 = net.cell_center(c.at)
	return Transform3D(Basis(Vector3.UP, -c.turn * PI * 0.5), Vector3(center.x, net.level_y(c.level), center.y))
