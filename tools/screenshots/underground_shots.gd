extends SceneTree
## Planches des souterrains pour la vérification visuelle (ouvre une fenêtre : à lancer seulement
## avec l'accord de l'utilisateur). Génère le monde d'une graine, puis photographie le premier
## réseau : une entrée vue de dehors, des galeries (couloir, virage, salle, pente) éclairées par
## une lampe torche comme celle du joueur, puis la même vue sans lampe (obscurité), et l'escalier
## d'une cave reliée vu depuis la cave.
##   godot --path . --resolution 1600x900 -s res://tools/screenshots/underground_shots.gd -- <dossier> [graine]

## Hauteur des yeux, portée et angle de la lampe (comme player.tscn, à peu près).
const EYE := 1.6
const LAMP_RANGE := 25.0
const LAMP_ANGLE := 28.0
const LAMP_ENERGY := 3.0
## Images attendues avant une photo (streaming, ombres, brouillard).
const SETTLE := 30

var _dir: String = ""
var _seed: int = 1
var _cam := Camera3D.new()
var _lamp := SpotLight3D.new()


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("underground_shots")
	_seed = int(args[1]) if args.size() > 1 else 1
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = (load("res://env/environment.tres") as Environment).duplicate()
	scene.add_child(env)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-35.0, 40.0, 0.0)
	moon.light_energy = 0.15
	moon.shadow_enabled = true
	scene.add_child(moon)
	var world := Node3D.new()
	scene.add_child(world)
	var ctx: GenContext = await GenPipeline.run(_seed, world, self)
	scene.add_child(_cam)
	_cam.current = true
	_cam.fov = 70.0
	_lamp.spot_range = LAMP_RANGE
	_lamp.spot_angle = LAMP_ANGLE
	_lamp.light_energy = LAMP_ENERGY
	_lamp.shadow_enabled = true
	_cam.add_child(_lamp)
	if ctx.underground.is_empty():
		print("aucun réseau souterrain pour la graine %d" % _seed)
		quit(1)
		return
	var n: UndergroundNetwork = ctx.underground[0]
	if not n.entrances.is_empty():
		var e: UndergroundNetwork.Entrance = n.entrances[0]
		var back: Vector3 = e.outside + (e.outside - e.inside).normalized() * 6.0
		await _shot("entree_dehors", back + Vector3.UP * 2.5, e.inside, false)
	var done: Dictionary[StringName, bool] = {}
	for at: Vector2i in UndergroundLayout.sorted_keys(n):
		var c: UndergroundNetwork.Cell = n.get_cell(at)
		if done.has(c.module) or c.role == UndergroundNetwork.Role.LINK:
			continue
		done[c.module] = true
		var open: int = 0
		for s: int in 4:
			if c.mask & (1 << s):
				open = s
		var center: Vector2 = n.cell_center(at)
		var look: Vector2 = n.to_world(center + Vector2(UndergroundNetwork.DIRS[open]) * n.cell)
		var from: Vector2 = n.to_world(center - Vector2(UndergroundNetwork.DIRS[open]) * 1.0)
		var eye := Vector3(from.x, c.floor_y + EYE, from.y)
		var target := Vector3(look.x, c.floor_y + EYE, look.y)
		await _shot("galerie_%s_lampe" % c.module, eye, target, true)
		await _shot("galerie_%s_noir" % c.module, eye, target, false)
	for l: UndergroundNetwork.Link in n.links:
		var eye2: Vector3 = l.basement + (l.basement - l.top).normalized() * 1.2 + Vector3.UP * EYE
		await _shot("cave_trappe_%d" % l.house_seed, eye2, l.bottom, true)
		break
	print("planches écrites dans %s" % _dir)
	quit(0)


func _shot(name: String, eye: Vector3, target: Vector3, lamp: bool) -> void:
	_cam.global_position = eye
	_cam.look_at(target, Vector3.UP)
	_lamp.visible = lamp
	for _i: int in SETTLE:
		await process_frame
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join(name + ".png"))
