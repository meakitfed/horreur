class_name VanInterior
extends Node3D
## Intérieur fermé d'une camionnette de matériel (caisse arrière), construit en primitives : se
## monte en quelques millisecondes, sans aucun chargement. VanDressing remplace ensuite les
## matériaux unis par ceux du catalogue et ajoute quelques objets, en tâche de fond.
## Repère local : x latéral, z longitudinal (avant = -z, côté cabine), y = 0 au plancher.
## Rien ne bouge physiquement : la conduite n'est qu'une illusion (secousses de la vue, sons).

const LENGTH: float = 3.4
const WIDTH: float = 1.8
const HEIGHT: float = 1.95
const WALL: float = 0.06
const BENCH_DEPTH: float = 0.42
const BENCH_HEIGHT: float = 0.45
## Places debout dans l'allée centrale (le joueur n'a pas de position assise), de l'avant à l'arrière.
const SPOTS: Array[Vector3] = [Vector3(0.0, 0.02, -1.05), Vector3(0.0, 0.02, -0.35), Vector3(0.0, 0.02, 0.35), Vector3(0.0, 0.02, 1.05)]
const LAMP_COLOR := Color(1.0, 0.72, 0.42)
const RADIO_COLOR := Color(1.0, 0.55, 0.18)
const STREET_COLOR := Color(0.62, 0.72, 1.0)

## Lumière du plafonnier (vacille, pilotée par VanIntro) et son ampoule émissive.
var lamp: OmniLight3D
var lamp_bulb: StandardMaterial3D
## Pivot du plafonnier (balance aux cahots).
var lamp_pivot: Node3D
## Radio : point d'émission du son, lumière du cadran et son matériau.
var radio: Node3D
var radio_light: OmniLight3D
var radio_dial: StandardMaterial3D
## Vitres arrière (nuit opaque) et lueur des lampadaires qui défilent.
var window_glass: StandardMaterial3D
var street_light: OmniLight3D
## Meshes par emplacement de matériau (&"wall", &"floor", &"ceiling", &"bench", &"rib", &"case") :
## VanDressing y pose les matériaux du catalogue.
var slots: Dictionary[StringName, Array] = {}
## Points où VanDressing pose les objets du catalogue (nom -> position locale du dessous).
var prop_spots: Dictionary[StringName, Vector3] = {}

var _body: StaticBody3D


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = &"Shell"
	_body.set_meta(&"surface", &"wood")  # Plancher en contreplaqué.
	add_child(_body)
	_build_shell()
	_build_benches()
	_build_cargo()
	_build_lamp()
	_build_radio()
	_build_windows()


## Transformation (locale) de la place n° index (bouclée s'il y a plus de joueurs que de places).
func spot(index: int) -> Vector3:
	return SPOTS[posmod(index, SPOTS.size())]


## Boîte englobante de l'espace intérieur (repère local), pour les tests et les contrôles.
func inner_box() -> AABB:
	return AABB(Vector3(-WIDTH * 0.5, 0.0, -LENGTH * 0.5), Vector3(WIDTH, HEIGHT, LENGTH))


# --------------------------------------------------------------------------- caisse

func _build_shell() -> void:
	var hw: float = WIDTH * 0.5
	var hl: float = LENGTH * 0.5
	var t: float = WALL
	_solid(&"floor", Vector3(WIDTH + 2.0 * t, t, LENGTH + 2.0 * t), Vector3(0.0, -t * 0.5, 0.0), Color(0.24, 0.2, 0.16))
	_solid(&"ceiling", Vector3(WIDTH + 2.0 * t, t, LENGTH + 2.0 * t), Vector3(0.0, HEIGHT + t * 0.5, 0.0), Color(0.3, 0.31, 0.3))
	for side: float in [-1.0, 1.0]:
		_solid(&"wall", Vector3(t, HEIGHT, LENGTH), Vector3(side * (hw + t * 0.5), HEIGHT * 0.5, 0.0), Color(0.26, 0.3, 0.27))
	_solid(&"wall", Vector3(WIDTH, HEIGHT, t), Vector3(0.0, HEIGHT * 0.5, -hl - t * 0.5), Color(0.26, 0.3, 0.27))
	_solid(&"wall", Vector3(WIDTH, HEIGHT, t), Vector3(0.0, HEIGHT * 0.5, hl + t * 0.5), Color(0.26, 0.3, 0.27))
	# Membrures : montants sur les flancs, arceaux au plafond, rail d'arrimage.
	var z: float = -hl + 0.3
	while z < hl - 0.1:
		for side: float in [-1.0, 1.0]:
			_visual(&"rib", Vector3(0.05, HEIGHT - BENCH_HEIGHT, 0.06), Vector3(side * (hw - 0.025), BENCH_HEIGHT + (HEIGHT - BENCH_HEIGHT) * 0.5, z), Color(0.2, 0.21, 0.2))
		_visual(&"rib", Vector3(WIDTH, 0.05, 0.06), Vector3(0.0, HEIGHT - 0.025, z), Color(0.2, 0.21, 0.2))
		z += 0.55
	for side: float in [-1.0, 1.0]:
		_visual(&"rib", Vector3(0.03, 0.04, LENGTH), Vector3(side * (hw - 0.05), 1.15, 0.0), Color(0.18, 0.18, 0.17))
	# Portes arrière : joint central et poignées ; cloison de la cabine : renfort.
	_visual(&"rib", Vector3(0.02, HEIGHT - 0.1, 0.02), Vector3(0.0, HEIGHT * 0.5, hl - 0.01), Color(0.05, 0.05, 0.05))
	for side: float in [-1.0, 1.0]:
		_visual(&"rib", Vector3(0.03, 0.18, 0.04), Vector3(side * 0.08, 1.0, hl - 0.03), Color(0.12, 0.12, 0.12))
	_visual(&"rib", Vector3(WIDTH, 0.06, 0.05), Vector3(0.0, 1.0, -hl + 0.025), Color(0.2, 0.21, 0.2))


func _build_benches() -> void:
	var hw: float = WIDTH * 0.5
	for side: float in [-1.0, 1.0]:
		var x: float = side * (hw - BENCH_DEPTH * 0.5)
		# Coffre métallique (passage de roue dessous) et coussin de skaï râpé.
		_solid(&"rib", Vector3(BENCH_DEPTH, BENCH_HEIGHT - 0.08, 2.0), Vector3(x, (BENCH_HEIGHT - 0.08) * 0.5, -0.4), Color(0.2, 0.21, 0.2))
		_solid(&"bench", Vector3(BENCH_DEPTH - 0.02, 0.08, 1.96), Vector3(x, BENCH_HEIGHT - 0.04, -0.4), Color(0.16, 0.12, 0.1))
		_visual(&"bench", Vector3(0.06, 0.42, 1.8), Vector3(side * (hw - 0.04), BENCH_HEIGHT + 0.3, -0.4), Color(0.16, 0.12, 0.1))


## Arrière : caisse de matériel métallique, place pour les cartons (catalogue), roue de secours.
func _build_cargo() -> void:
	var hw: float = WIDTH * 0.5
	var hl: float = LENGTH * 0.5
	_solid(&"case", Vector3(0.62, 0.42, 0.45), Vector3(hw - 0.33, 0.21, hl - 0.3), Color(0.22, 0.2, 0.17))
	_visual(&"rib", Vector3(0.64, 0.03, 0.47), Vector3(hw - 0.33, 0.3, hl - 0.3), Color(0.1, 0.1, 0.1))
	prop_spots[&"box_top"] = Vector3(hw - 0.33, 0.42, hl - 0.3)
	prop_spots[&"box_side"] = Vector3(hw - 0.3, 0.0, hl - 0.85)
	prop_spots[&"bench_left"] = Vector3(-hw + 0.2, BENCH_HEIGHT, -0.9)
	prop_spots[&"floor_front"] = Vector3(-0.62, 0.0, -1.56)
	var tire := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.17
	torus.outer_radius = 0.32
	tire.mesh = torus
	tire.material_override = _plain(Color(0.04, 0.04, 0.04), 0.95)
	tire.position = Vector3(-hw + 0.12, 0.34, hl - 0.36)
	tire.rotation = Vector3(0.0, 0.0, PI * 0.5 - 0.15)
	add_child(tire)
	_collide(Vector3(0.2, 0.66, 0.66), tire.position)


func _build_lamp() -> void:
	lamp_pivot = Node3D.new()
	lamp_pivot.name = &"Lamp"
	lamp_pivot.position = Vector3(0.0, HEIGHT, -0.1)
	add_child(lamp_pivot)
	var housing := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.09
	cyl.bottom_radius = 0.11
	cyl.height = 0.05
	housing.mesh = cyl
	housing.material_override = _plain(Color(0.15, 0.15, 0.14), 0.6)
	housing.position = Vector3(0.0, -0.025, 0.0)
	lamp_pivot.add_child(housing)
	var bulb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.075
	sphere.height = 0.06
	bulb.mesh = sphere
	lamp_bulb = _plain(Color(1.0, 0.9, 0.75), 0.3)
	lamp_bulb.emission_enabled = true
	lamp_bulb.emission = LAMP_COLOR
	lamp_bulb.emission_energy_multiplier = 2.0
	bulb.material_override = lamp_bulb
	bulb.position = Vector3(0.0, -0.06, 0.0)
	lamp_pivot.add_child(bulb)
	lamp = OmniLight3D.new()
	lamp.light_color = LAMP_COLOR
	lamp.light_energy = 0.9
	lamp.omni_range = 4.0
	lamp.omni_attenuation = 1.3
	lamp.shadow_enabled = true
	lamp.position = Vector3(0.0, -0.15, 0.0)
	lamp_pivot.add_child(lamp)


## Vieille radio fixée sur une tablette contre la cloison de la cabine, cadran éclairé.
func _build_radio() -> void:
	var hl: float = LENGTH * 0.5
	_solid(&"rib", Vector3(0.7, 0.03, 0.26), Vector3(0.0, 1.17, -hl + 0.13), Color(0.2, 0.21, 0.2))
	radio = Node3D.new()
	radio.name = &"Radio"
	radio.position = Vector3(0.0, 1.185, -hl + 0.14)
	add_child(radio)
	_visual(&"", Vector3(0.36, 0.16, 0.2), Vector3(0.0, 0.08, 0.0), Color(0.08, 0.08, 0.075), radio)
	var dial := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.05)
	dial.mesh = quad
	radio_dial = _plain(Color(0.3, 0.2, 0.08), 0.4)
	radio_dial.emission_enabled = true
	radio_dial.emission = RADIO_COLOR
	radio_dial.emission_energy_multiplier = 1.6
	dial.material_override = radio_dial
	dial.position = Vector3(-0.06, 0.1, 0.101)
	radio.add_child(dial)
	for i: int in 2:
		var knob := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.018
		c.bottom_radius = 0.02
		c.height = 0.02
		knob.mesh = c
		knob.material_override = _plain(Color(0.6, 0.58, 0.52), 0.35)
		knob.position = Vector3(0.07 + 0.06 * i, 0.06, 0.11)
		knob.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		radio.add_child(knob)
	_visual(&"", Vector3(0.008, 0.38, 0.008), Vector3(0.15, 0.34, -0.05), Color(0.5, 0.5, 0.5), radio)
	radio_light = OmniLight3D.new()
	radio_light.light_color = RADIO_COLOR
	radio_light.light_energy = 0.25
	radio_light.omni_range = 1.1
	radio_light.position = Vector3(0.0, 0.1, 0.2)
	radio.add_child(radio_light)


## Deux hublots sur les portes arrière et un sur la cloison : nuit noire, lueur des lampadaires.
func _build_windows() -> void:
	var hl: float = LENGTH * 0.5
	window_glass = _plain(Color(0.01, 0.012, 0.02), 0.08)
	window_glass.metallic = 0.4
	window_glass.emission_enabled = true
	window_glass.emission = STREET_COLOR
	window_glass.emission_energy_multiplier = 0.02
	for side: float in [-1.0, 1.0]:
		_window(Vector3(0.36, 0.3, 0.01), Vector3(side * 0.42, 1.4, hl - 0.003))
	_window(Vector3(0.6, 0.22, 0.01), Vector3(0.0, 1.62, -hl + 0.003))
	street_light = OmniLight3D.new()
	street_light.light_color = STREET_COLOR
	street_light.light_energy = 0.0
	street_light.omni_range = 3.2
	street_light.position = Vector3(0.0, 1.45, hl - 0.15)
	add_child(street_light)


func _window(size: Vector3, pos: Vector3) -> void:
	var frame := _visual(&"", size + Vector3(0.05, 0.05, 0.0), pos, Color(0.06, 0.06, 0.06))
	frame.position.z += -0.002 * signf(pos.z)
	var glass := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	glass.mesh = box
	glass.material_override = window_glass
	glass.position = pos - Vector3(0.0, 0.0, 0.006 * signf(pos.z))
	add_child(glass)


# --------------------------------------------------------------------------- aides

## Pièce visible et solide (collision dans Shell).
func _solid(slot: StringName, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	_collide(size, pos)
	return _visual(slot, size, pos, color)


func _visual(slot: StringName, size: Vector3, pos: Vector3, color: Color, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _plain(color, 0.8)
	mi.position = pos
	parent.add_child(mi)
	if not slot.is_empty():
		if not slots.has(slot):
			slots[slot] = []
		slots[slot].append(mi)
	return mi


func _collide(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	_body.add_child(cs)


static func _plain(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
