extends SceneTree
## Images du chien tel qu'en jeu (corps, animations fondues, regard, queue, oreilles), de jour puis de nuit à la
## lampe. Ouvre une fenêtre : à lancer seulement avec l'accord de l'utilisateur.
##   godot --path . --resolution 1280x800 --fixed-fps 60 -s res://tools/chien/apercu_jeu.gd -- <dossier> [filtre]

const SCENE := "res://companions/dog/dog_body.tscn"
## Nom, attitude, allure (vitesse m/s), queue, oreilles, tension, regard (repère du chien ; zéro : aucun), son.
const SHOTS: Array[Array] = [
	["debout", &"", 0.0, &"low", 0.3, 0.0, Vector3.ZERO, &""],
	["regard_gauche", &"", 0.0, &"wag", 0.6, 0.0, Vector3(-2.0, 1.6, -1.2), &""],
	["regard_haut", &"sit", 0.0, &"wag", 0.8, 0.0, Vector3(0.3, 1.8, -1.2), &""],
	["alerte", &"alert", 0.0, &"high", 1.0, 0.6, Vector3(1.5, 0.8, -4.0), &""],
	["grogne", &"growl", 0.0, &"still", -0.8, 0.9, Vector3(0.0, 1.0, -3.0), &"growl"],
	["aboie", &"", 0.0, &"high", 0.8, 0.5, Vector3(0.0, 1.0, -3.0), &"bark"],
	["peur", &"fear", 0.0, &"tucked", -1.0, 1.0, Vector3.ZERO, &"whine"],
	["content", &"happy", 0.0, &"wag_fast", 0.0, 0.0, Vector3(0.0, 1.6, -1.0), &""],
	["couche", &"lie", 0.0, &"low", 0.2, 0.0, Vector3(1.5, 0.8, -2.0), &""],
	["dort", &"sleep", 0.0, &"still", 0.0, 0.0, Vector3.ZERO, &""],
	["ventre", &"belly", 0.0, &"wag", 0.0, 0.0, Vector3.ZERO, &""],
	["marche", &"", 1.1, &"wag", 0.3, 0.0, Vector3.ZERO, &""],
	["trot", &"", 2.7, &"low", 0.3, 0.0, Vector3.ZERO, &""],
	["galop", &"", 6.2, &"low", -0.3, 0.0, Vector3.ZERO, &""],
]

var _dir: String = ""
var _world := Node3D.new()
var _cam := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _lamp := SpotLight3D.new()
var _env := Environment.new()
var _dog: CharacterBody3D
var _body: CompanionBody


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred(args[1] if args.size() > 1 else "")


func _run(filter: String) -> void:
	if DisplayServer.get_name() == "headless":
		push_error("apercu_jeu : rien n'est dessiné en headless.")
		quit(1)
		return
	_build()
	for night: bool in [false, true]:
		_light(night)
		for s: Array in SHOTS:
			var shot: String = s[0]
			if not filter.is_empty() and not shot.contains(filter):
				continue
			await _pose(s)
			await _save("%s_%s" % [shot, "nuit" if night else "jour"])
	quit()


func _build() -> void:
	root.add_child(_world)
	_sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	_sun.shadow_enabled = true
	_world.add_child(_sun)
	_lamp.spot_range = 14.0
	_lamp.spot_angle = 28.0
	_lamp.light_energy = 6.0
	_lamp.shadow_enabled = true
	_cam.add_child(_lamp)
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)
	_cam.fov = 35.0
	_world.add_child(_cam)
	_cam.current = true
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400.0, 1.0, 400.0)
	cs.shape = shape
	ground.add_child(cs)
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.3, 0.27)
	mat.roughness = 1.0
	mi.material_override = mat
	ground.add_child(mi)
	ground.position.y = -0.5
	_world.add_child(ground)
	_dog = (load(SCENE) as PackedScene).instantiate() as CharacterBody3D
	_world.add_child(_dog)
	_body = _dog.get_node(^"Body") as CompanionBody
	_body.remote = true  # Posé par l'outil : pas besoin de navmesh.


func _light(night: bool) -> void:
	_sun.light_energy = 0.02 if night else 1.2
	_lamp.visible = night
	_env.background_color = Color(0.004, 0.005, 0.008) if night else Color(0.55, 0.58, 0.62)
	_env.ambient_light_color = Color(0.3, 0.35, 0.5) if night else Color.WHITE
	_env.ambient_light_energy = 0.02 if night else 0.5


## Tient l'attitude (ou l'allure) deux secondes, son compris, la caméra suivant le chien.
func _pose(s: Array) -> void:
	_dog.position = Vector3.ZERO
	_body.snap()
	_body.pose(s[1] as StringName)
	_body.set_mood(s[3] as StringName, float(s[4]), float(s[5]))
	var speed: float = s[2]
	var look: Vector3 = s[6]
	var sound: StringName = s[7]
	for f: int in 120:
		_dog.position.z -= speed / 60.0
		if look == Vector3.ZERO:
			_body.look_clear()
		else:
			_body.look_at_point(_dog.global_transform * look, 1.0)
		if sound != &"" and f == 113:
			_body.speak(sound, 0.0)
		_cam.position = _dog.position + Vector3(-1.9, 1.15, -2.3)
		_cam.look_at(_dog.position + Vector3.UP * 0.4)
		await process_frame


func _save(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(file_name + ".png"))
