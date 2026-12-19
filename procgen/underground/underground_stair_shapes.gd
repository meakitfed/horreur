class_name UndergroundStairShapes
extends RefCounted
## Volumes de l'escalier d'une cave reliée (repère du réseau) : rampe sous la trappe (collision ;
## les marches sont visuelles), murs du puits affleurant au sol de la cave, plafond incliné dès
## que la dalle est franchie, élargissement et passage plat jusqu'au bord de case, garde-corps
## autour du trou. Même étanchéité que les cases : la seule ouverture vers la case suivante est
## une porte de la largeur d'un couloir.

## Garde-corps : hauteur, épaisseur.
const RAIL_H := 0.95
const RAIL_T := 0.08
## Marches visuelles : giron.
const TREAD := 0.27

const RAMP := &"ramp"
const STEP := &"step"
const RAIL := &"rail_guard"

var net: UndergroundNetwork
var hw: float = 1.12
var ceiling: float = 2.0
var headroom: float = 2.0
var half_w: float = 0.65


func _init(p_net: UndergroundNetwork, p_tuning: UndergroundTuning) -> void:
	net = p_net
	var corridor: UndergroundModule = UndergroundModules.by_id(&"couloir")
	hw = corridor.half_width
	ceiling = corridor.ceiling
	headroom = p_tuning.stair_headroom
	half_w = p_tuning.hatch_width * 0.5


func solids(l: UndergroundNetwork.Link) -> Array[UndergroundShapes.Solid]:
	var out: Array[UndergroundShapes.Solid] = []
	var d: float = 1.0 if l.side < 2 else -1.0
	var tan_a: float = (l.y_floor - l.y_foot) / l.run
	var a_run: float = l.a0 + d * l.run
	var a_hole: float = l.a0 + d * l.hole_len
	var last: Vector2i = l.cells.back()
	var k_last: int = last.x if l.side % 2 == 0 else last.y
	var a_end: float = (k_last + 0.5 * d) * net.cell
	var T: float = UndergroundShapes.WALL_T
	var FT: float = UndergroundShapes.FLOOR_T
	var CT: float = UndergroundShapes.CEIL_T
	var surf := func(a: float) -> float: return l.y_floor - absf(a - l.a0) * tan_a
	# Rampe (collision des marches).
	out.append(_seg(l, l.a0, a_run, -half_w, half_w, func(a: float) -> float: return surf.call(a) - FT, surf, RAMP))
	# Murs du puits : affleurants au sol de la cave sous le trou, puis sous le plafond incliné.
	for sg: float in [-1.0, 1.0]:
		var v0: float = sg * half_w
		var v1: float = sg * (half_w + T)
		out.append(_seg(l, l.a0 - d * T, a_hole, v0, v1, func(a: float) -> float: return surf.call(a) - FT, func(_a: float) -> float: return l.y_floor, UndergroundShapes.CAP))
		out.append(_seg(l, a_hole, a_run, v0, v1, func(a: float) -> float: return surf.call(a) - FT, func(a: float) -> float: return surf.call(a) + headroom + CT, UndergroundShapes.CAP))
	# Fond du puits, sous le palier.
	out.append(_seg(l, l.a0 - d * T, l.a0, -half_w - T, half_w + T, func(_a: float) -> float: return l.y_foot - FT, func(_a: float) -> float: return l.y_floor, UndergroundShapes.CAP))
	# Plafond incliné, de la dalle franchie au pied.
	out.append(_seg(l, a_hole, a_run, -half_w - T, half_w + T, func(a: float) -> float: return surf.call(a) + headroom, func(a: float) -> float: return surf.call(a) + headroom + CT, UndergroundShapes.CEIL_ARM))
	# Passage plat : sol, murs, plafond ; élargissement au pied de l'escalier.
	var foot_floor := func(_a: float) -> float: return l.y_foot - FT
	var foot_top := func(_a: float) -> float: return l.y_foot + ceiling + CT
	out.append(_seg(l, a_run, a_end, -hw - T, hw + T, foot_floor, func(_a: float) -> float: return l.y_foot, UndergroundShapes.FLOOR))
	out.append(_seg(l, a_run, a_end, -hw - T, hw + T, func(_a: float) -> float: return l.y_foot + ceiling, foot_top, UndergroundShapes.CEIL_ARM))
	for sg: float in [-1.0, 1.0]:
		out.append(_seg(l, a_run, a_end, sg * hw, sg * (hw + T), foot_floor, foot_top, UndergroundShapes.ARM))
		out.append(_seg(l, a_run - d * T, a_run, sg * half_w, sg * (hw + T), foot_floor, func(_a: float) -> float: return l.y_foot + maxf(ceiling, headroom) + CT, UndergroundShapes.CAP))
	# Garde-corps sur le sol de la cave, le long du trou et au bout.
	var rail_b := func(_a: float) -> float: return l.y_floor
	var rail_t := func(_a: float) -> float: return l.y_floor + RAIL_H
	for sg: float in [-1.0, 1.0]:
		out.append(_seg(l, l.a0, a_hole, sg * (half_w + 0.02), sg * (half_w + 0.02 + RAIL_T), rail_b, rail_t, RAIL))
	out.append(_seg(l, a_hole, a_hole + d * RAIL_T, -half_w - RAIL_T, half_w + RAIL_T, rail_b, rail_t, RAIL))
	return out


## Marches visuelles (sans collision) le long de la rampe.
func steps(l: UndergroundNetwork.Link) -> Array[UndergroundShapes.Solid]:
	var out: Array[UndergroundShapes.Solid] = []
	var d: float = 1.0 if l.side < 2 else -1.0
	var n: int = maxi(1, ceili(l.run / TREAD))
	var rise: float = (l.y_floor - l.y_foot) / n
	var tread: float = l.run / n
	for i: int in n:
		var a: float = l.a0 + d * i * tread
		var y_top: float = l.y_floor - (i + 1) * rise
		var y_bot: float = y_top - rise
		out.append(_seg(l, a, a + d * tread, -half_w, half_w, func(_a: float) -> float: return y_bot, func(_a: float) -> float: return y_top, STEP))
	return out


## Volume de a0 à a1 le long de l'axe, v0 à v1 en travers ; bas et haut fonctions de a.
func _seg(l: UndergroundNetwork.Link, a0: float, a1: float, v0: float, v1: float, bot: Callable, top: Callable, role: StringName) -> UndergroundShapes.Solid:
	var s := UndergroundShapes.Solid.new()
	s.role = role
	var lo_a: float = minf(a0, a1)
	var hi_a: float = maxf(a0, a1)
	var lo_v: float = minf(v0, v1) + l.across
	var hi_v: float = maxf(v0, v1) + l.across
	var corners: Array[Vector2] = [Vector2(lo_a, lo_v), Vector2(hi_a, lo_v), Vector2(hi_a, hi_v), Vector2(lo_a, hi_v)]
	for layer: int in 2:
		for q: Vector2 in corners:
			var y: float = float((bot if layer == 0 else top).call(q.x))
			var p: Vector2 = q if l.side % 2 == 0 else Vector2(q.y, q.x)
			s.pts.append(Vector3(p.x, y, p.y))
	s.box = is_equal_approx(s.pts[0].y, s.pts[1].y) and is_equal_approx(s.pts[4].y, s.pts[5].y) and is_equal_approx(s.pts[0].y, s.pts[2].y) and is_equal_approx(s.pts[4].y, s.pts[6].y)
	return s
