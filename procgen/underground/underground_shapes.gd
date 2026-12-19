class_name UndergroundShapes
extends RefCounted
## Volumes pleins d'une case (repère du réseau) : sol, murs, plafond, linteaux, et enveloppe de
## roche (visuelle). Fonction pure de la case et de son module : les collisions, le maillage
## provisoire et les tests en dérivent. Chaque volume = un pied rectangulaire (dans le repère de
## la case) extrudé entre deux hauteurs relatives au sol (qui suit la pente).
## Règle d'étanchéité : chaque côté ouvert est une « porte » de demi-largeur PORT_HW et de hauteur
## port_ceiling au bord de la case ; tout le reste est fermé par les volumes de la case elle-même.

## Épaisseurs (m) : murs, sol, plafond.
const WALL_T := 0.3
const FLOOR_T := 0.4
const CEIL_T := 0.3
## Enveloppe de roche (visuelle) : hauteur sous la voûte.
const ENV_H := 3.8

## Rôles des volumes.
const FLOOR := &"floor"
const CEIL_CORE := &"ceil_core"
const CEIL_ARM := &"ceil_arm"
const CAP := &"cap"
const ARM := &"arm_wall"
const LINTEL := &"lintel"
const ENV := &"env"


class Solid:
	## 8 coins : 4 du bas puis 4 du haut, dans le même ordre (repère du réseau).
	var pts := PackedVector3Array()
	var role: StringName
	## Boîte alignée (case plate) : collision en BoxShape3D.
	var box: bool = true


## Profil d'une case : demi-largeur intérieure, plafond, porte.
class Profile:
	var r: float = 1.12
	var port_hw: float = 1.12
	var ceiling: float = 2.0
	var port_ceiling: float = 2.0
	var open_top: bool = false
	var top_abs: float = 0.0


var net: UndergroundNetwork
var corridor: UndergroundModule


func _init(p_net: UndergroundNetwork) -> void:
	net = p_net
	corridor = UndergroundModules.by_id(&"couloir")


## Volumes pleins (collisions) d'une case de galerie, de pente, d'entrée ou de tranchée.
func cell_solids(c: UndergroundNetwork.Cell) -> Array[Solid]:
	var m: UndergroundModule = UndergroundModules.by_id(c.module)
	var p := Profile.new()
	p.r = m.half_width if m != null else corridor.half_width
	p.port_hw = corridor.half_width
	p.ceiling = m.ceiling if m != null else corridor.ceiling
	p.port_ceiling = corridor.ceiling
	if c.role == UndergroundNetwork.Role.TRENCH:
		p.open_top = true
		p.top_abs = c.ground_top
	return _solids(c, p, false)


## Enveloppe de roche d'une case (visuelle, au bord de la case), pour l'habillage du kit.
func envelope_solids(c: UndergroundNetwork.Cell) -> Array[Solid]:
	if c.role == UndergroundNetwork.Role.TRENCH:
		return []
	var p := Profile.new()
	p.r = net.cell * 0.5 - WALL_T
	p.port_hw = p.r
	p.ceiling = ENV_H
	p.port_ceiling = ENV_H
	return _solids(c, p, true)


func _solids(c: UndergroundNetwork.Cell, p: Profile, env: bool) -> Array[Solid]:
	var out: Array[Solid] = []
	var half: float = net.cell * 0.5
	var top: float = p.ceiling + CEIL_T
	if not env:
		out.append(_solid(c, Rect2(-half, -half, net.cell, net.cell), -FLOOR_T, 0.0, FLOOR))
	if not p.open_top:
		var core: float = p.r + WALL_T
		out.append(_solid(c, Rect2(-core, -core, 2.0 * core, 2.0 * core), p.ceiling, top, ENV if env else CEIL_CORE))
	for s: int in 4:
		var open: bool = c.mask & (1 << s) != 0
		if open:
			if p.r < half:
				for sg: float in [-1.0, 1.0]:
					out.append(_side(c, p, s, p.r, half, sg * p.port_hw, sg * (p.port_hw + WALL_T), ENV if env else ARM))
				if not p.open_top:
					out.append(_side(c, p, s, p.r, half, -p.port_hw - WALL_T, p.port_hw + WALL_T, ENV if env else CEIL_ARM, p.ceiling, top))
			if p.r > p.port_hw:
				for sg: float in [-1.0, 1.0]:
					out.append(_side(c, p, s, p.r, p.r + WALL_T, sg * p.port_hw, sg * (p.r + WALL_T), ENV if env else CAP))
			if not p.open_top and p.ceiling > p.port_ceiling + 0.01:
				out.append(_side(c, p, s, half - WALL_T, half, -p.port_hw - WALL_T, p.port_hw + WALL_T, ENV if env else LINTEL, p.port_ceiling, top))
		else:
			out.append(_side(c, p, s, p.r, p.r + WALL_T, -p.r - WALL_T, p.r + WALL_T, ENV if env else CAP))
	if p.open_top and not env:
		_headwall(c, p, out)
	return out


## Tranchée : au-dessus de la bouche du tunnel (côté intérieur), mur jusqu'au haut des murs.
func _headwall(c: UndergroundNetwork.Cell, p: Profile, out: Array[Solid]) -> void:
	var inner: int = (c.rise_dir + 2) % 4
	var nb: UndergroundNetwork.Cell = net.get_cell(c.at + UndergroundNetwork.DIRS[inner])
	if nb != null and nb.role == UndergroundNetwork.Role.TRENCH:
		return
	var half: float = net.cell * 0.5
	var s: Solid = _side(c, p, inner, half - WALL_T, half, -p.port_hw - WALL_T, p.port_hw + WALL_T, LINTEL, p.port_ceiling, 0.0)
	for k: int in range(4, 8):
		s.pts[k].y = p.top_abs
	out.append(s)


## Volume dans le repère du côté s (u vers l'extérieur, v en travers), de u0 à u1, v0 à v1.
## Hauteurs : de -FLOOR_T au plafond (ou au haut absolu d'une tranchée) sauf b / t donnés.
func _side(c: UndergroundNetwork.Cell, p: Profile, s: int, u0: float, u1: float, v0: float, v1: float,
		role: StringName, b: float = -FLOOR_T, t: float = NAN) -> Solid:
	var du := Vector2(UndergroundNetwork.DIRS[s])
	var dv := Vector2(-du.y, du.x)
	var a: Vector2 = du * u0 + dv * v0
	var z: Vector2 = du * u1 + dv * v1
	var rect := Rect2(Vector2(minf(a.x, z.x), minf(a.y, z.y)), (a - z).abs())
	var top: float = t if not is_nan(t) else p.ceiling + CEIL_T
	var sol: Solid = _solid(c, rect, b, top, role)
	if p.open_top and is_nan(t):
		for k: int in range(4, 8):
			sol.pts[k].y = p.top_abs
		sol.box = false
	return sol


## Pied rect (repère de la case), du sol + b au sol + t.
func _solid(c: UndergroundNetwork.Cell, rect: Rect2, b: float, t: float, role: StringName) -> Solid:
	var s := Solid.new()
	s.role = role
	s.box = not c.is_slope()
	var center: Vector2 = net.cell_center(c.at)
	for layer: float in [b, t]:
		for q: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			s.pts.append(Vector3(center.x + q.x, floor_at(c, q) + layer, center.y + q.y))
	return s


## Hauteur du sol (y monde) au point q du repère de la case.
func floor_at(c: UndergroundNetwork.Cell, q: Vector2) -> float:
	var y: float = net.level_y(c.level)
	if c.rise_dir < 0:
		return y
	var t: float = q.dot(Vector2(UndergroundNetwork.DIRS[c.rise_dir])) / net.cell + 0.5
	return y + c.rise * t
