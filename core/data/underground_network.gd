class_name UndergroundNetwork
extends RefCounted
## Un réseau souterrain (galeries de mine) : grille de cases carrées dans son propre repère
## (origine et lacet dans le plan monde), une case = un module (couloir, virage, salle, pente...).
## Rempli par l'étape underground (procgen/underground), lu par houses (trappes des caves),
## terrain (trous des tranchées d'entrée, via ctx.ground_holes) et navigation (îlot).
## Repère du réseau : x = axe i, z = axe j, y = hauteur monde. Case (i, j) centrée en
## (i * cell, j * cell).

## Côtés d'une case (bits du masque d'ouvertures) : E = +i, S = +j, W = -i, N = -j.
const E := 1
const S := 2
const W := 4
const N := 8
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

## Rôle d'une case.
enum Role { GALLERY, ENTRANCE, TRENCH, LINK }


class Cell:
	var at := Vector2i.ZERO
	## Ouvertures (bits E, S, W, N).
	var mask: int = 0
	var role: int = Role.GALLERY
	## Niveau du sol (0 = le plus haut des galeries) ; pente : niveau du bas.
	var level: int = 0
	## Pente : côté (0..3) vers lequel le sol monte (-1 = case plate). Tranchée : idem.
	var rise_dir: int = -1
	## Montée de la pente sur la case (m) : un pas de niveau, ou moins pour la dernière tranchée.
	var rise: float = 0.0
	## Salle : la case appartient à la salle n° room_id (UndergroundNetwork.rooms).
	var room: bool = false
	var room_id: int = -1
	## Rang de la galerie (0 = galerie principale, large ; 2 = galerie secondaire, étroite).
	var rank: int = 2
	## Profil nominal de la galerie (m) : demi-largeur libre, hauteur sous plafond au milieu,
	## retombée de la voûte sur les côtés. Le bruit des parois ne fait qu'agrandir ce profil.
	var hw: float = 1.25
	var ceil: float = 2.3
	var arch: float = 0.25
	## Boisage (cadres de bois) sur cette case.
	var timbered: bool = false
	## Id du module retenu (UndergroundModules), renseigné après la croissance.
	var module: StringName = &""
	## Quart de tour appliqué au module (0..3) pour faire coïncider ses ouvertures.
	var turn: int = 0
	## Tranchée, puits : hauteur maximale du terrain sur la case + margelle (haut des murs).
	var ground_top: float = 0.0
	## Puits d'entrée au centre de la case : demi-côté (m), 0 si aucun.
	var shaft: float = 0.0
	## Sol de la case en y monde au centre (calculé avec y_ref).
	var floor_y: float = 0.0

	func is_slope() -> bool:
		return rise_dir >= 0

	func open_count() -> int:
		var n: int = 0
		for k: int in 4:
			if mask & (1 << k):
				n += 1
		return n


## Entrée en surface : case de tranchée dont un côté donne sur le terrain.
class Entrance:
	var cell := Vector2i.ZERO
	## Côté (0..3) qui débouche dehors (-1 : puits, débouche vers le haut).
	var side: int = 0
	## Archétype (UndergroundEntranceTypes) et genre (UndergroundEntranceType.Kind : 0 galerie en
	## paroi, 1 puits à échelle).
	var type: StringName = &""
	var kind: int = 0
	## Point dans la tranchée (ou au pied du puits) et point sur le terrain devant (monde).
	var inside := Vector3.ZERO
	var outside := Vector3.ZERO


## Cave reliée : trappe dans le sol du sous-sol, escalier jusqu'au réseau.
class Link:
	var house_seed: int = 0
	var hatch: MineHatch
	## Cases occupées par l'escalier et son passage (du haut vers le bas).
	var cells: Array[Vector2i] = []
	## Case de galerie à laquelle aboutit le passage.
	var joins := Vector2i.ZERO
	## Haut de l'escalier (dans le trou) et point sur le sol de la cave devant la trappe (monde).
	var top := Vector3.ZERO
	var basement := Vector3.ZERO
	## Bas de l'escalier (monde).
	var bottom := Vector3.ZERO
	## Géométrie dans le repère du réseau : sens de descente (côté 0..3), haut de l'escalier
	## (coordonnée le long de l'axe, et en travers), longueur du trou, course de l'escalier,
	## sol de la cave et sol du pied (y monde).
	var side: int = 0
	var a0: float = 0.0
	var across: float = 0.0
	var hole_len: float = 0.0
	var run: float = 0.0
	var y_floor: float = 0.0
	var y_foot: float = 0.0


## Salle : bloc de cases d'un archétype (UndergroundRoomTypes), même niveau, sol plat.
class Room:
	var id: int = 0
	var type: StringName = &""
	var cells: Array[Vector2i] = []
	## Rectangle de cases (bornes incluses).
	var lo := Vector2i.ZERO
	var hi := Vector2i.ZERO
	var level: int = 0
	## Piliers de roche laissés (repère du réseau, x z) et rayon.
	var pillars: PackedVector2Array = PackedVector2Array()
	var pillar_r: float = 1.0
	## Tas d'éboulis au sol : (x, z, hauteur), rayon commun heap_r.
	var heaps: PackedVector3Array = PackedVector3Array()
	var heap_r: float = 2.4

	## Rectangle intérieur (repère du réseau) avant le retrait des parois.
	func rect(cell_size: float) -> Rect2:
		var a := Vector2(lo) * cell_size - Vector2.ONE * cell_size * 0.5
		var b := Vector2(hi) * cell_size + Vector2.ONE * cell_size * 0.5
		return Rect2(a, b - a)


var id: int = 0
## Graine du bruit des parois (tirée par le planificateur).
var noise_seed: int = 0
var origin := Vector2.ZERO
var yaw: float = 0.0
var cell: float = 6.0
## Hauteur monde du sol du niveau 0, et pas entre deux niveaux.
var y_ref: float = 0.0
var step: float = 1.5
var cells: Dictionary[Vector2i, Cell] = {}
var entrances: Array[Entrance] = []
var links: Array[Link] = []
var rooms: Array[Room] = []


func has(at: Vector2i) -> bool:
	return cells.has(at)


func get_cell(at: Vector2i) -> Cell:
	return cells.get(at) as Cell


func add(at: Vector2i) -> Cell:
	var c := Cell.new()
	c.at = at
	cells[at] = c
	return c


## Hauteur monde d'un niveau.
func level_y(level: int) -> float:
	return y_ref + level * step


## Ouvre le passage entre deux cases voisines (les deux côtés).
func connect_cells(a: Vector2i, side: int) -> void:
	var b: Vector2i = a + DIRS[side]
	(cells[a] as Cell).mask |= 1 << side
	if cells.has(b):
		(cells[b] as Cell).mask |= 1 << ((side + 2) % 4)


## Hauteur du sol (y monde) au milieu du côté side d'une case.
func side_floor(c: Cell, side: int) -> float:
	var y: float = level_y(c.level)
	if c.rise_dir < 0:
		return y
	if side == c.rise_dir:
		return y + c.rise
	if side == (c.rise_dir + 2) % 4:
		return y
	return y + c.rise * 0.5


## Repère du réseau -> monde (x, z).
func to_world(p: Vector2) -> Vector2:
	return origin + p.rotated(-yaw)


func to_local(p: Vector2) -> Vector2:
	return (p - origin).rotated(yaw)


func cell_center(at: Vector2i) -> Vector2:
	return Vector2(at) * cell


## Transformation du nœud racine du réseau (repère du réseau -> monde).
func transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(origin.x, 0.0, origin.y))


## Point monde (x, z) dans une case du réseau ? Renvoie la case, ou null.
func cell_at_world(p: Vector2) -> Cell:
	var l: Vector2 = to_local(p) / cell
	return cells.get(Vector2i(roundi(l.x), roundi(l.y))) as Cell


## Signature (tests de déterminisme).
func signature() -> String:
	var keys: Array[Vector2i] = cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var parts: PackedStringArray = ["%d|%.3f,%.3f|%.4f|%.3f" % [id, origin.x, origin.y, yaw, y_ref]]
	for k: Vector2i in keys:
		var c: Cell = cells[k]
		parts.append("%d,%d:%d:%d:%d:%d:%s:%d:%.2f:%.2f" % [k.x, k.y, c.mask, c.role, c.level, c.rise_dir, c.module, c.room_id, c.hw, c.ceil])
	for r: Room in rooms:
		parts.append("R%d:%s:%d" % [r.id, r.type, r.cells.size()])
	for l: Link in links:
		parts.append("L%d" % l.house_seed)
	for e: Entrance in entrances:
		parts.append("E%d,%d:%d:%s" % [e.cell.x, e.cell.y, e.side, e.type])
	return ";".join(parts)
