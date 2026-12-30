class_name SandboxRoom
extends Node3D
## Une salle du bac à sable. Repère : porte sur le hall à l'origine, la salle s'étend vers -Z, x centré.
## build() pose ce qui ne bouge pas (murs, meubles : pris dans le navmesh) avant l'ouverture ; populate() pose le
## reste une fois la partie assemblée (game, dogs… de Sandbox).

enum HallSide { NORTH, SOUTH }
enum Wall { BACK, LEFT, RIGHT, FRONT }

const WALL := 0.2

var sandbox: Sandbox
var kit: SandboxKit
var tuning: SandboxTuning
## Taille retenue (largeur, profondeur), donnée par room_size() à la création.
var size := Vector2.ZERO


# --------------------------------------------------------------------------- à surcharger

func id() -> StringName:
	return &""


func title() -> String:
	return ""


## Largeur et profondeur (m), selon le contenu des registres.
func room_size() -> Vector2:
	return Vector2(8.0, 7.0)


func side() -> HallSide:
	return HallSide.NORTH


func has_roof() -> bool:
	return true


## Faux : ouverte sur la cour au fond.
func has_back_wall() -> bool:
	return true


## Structure fixe ; peut rendre la main (await).
func build() -> void:
	pass


## Contenu vivant.
func populate() -> void:
	pass


# --------------------------------------------------------------------------- murs

func setup(p_sandbox: Sandbox) -> void:
	sandbox = p_sandbox
	kit = sandbox.kit
	tuning = sandbox.tuning
	name = String(id()).to_pascal_case()
	size = room_size()


func build_shell() -> void:
	var h: float = tuning.wall_height
	var c: Color = tuning.wall_color
	for s: float in [-1.0, 1.0]:
		kit.block(self, Vector3(WALL, h, size.y), Vector3(s * (size.x + WALL) * 0.5, h * 0.5, -size.y * 0.5), c)
		# Façade : de la porte au milieu du vide qui sépare de la salle voisine.
		var from: float = tuning.door_width * 0.5
		var to: float = (size.x + tuning.room_gap) * 0.5
		kit.block(self, Vector3(to - from, h, WALL), Vector3(s * (from + to) * 0.5, h * 0.5, -WALL * 0.5), c)
	if has_back_wall():
		kit.block(self, Vector3(size.x + WALL * 2.0, h, WALL), Vector3(0.0, h * 0.5, -size.y - WALL * 0.5), c)
	var lintel: float = h - 2.6
	kit.block(self, Vector3(tuning.door_width, lintel, WALL), Vector3(0.0, h - lintel * 0.5, -WALL * 0.5), c)
	kit.label(self, title().to_upper(), Vector3(0.0, h - lintel * 0.5, 0.02), 0.32)
	var across: int = maxi(roundi(size.x / 9.0), 1)
	for i: int in across:
		kit.light(self, Vector3((i + 0.5) * size.x / across - size.x * 0.5, h - 0.35, -minf(size.y * 0.5, 5.0)))


## Toit et retour au hall, posés après le navmesh (un toit y ferait un étage).
func finish_shell() -> void:
	if has_roof():
		var h: float = tuning.wall_height
		kit.block(self, Vector3(size.x + WALL * 2.0, 0.15, size.y + WALL * 2.0), Vector3(0.0, h + 0.075, -size.y * 0.5), tuning.wall_color)
	var back: SandboxPanel = panel("Sortie", 1, Wall.FRONT, tuning.door_width * 0.5 + 0.65)
	back.button(StringName("retour/%s" % id()), "Retour au hall", func(_by: Node3D) -> void: sandbox.go_to_hall())


## Tableau contre un mur, vu de l'intérieur. along : x pour le fond et la façade, distance à la porte sur les côtés.
func panel(text: String, count: int, wall: Wall, along: float, rows: int = SandboxPanel.MAX_ROWS) -> SandboxPanel:
	var p: SandboxPanel = SandboxPanel.create(sandbox, text, count, rows)
	p.transform = on_wall(wall, along)
	add_child(p)
	return p


func on_wall(wall: Wall, along: float) -> Transform3D:
	const OFF := 0.05
	match wall:
		Wall.BACK:
			return Transform3D(Basis.IDENTITY, Vector3(along, 0.0, -size.y + OFF))
		Wall.LEFT:
			return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-size.x * 0.5 + OFF, 0.0, -along))
		Wall.RIGHT:
			return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(size.x * 0.5 - OFF, 0.0, -along))
	return Transform3D(Basis(Vector3.UP, PI), Vector3(along, 0.0, -WALL - OFF))


## Table de `width` m, dessus à TABLE_HEIGHT.
const TABLE_HEIGHT := 0.85

func table(center: Vector3, width: float) -> void:
	kit.block(self, Vector3(width, TABLE_HEIGHT, 0.6), center + Vector3.UP * TABLE_HEIGHT * 0.5, tuning.furniture_color, &"wood")


## Objets de la partie rangés sur une table centrée en `center`, chacun avec son nom ; ils réapparaissent.
func shelve(defs: Array[ItemDef], center: Vector3, prefix: String) -> void:
	for i: int in defs.size():
		var at: Vector3 = center + Vector3((i - (defs.size() - 1) * 0.5) * tuning.item_spacing, TABLE_HEIGHT, 0.0)
		sandbox.stock.put("d:bac_%s_%s" % [prefix, defs[i].id], defs[i].id, to_global(at))
		kit.label(self, defs[i].name, at + Vector3(0.0, -0.14, 0.31), 0.07, tuning.item_spacing - 0.05)
