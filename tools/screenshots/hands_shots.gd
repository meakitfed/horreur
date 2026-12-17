extends SceneTree
## Planches des mains (rendu réel, fenêtre) : chaque objet tenu par chaque personnage, vu de face
## (corps d'un autre joueur) et en vue subjective, puis quelques actions au contact (porte, objet
## ramassé, manger, frapper). À lancer seulement après accord de l'utilisateur :
##   godot --path . --resolution 1600x900 -s res://tools/screenshots/hands_shots.gd -- <dossier_sortie>

const PLAYER := preload("res://player/player.tscn")
## Actions montrées : id -> point visé devant le joueur (repère du joueur, INF : sans cible).
const ACTIONS: Dictionary[StringName, Vector3] = {
	&"door": Vector3(0.25, 1.05, -0.55),
	&"pickup": Vector3(0.2, 0.05, -0.5),
	&"strike": Vector3.INF,
	&"wave": Vector3.INF,
}
## Objet en main pour une action (sinon rien).
const ACTION_ITEMS: Dictionary[StringName, StringName] = {&"strike": &"barre_de_fer"}
## Secondes d'action avant la photo (proche du contact).
const ACTION_SHOT := 0.3

var _dir: String
var _stage: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	_stage = Node3D.new()
	root.add_child(_stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.1, 0.11, 0.13)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.38, 0.42)
	_stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.4, 0.0)
	_stage.add_child(sun)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position.y = -0.5
	_stage.add_child(floor_body)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_stage.add_child(_cam)
	# Joueur local (vue subjective) et un autre joueur vu de face (corps complet).
	var me: CharacterBody3D = _player(1, Vector3.ZERO)
	var other: CharacterBody3D = _player(2, Vector3(3.0, 0.0, 0.0))
	await _frames(30)
	for i: int in CharacterRoster.count():
		var who: String = CharacterRoster.get_def(i)["id"]
		for p: CharacterBody3D in [me, other]:
			(p.call(&"avatar") as PlayerAvatar).set_character(i)
		for d: ItemDef in SurvivalRegistry.ITEMS:
			for p: CharacterBody3D in [me, other]:
				HeldItemView.show_on(p, d.id)
			await _frames(40)
			await _shoot(me, other, "objet_%s_%s" % [d.id, who])
		for id: StringName in ACTIONS:
			for p: CharacterBody3D in [me, other]:
				HeldItemView.show_on(p, ACTION_ITEMS.get(id, &""))
			await _frames(40)
			for p: CharacterBody3D in [me, other]:
				var at: Vector3 = ACTIONS[id]
				var point: Vector3 = Vector3.INF if at == Vector3.INF else p.global_transform * at
				p.call(&"begin_gesture", id, point)
			await _frames(roundi(ACTION_SHOT * 60.0))
			await _shoot(me, other, "action_%s_%s" % [id, who])
			await _frames(90)
	quit(0)


## Deux photos : de face (autre joueur, 2,2 m) et vue subjective (caméra du joueur local).
func _shoot(me: CharacterBody3D, other: CharacterBody3D, shot: String) -> void:
	var focus: Vector3 = other.global_position + Vector3(0.0, 1.1, 0.0)
	_cam.look_at_from_position(focus + other.global_basis * Vector3(0.6, 0.1, -2.2), focus)
	_cam.current = true
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("mains_%s_face.png" % shot))
	(me.get_node(^"Head/Camera3D") as Camera3D).current = true
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("mains_%s_vue.png" % shot))


func _player(id: int, pos: Vector3) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	p.position = pos
	_stage.add_child(p)
	return p


func _frames(n: int) -> void:
	for f: int in n:
		await process_frame
