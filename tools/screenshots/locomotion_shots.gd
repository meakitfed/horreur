extends SceneTree
## Planches de la locomotion pour la vérification visuelle (ouvre une fenêtre : à lancer seulement avec
## l'accord de l'utilisateur). Un personnage par colonne, vus de trois quarts, images prises en
## mouvement : 8 directions, course, accroupi, arrêt, rotation sur place, saut, escalier.
##   godot --path . --resolution 1600x900 --fixed-fps 60 -s res://tools/screenshots/locomotion_shots.gd -- <dossier>

const DT := 1.0 / 60.0
## Nom, état, vitesse locale (gauche, avant), rotation (°/s), durée avant la photo (s), nombre de photos.
const SHOTS: Array[Array] = [
	["repos", 0, Vector2.ZERO, 0.0, 1.5, 1], ["marche_avant", 0, Vector2(0.0, 2.4), 0.0, 1.0, 4],
	["marche_diagonale", 0, Vector2(1.7, 1.7), 0.0, 1.0, 4], ["marche_gauche", 0, Vector2(2.4, 0.0), 0.0, 1.0, 4],
	["marche_droite", 0, Vector2(-2.4, 0.0), 0.0, 1.0, 4], ["marche_arriere", 0, Vector2(0.0, -2.4), 0.0, 1.0, 4],
	["course", 0, Vector2(0.0, 4.2), 0.0, 1.0, 4], ["arret", 0, Vector2.ZERO, 0.0, 0.1, 4],
	["rotation", 0, Vector2.ZERO, 200.0, 0.25, 4], ["accroupi", 1, Vector2.ZERO, 0.0, 1.0, 1],
	["accroupi_avant", 1, Vector2(0.0, 1.3), 0.0, 1.0, 4], ["accroupi_gauche", 1, Vector2(1.3, 0.0), 0.0, 1.0, 4],
	["saut", 2, Vector2.ZERO, 0.0, 0.3, 1], ["chute", 3, Vector2.ZERO, 0.0, 0.4, 1], ["reception", 0, Vector2.ZERO, 0.0, 0.08, 4],
]

var _dir: String = ""
var _world := Node3D.new()
var _cam := Camera3D.new()
var _bodies: Array[CharacterBody3D] = []
var _anims: Array[CharacterAnimator] = []


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.shadow_enabled = true
	_world.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.58, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.5
	_world.add_child(env)
	_box(Vector3(200.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0))
	_cam.fov = 35.0
	_world.add_child(_cam)
	_cam.current = true
	for i: int in CharacterRoster.count():
		var b := CharacterBody3D.new()
		var m: CharacterModel = CharacterModel.create(i)
		b.add_child(m)
		b.position.x = (i - 1.5) * 1.5
		_world.add_child(b)
		_bodies.append(b)
		_anims.append(CharacterAnimator.create(m, 2.4, 4.2, 1.3))
	for s: Array in SHOTS:
		await _move(s[1], s[2], s[3], s[4])
		for k: int in int(s[5]):
			await _shot("loco_%s_%d" % [s[0], k + 1])
			await _move(s[1], s[2], s[3], 0.11)
	await _stairs()
	quit()


## Montée d'un escalier (la hauteur du corps suit la pente des marches, comme dans les maisons).
func _stairs() -> void:
	for k: int in 12:
		_box(Vector3(12.0, 0.17, 0.28 * (12 - k)), Vector3(0.0, 0.17 * k + 0.085, -60.0 - 0.28 * k - 0.14 * (12 - k)))
	for b: CharacterBody3D in _bodies:
		b.position.z = -59.6
		b.rotation.y = 0.0
	await _move(0, Vector2.ZERO, 0.0, 0.3)
	for k: int in 6:
		await _move(0, Vector2(0.0, 1.6), 0.0, 0.25, true)
		await _shot("loco_escalier_%d" % (k + 1))


func _move(state: int, v: Vector2, turn: float, time: float, climb: bool = false) -> void:
	for f: int in maxi(roundi(time / DT), 1):
		for i: int in _bodies.size():
			var b: CharacterBody3D = _bodies[i]
			b.rotation.y += deg_to_rad(turn) * DT
			b.velocity = b.basis * Vector3(-v.x, 0.0, -v.y)
			b.position += b.velocity * DT
			if climb:
				b.position.y = clampf((-60.0 - b.position.z) / 0.28 * 0.17, 0.0, 2.04)
			_anims[i].set_state(state, v.length(), DT)
		var mid: Vector3 = (_bodies[0].position + _bodies[3].position) * 0.5
		_cam.position = mid + Vector3(3.2, 1.9, -8.0)
		_cam.look_at(mid + Vector3.UP * 0.85)
		await process_frame


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(file_name + ".png"))


func _box(size: Vector3, at: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	b.add_child(mi)
	b.position = at
	_world.add_child(b)
