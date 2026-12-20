class_name UndergroundPrims
extends RefCounted
## Primitives d'air de chaque case pour UndergroundField : bras vers les ouvertures, virage en
## arc, rond de croisement, fond arrondi des culs-de-sac, salle. Profil (demi-largeur, plafond)
## raccordé au bord commun de deux cases. Repère du réseau.


enum Kind { SEG, PAD, ARC, ROOM, SHAFT }

## Relief des parois d'un puits (m) : orifice net en surface.
const SHAFT_AMP := 0.08


## Primitive d'air (repère du réseau).
class Prim:
	var kind: int = Kind.SEG
	## Case qui donne le sol (pente comprise).
	var cell: UndergroundNetwork.Cell
	## SEG : origine (centre de case) et direction ; abscisses de début / fin ; abscisse où la
	## demi-largeur et le plafond passent de (hw0, c0) à (hw1, c1). PAD : centre. ARC : coin,
	## u et w = directions des deux ouvertures.
	var a := Vector2.ZERO
	var u := Vector2.RIGHT
	var w := Vector2.DOWN
	var t0: float = 0.0
	var t1: float = 0.0
	var taper: float = 1.0
	var hw0: float = 1.25
	var hw1: float = 1.25
	var c0: float = 2.3
	var c1: float = 2.3
	var arch: float = 0.25
	## Réglés par _prim() (WALL_AMP, RUBBLE du champ) : une valeur par défaut tirée de
	## UndergroundField ici fait une dépendance cyclique que l'analyseur ne résout pas.
	var amp: float = 0.0
	var rubble: float = 0.0
	var open_top: bool = false
	var room: UndergroundNetwork.Room
	var rect := Rect2()


var net: UndergroundNetwork
var corridor: UndergroundModule
var half: float = 3.0
var _room_prims: Dictionary[int, Prim] = {}


func _init(p_net: UndergroundNetwork, p_corridor: UndergroundModule) -> void:
	net = p_net
	corridor = p_corridor
	half = net.cell * 0.5


## Ajoute à out les primitives de la case c (maillée).
func build(c: UndergroundNetwork.Cell, out: Array) -> void:
	var center: Vector2 = net.cell_center(c.at)
	if c.shaft > 0.0:
		# Puits carré à ciel ouvert au centre (a = centre, hw0 = demi-côté), parois peu bosselées.
		var sh := _prim(c, Kind.SHAFT)
		sh.a = center
		sh.hw0 = c.shaft + UndergroundField.TRENCH_MARGIN
		sh.c0 = c.ceil
		sh.open_top = true
		sh.rubble = 0.0
		sh.amp = SHAFT_AMP
		out.append(sh)
	var open: Array[int] = []
	for s: int in 4:
		if c.mask & (1 << s):
			open.append(s)
	var trench: bool = c.role == UndergroundNetwork.Role.TRENCH
	var hw: float = corridor.half_width + UndergroundShapes.WALL_T + UndergroundField.TRENCH_MARGIN if trench else c.hw
	if c.room_id >= 0:
		out.append(_room_prim(c))
		for s: int in open:
			var nb: UndergroundNetwork.Cell = net.get_cell(c.at + UndergroundNetwork.DIRS[s])
			if nb == null or nb.room_id != c.room_id:
				var e: Vector2 = _edge(c, nb, hw)
				out.append(_seg(c, center, s, -e.x, half + UndergroundField.EXT, e.x, e.x, e.y, e.y, nb))
		return
	var corner: bool = open.size() == 2 and (open[1] - open[0]) % 2 == 1 and not c.is_slope() and not trench
	if corner:
		var arc := _prim(c, Kind.ARC)
		var du := Vector2(UndergroundNetwork.DIRS[open[0]])
		var dw := Vector2(UndergroundNetwork.DIRS[open[1]])
		arc.a = center + (du + dw) * half
		arc.u = du
		arc.w = dw
		arc.hw0 = hw
		arc.c0 = c.ceil
		out.append(arc)
	for s: int in open:
		var nb: UndergroundNetwork.Cell = net.get_cell(c.at + UndergroundNetwork.DIRS[s])
		var e: Vector2 = _edge(c, nb, hw)
		var reach: float = half + UndergroundField.EXT
		if trench and nb == null:
			reach = half + UndergroundField.TRENCH_EXIT_EXT
		elif trench and nb != null and nb.role != UndergroundNetwork.Role.TRENCH:
			reach = half
		if corner:
			out.append(_seg(c, center, s, half - 0.8, reach, e.x, e.x, e.y, e.y, nb))
		else:
			# Le bras part d'en deçà du centre : deux bras opposés se recouvrent (pas de couture).
			out.append(_seg(c, center, s, -hw, reach, hw, e.x, c.ceil, e.y, nb))
	if open.size() >= 3:
		var pad := _prim(c, Kind.PAD)
		pad.a = center
		var r: float = hw
		for s: int in open:
			r = maxf(r, _edge(c, net.get_cell(c.at + UndergroundNetwork.DIRS[s]), hw).x)
		pad.hw0 = minf(r * UndergroundField.PAD_K, half - UndergroundField.V - UndergroundField.WALL_AMP)
		pad.c0 = c.ceil
		out.append(pad)
	elif open.size() == 1 and not trench:
		# Le fond (relief compris) reste dans la case : au-delà, rien ne le maillerait.
		var back: int = (open[0] + 2) % 4
		var reach: float = clampf(half - hw - UndergroundField.WALL_AMP - UndergroundField.V, 0.0, UndergroundField.DEAD_END_REACH)
		out.append(_seg(c, center, back, -hw, reach, hw, hw, c.ceil, c.ceil, null))
		var end := _prim(c, Kind.PAD)
		end.a = center + Vector2(UndergroundNetwork.DIRS[back]) * reach
		end.hw0 = hw
		end.c0 = c.ceil
		out.append(end)


## Profil au bord commun avec nb : (demi-largeur, plafond).
func _edge(c: UndergroundNetwork.Cell, nb: UndergroundNetwork.Cell, hw: float) -> Vector2:
	if nb == null:
		return Vector2(hw, c.ceil)
	if nb.role == UndergroundNetwork.Role.LINK:
		return Vector2(corridor.half_width, corridor.ceiling)
	if c.room_id >= 0 and nb.room_id >= 0:
		return Vector2(corridor.half_width, minf(c.ceil, nb.ceil))
	if c.room_id >= 0:
		return Vector2(nb.hw, nb.ceil)
	if nb.room_id >= 0:
		return Vector2(hw, c.ceil)
	var nb_hw: float = nb.hw
	if nb.role == UndergroundNetwork.Role.TRENCH:
		nb_hw = corridor.half_width + UndergroundShapes.WALL_T + UndergroundField.TRENCH_MARGIN
	return Vector2((hw + nb_hw) * 0.5, (c.ceil + nb.ceil) * 0.5)


func _prim(c: UndergroundNetwork.Cell, kind: int) -> Prim:
	var p := Prim.new()
	p.kind = kind
	p.cell = c
	p.arch = c.arch
	p.amp = UndergroundField.WALL_AMP
	p.rubble = UndergroundField.RUBBLE
	p.open_top = c.role == UndergroundNetwork.Role.TRENCH
	return p


func _seg(c: UndergroundNetwork.Cell, center: Vector2, s: int, t0: float, t1: float, hw0: float, hw1: float,
		c0: float, c1: float, nb: UndergroundNetwork.Cell) -> Prim:
	var p := _prim(c, Kind.SEG)
	p.a = center
	p.u = Vector2(UndergroundNetwork.DIRS[s])
	p.t0 = t0
	p.t1 = t1
	p.taper = half
	p.hw0 = hw0
	p.hw1 = hw1
	p.c0 = c0
	p.c1 = c1
	if nb != null and nb.role == UndergroundNetwork.Role.LINK:
		p.rubble = 0.0
	return p


func _room_prim(c: UndergroundNetwork.Cell) -> Prim:
	if _room_prims.has(c.room_id):
		return _room_prims[c.room_id]
	var r: UndergroundNetwork.Room = net.rooms[c.room_id]
	var t: UndergroundRoomType = UndergroundRoomTypes.by_id(r.type)
	var p := _prim(c, Kind.ROOM)
	p.room = r
	p.rect = r.rect(net.cell).grow(-UndergroundRoomPlacer.INSET)
	p.hw0 = UndergroundField.ROOM_BAND
	p.c0 = c.ceil
	p.arch = c.arch
	p.amp = minf(t.wall_amp, UndergroundField.MAX_ROOM_AMP) if t != null else UndergroundField.WALL_AMP
	_room_prims[c.room_id] = p
	return p
