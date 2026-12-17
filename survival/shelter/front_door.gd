class_name FrontDoor
extends Node3D
## Porte d'entrée d'une maison vue par la survie (nœud « FrontDoorShelter », enfant de la maison,
## repère de la maison ; créé par SurvivalShelter chez tous, même chemin partout).
## - Visée (Area3D de la couche Interactable.LAYER, côté intérieur, contre la porte) : invite
##   « Barricader (2/3 critères) », active seulement si le joueur local tient un objet à
##   composant Barricade et que la porte n'est pas barricadée (sinon le regard la traverse et
##   la porte garde son invite « Ouvrir / Fermer »).
## - Barricade posée : planches (StaticBody3D, couche 1) contre la face intérieure de la porte :
##   le battant ne peut plus s'ouvrir (il bute dessus) et personne ne passe, joueurs ni monstres
##   (le battant laisse passer les créatures, pas les planches). Invite « Retirer la barricade »,
##   atteignable seulement de l'intérieur (de dehors, le battant arrête le regard).
## - Réseau : net_route_interact adresse la demande à SurvivalShelter.net_front_door(graine) ;
##   l'état (barricadée ou non) vient de l'hôte (SurvivalShelter.set_barricade).

const NODE_NAME := &"FrontDoorShelter"
const PROMPT_BARRICADE := "Barricader (%s critères)"
const PROMPT_REMOVE := "Retirer la barricade"
## Planches : épaisseur, écart à la face du mur, débord de chaque côté de l'ouverture (m).
const THICKNESS := 0.08
const GAP := 0.02
const OVERLAP := 0.15
## Profondeur de la zone de visée (m, côté intérieur).
const AIM_DEPTH := 0.3

var shelter: Node
var house_seed: int = 0
var report: ShelterReport
## Battant de la porte d'entrée (HouseDoor de la maison).
var door: HouseDoor
## Repère de la face intérieure de l'ouverture au niveau du plancher (z vers l'intérieur).
var face := Transform3D.IDENTITY
var size := Vector2(0.95, 2.05)
var barricaded: bool = false
var aim: Interactable
var _board: StaticBody3D


## Porte d'entrée d'une maison (null si la maison n'a pas de porte d'entrée qui se ferme).
static func create(house: ProceduralHouse, p_report: ShelterReport, p_shelter: Node) -> FrontDoor:
	var info: OpeningsData.DoorInfo = FrontDoorCriterion.front_door_info(house)
	if info == null:
		return null
	var f := FrontDoor.new()
	f.name = NODE_NAME
	f.shelter = p_shelter
	f.house_seed = house.house_seed
	f.report = p_report
	f.door = info.door
	var o: HousePlan.Opening = info.opening
	var inside: int = 1 - OpeningsData.outside_side(info.wall, o)
	f.face = OpeningsData.face_xf(info.wall, o, inside, house.ctx.level(o.level).floor_y + o.bottom)
	f.size = Vector2(o.width, o.top - o.bottom)
	return f


func _ready() -> void:
	var area := Area3D.new()
	area.name = "Aim"
	area.collision_layer = Interactable.LAYER
	area.collision_mask = 0
	area.monitoring = false
	area.add_child(_box(Vector3(size.x, size.y, AIM_DEPTH), Vector3(0.0, size.y * 0.5, AIM_DEPTH * 0.5)))
	area.transform = face
	aim = Interactable.new()
	aim.prompt = PROMPT_BARRICADE % (report.score_text() if report != null else "?")
	aim.enabled = false
	aim.interacted.connect(_on_interacted)
	area.add_child(aim)
	add_child(area)


## Visée active ou non selon l'objet en main du joueur local (appelé par SurvivalShelter).
func refresh(holding_barricade: bool) -> void:
	if aim != null:
		aim.enabled = holding_barricade and not barricaded


## Pose (true) ou retire (false) les planches (chez tous, état de l'hôte).
func set_barricaded(on: bool) -> void:
	barricaded = on
	if on and _board == null:
		_board = _make_board()
		add_child(_board)
		if door != null and is_instance_valid(door):
			door.net_set_open(false)
	elif not on and _board != null:
		remove_child(_board)
		_board.queue_free()
		_board = null
	if aim != null and on:
		aim.enabled = false


## Centre global de la porte (portée des demandes).
func center() -> Vector3:
	return global_transform * (face * Vector3(0.0, size.y * 0.5, 0.0))


## Où les mains travaillent : la planche du milieu, face intérieure.
func hand_point() -> Vector3:
	return global_transform * (face * Vector3(0.0, size.y * 0.58, GAP + THICKNESS))


## Adresse réseau (NetInteract) : une demande à l'hôte, pas l'interaction rejouée.
func net_route_interact(_it: Interactable) -> Array:
	if shelter == null or not is_instance_valid(shelter):
		return []
	return [shelter, &"net_front_door", [house_seed]]


## Sans aiguillage réseau (tests, outils) : demande directe du joueur local.
func _on_interacted(by: Node3D) -> void:
	if shelter != null and (by == null or not by.has_method(&"is_local_player") or bool(by.call(&"is_local_player"))):
		shelter.call(&"net_front_door", house_seed)


func _make_board() -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = "Barricade"
	b.collision_layer = 1
	b.collision_mask = 0
	b.set_meta(&"surface", &"wood")
	b.transform = face
	var w: float = size.x + 2.0 * OVERLAP
	var z: float = GAP + THICKNESS * 0.5
	b.add_child(_box(Vector3(w, size.y, THICKNESS), Vector3(0.0, size.y * 0.5, z)))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.3, 0.18)
	mat.roughness = 0.9
	# Planches clouées en travers, légèrement de biais.
	var heights: Array[float] = [0.25, 0.5, 0.78]
	for i: int in heights.size():
		var mi := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(w, 0.16, THICKNESS * 0.5)
		mi.mesh = m
		mi.material_override = mat
		mi.position = Vector3(0.0, size.y * heights[i], z)
		mi.rotation.z = (0.08 if i % 2 == 0 else -0.06)
		b.add_child(mi)
	var it := Interactable.new()
	it.prompt = PROMPT_REMOVE
	it.interacted.connect(_on_interacted)
	b.add_child(it)
	return b


static func _box(box_size: Vector3, pos: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	cs.shape = box
	cs.position = pos
	return cs
