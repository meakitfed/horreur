class_name VanDressing
extends Node
## Habillage de la camionnette avec le catalogue (assets/library) : matériaux (tôle rouillée,
## plancher, skaï) et objets (cartons, lanterne, pied-de-biche, bidon). Chargés sur les threads de
## chargement pendant que l'intérieur nu est déjà affiché ; posés dès qu'ils sont prêts.
## Sans affichage (tests), chargement direct : le rendu factice n'aime pas les textures créées
## depuis plusieurs threads (voir AssetPrewarm).

const LIB: String = "res://assets/library/"
## Emplacement de VanInterior.slots -> [matériau du catalogue, teinte, échelle du triplanar].
const MATERIALS: Dictionary[StringName, Array] = {
	&"wall": ["textures/metal_rust/green_metal_rust/green_metal_rust.tres", Color(0.55, 0.6, 0.55), 1.2],
	&"ceiling": ["textures/metal_rust/rusty_metal_sheet/rusty_metal_sheet.tres", Color(0.6, 0.6, 0.6), 1.0],
	&"floor": ["textures/floor_wood/old_planks_02/old_planks_02.tres", Color(0.7, 0.65, 0.6), 0.8],
	&"rib": ["textures/metal_rust/rusty_metal_02/rusty_metal_02.tres", Color(0.6, 0.6, 0.6), 2.0],
	&"case": ["textures/metal_rust/rusty_metal_03/rusty_metal_03.tres", Color(0.7, 0.68, 0.62), 2.0],
	&"bench": ["textures/fabric/Fabric001/Fabric001.tres", Color(0.25, 0.18, 0.15), 2.5],
}
## Objet du catalogue -> [emplacement (VanInterior.prop_spots), rotation y (degrés)].
const PROPS: Dictionary[String, Array] = {
	"models/box/cardboard_box_01/cardboard_box_01.gltf": [&"box_side", 12.0],
	"models/light_table/Lantern_01/Lantern_01.gltf": [&"floor_front", 30.0],
	"models/tool/crowbar_01/crowbar_01.gltf": [&"bench_left", 80.0],
	"models/bottle/metal_jug/metal_jug.gltf": [&"box_top", -20.0],
}

var interior: VanInterior

var _pending: PackedStringArray = []
var _threaded: bool = false


func _ready() -> void:
	_threaded = DisplayServer.get_name() != "headless"
	for path: String in _all_paths():
		if not ResourceLoader.exists(path):
			continue
		if _threaded and not ResourceLoader.has_cached(path):
			if ResourceLoader.load_threaded_request(path) == OK:
				_pending.append(path)
				continue
		_pending.append(path)
	if not _threaded:
		_apply_ready.call_deferred()


func _process(_delta: float) -> void:
	if _threaded:
		_apply_ready()


## Pose tout ce qui est chargé ; s'arrête quand il ne reste rien.
func _apply_ready() -> void:
	for path: String in _pending.duplicate():
		var res: Resource
		if _threaded and not ResourceLoader.has_cached(path):
			var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			res = ResourceLoader.load_threaded_get(path) if status == ResourceLoader.THREAD_LOAD_LOADED else null
		else:
			res = load(path)
		_pending.erase(path)
		if res != null and is_instance_valid(interior):
			_apply(path, res)
	if _pending.is_empty():
		set_process(false)


func _apply(path: String, res: Resource) -> void:
	var rel: String = path.trim_prefix(LIB)
	for slot: StringName in MATERIALS:
		var def: Array = MATERIALS[slot]
		if def[0] == rel and res is BaseMaterial3D:
			var mat: BaseMaterial3D = (res as BaseMaterial3D).duplicate()
			mat.albedo_color = def[1]
			mat.uv1_triplanar = true
			mat.uv1_scale = Vector3.ONE * float(def[2])
			for mi: MeshInstance3D in interior.slots.get(slot, []):
				mi.material_override = mat
	if PROPS.has(rel) and res is PackedScene:
		var def: Array = PROPS[rel]
		var model: Node3D = (res as PackedScene).instantiate()
		interior.add_child(model)
		model.rotation_degrees.y = float(def[1])
		_place_on(model, interior.prop_spots.get(def[0], Vector3.ZERO))


## Pose le modèle debout sur ce point (le dessous de sa boîte englobante au niveau du point).
static func _place_on(model: Node3D, at: Vector3) -> void:
	var box := AABB()
	var first: bool = true
	for mi: Node in model.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var b: AABB = model.transform * (model.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var offset: Vector3 = Vector3(box.get_center().x - model.position.x, box.position.y - model.position.y, box.get_center().z - model.position.z)
	model.position = at - offset


static func _all_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for slot: StringName in MATERIALS:
		out.append(LIB + String(MATERIALS[slot][0]))
	for rel: String in PROPS:
		out.append(LIB + rel)
	return out
