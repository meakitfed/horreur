extends RefCounted
## Captures dans une vraie partie (main.tscn, solo) : camionnette, forêt de nuit, vue subjective,
## autre joueur, monstre procédural, maison (abords, intérieur, invite de porte), HUD, inventaire,
## barricade, effet de vue (pilule rouge), jour dehors et dedans. Mise en scène par les API du jeu ;
## les monstres de base et le directeur sont figés pour qu'aucune capture ne soit interrompue.

const MAIN_SCENE := "res://main.tscn"
const PLAYER_SCENE := "res://player/player.tscn"
const WORLD_SEED: int = 1
const MONSTER_SEED: int = 4242
const REMOTE_ID: int = 2

var cap: SceneTree
var out_dir: String
var saved: PackedStringArray
var main: Node3D
var world: World
var player: CharacterBody3D
var game: SurvivalGame


func _init(p_cap: SceneTree, p_out_dir: String, p_saved: PackedStringArray) -> void:
	cap = p_cap
	out_dir = p_out_dir
	saved = p_saved


func _shot(file_name: String) -> void:
	await cap.process_frame
	await RenderingServer.frame_post_draw
	var path: String = out_dir.path_join(file_name + ".png")
	var img: Image = cap.root.get_texture().get_image()
	if img.get_height() > 900 and img.get_width() == 1600:
		img.crop(1600, 900)  # La fenêtre gagne parfois 1 px de haut.
	if img.save_png(path) == OK:
		saved.append(path)
		print("capture : ", path)
	else:
		push_error("capture impossible : " + path)


func _sec(s: float) -> void:
	await cap.create_timer(s, true, false, true).timeout


func run() -> void:
	CharacterChoice.set_all({1: 0, REMOTE_ID: 2})
	VanIntro.mission_enabled = false
	main = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.set(&"world_seed", WORLD_SEED)
	cap.root.add_child(main)
	world = main.get_node("World")
	player = main.get("local_player")
	game = main.get_node("Survival") as SurvivalGame
	# Camionnette : vue de l'intérieur pendant la génération du monde.
	await _sec(2.0)
	if bool(main.call(&"in_van")):
		await _shot("01_camionnette_interieur")
	else:
		push_error("camionnette déjà partie")
	while world.busy or world.ctx == null or bool(main.call(&"in_van")):
		await cap.process_frame
	await _sec(1.5)
	_freeze_threats()
	player.set(&"input_enabled", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _outdoor()
	var f: FrontDoor = _pick_house()
	if f == null:
		push_error("aucune maison avec porte d'entrée")
	else:
		await _house(f)
		await _day(f)
	main.queue_free()
	await cap.process_frame


## Monstres de base figés, directeur et apparitions automatiques coupés.
func _freeze_threats() -> void:
	for m: Monster in world.ctx.monsters:
		if is_instance_valid(m):
			m.process_mode = Node.PROCESS_MODE_DISABLED
	game.director.process_mode = Node.PROCESS_MODE_DISABLED
	var spawner: PMSpawner = main.get_node("ProcMonsters") as PMSpawner
	spawner.auto_spawn = false


# --------------------------------------------------------------------------- placement

func _place(pos: Vector3) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO


## Oriente le joueur local (corps : lacet ; tête : tangage) vers un point.
func _aim(target: Vector3) -> void:
	var eye: Vector3 = (player.get_node("Head/Camera3D") as Node3D).global_position
	var d: Vector3 = target - eye
	player.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	_pitch(atan2(d.y, Vector2(d.x, d.z).length()))


func _pitch(p: float) -> void:
	player.set(&"_pitch", p)
	(player.get_node("Head") as Node3D).rotation.x = p


## Point au sol (rayon vers le bas, couche 1) au-dessus/au-dessous de pos.
func _ground(pos: Vector3, also: CollisionObject3D = null) -> Vector3:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 30.0, pos + Vector3.DOWN * 60.0, 1)
	q.exclude = [player.get_rid()] if also == null else [player.get_rid(), also.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else pos


# --------------------------------------------------------------------------- dehors (nuit)

func _outdoor() -> void:
	var spawn: Transform3D = world.ctx.spawn
	var fwd: Vector3 = -spawn.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# Forêt de nuit, lampe allumée, regard vers l'horizon.
	_aim(player.global_position + fwd * 20.0 + Vector3.UP * 1.0)
	await _sec(1.5)
	await _shot("07_foret_nuit_lampe")
	# Vue subjective : bras et lampe, regard un peu baissé.
	_pitch(-0.45)
	await _sec(1.0)
	await _shot("04_vue_1re_personne_bras_lampe")
	await _remote_player(fwd)
	await _world_monster()
	# Effet de vue : pilule rouge (vision double), en forêt.
	var stats: SurvivorStats = SurvivorStats.of(player)
	game.food.consume(1, ItemStack.new(&"pilule_rouge", 1))
	_aim(player.global_position + fwd * 15.0 + Vector3.UP * 1.5)
	await _sec(9.0)  # Montée de l'effet (ramp_in 8 s).
	await _shot("12_effet_pilule_rouge")
	stats.effects.clear()
	await _sec(1.5)


## Un autre joueur (pair 2) marche devant la caméra, lampe allumée.
func _remote_player(fwd: Vector3) -> void:
	var p: CharacterBody3D = (load(PLAYER_SCENE) as PackedScene).instantiate()
	p.name = str(REMOTE_ID)
	p.set_multiplayer_authority(REMOTE_ID)
	var side: Vector3 = fwd.cross(Vector3.UP).normalized()
	var center: Vector3 = _ground(player.global_position + fwd * 4.5)
	var start: Vector3 = center - side * 1.6
	p.position = start
	main.get_node("Players").add_child(p)
	var yaw: float = atan2(side.x, side.z) + PI  # Il marche vers « side ».
	_aim(center + Vector3.UP * 1.1)
	await cap.process_frame
	var t: float = 0.0
	while t < 1.6:
		p.visible = true  # Pas de SurvivorStats d'hôte pour ce faux pair : RunState le croit mort.
		var pos: Vector3 = _ground(start + side * (t * 1.9), p)
		p.call(&"_rpc_state", pos, yaw, -0.15, 1.75, true, CharacterAnimator.STATE_MOVE)
		await cap.physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	await _shot("03_autre_joueur_3e_personne")
	# Le même, immobile, face caméra en levant la main (geste « wave »).
	var face_yaw: float = atan2(-fwd.x, -fwd.z) + PI
	for i: int in 40:
		p.visible = true
		p.call(&"_rpc_state", p.global_position, face_yaw, -0.1, 1.75, true, CharacterAnimator.STATE_MOVE)
		await cap.physics_frame
	p.call(&"_rpc_gesture", &"wave")
	await _sec(0.6)
	await _shot("03b_autre_joueur_salut")
	p.queue_free()
	await cap.process_frame


## Monstre procédural apparu à quelques mètres, dans la lumière de la lampe.
func _world_monster() -> void:
	var spawner: PMSpawner = main.get_node("ProcMonsters") as PMSpawner
	var id: int = spawner.spawn_near(player, 9.0, MONSTER_SEED)
	if id < 0:
		push_error("aucun point d'apparition de monstre")
		return
	var waited: float = 0.0
	while not spawner.monsters.has(id) and waited < 10.0:
		await _sec(0.1)
		waited += 0.1
	if not spawner.monsters.has(id):
		push_error("monstre jamais construit")
		return
	await _sec(0.3)
	var m: ProcMonster = spawner.monsters[id]
	m.process_mode = Node.PROCESS_MODE_DISABLED  # Pose figée : il ne vient pas attraper le joueur.
	_aim(m.global_position + Vector3.UP * 0.9)
	await _sec(0.8)
	await _shot("06_monstre_procedural_monde")
	spawner.despawn(id)
	await cap.process_frame


# --------------------------------------------------------------------------- maison (nuit)

## Porte d'entrée de la maison la plus proche du départ.
func _pick_house() -> FrontDoor:
	var o: Vector3 = world.ctx.spawn.origin
	var best: FrontDoor = null
	var best_d: float = INF
	for s: int in game.shelter.doors:
		var f: FrontDoor = game.shelter.doors[s]
		if not is_instance_valid(f) or f.door == null:
			continue
		var d: float = f.center().distance_to(o)
		if d < best_d:
			best_d = d
			best = f
	return best


## Point dans le repère de la porte (x latéral, z > 0 : dedans) -> global.
func _at_door(f: FrontDoor, local: Vector3) -> Vector3:
	return (f.get_parent() as Node3D).to_global(f.face * local)


func _house(f: FrontDoor) -> void:
	# Abords : dehors, à 9 m devant la porte (le détail se charge en approchant).
	_place(_ground(_at_door(f, Vector3(1.5, 0.0, -9.0))) + Vector3.UP * 0.1)
	await _sec(2.5)
	_aim(f.center() + Vector3.UP * 1.0)
	await _sec(1.0)
	await _shot("08_abords_maison_nuit")
	# Intérieur, face à la porte fermée : invite « [E] Ouvrir la porte » et réticule.
	f.door.snap(0.0)
	_place(_at_door(f, Vector3(0.0, 0.15, 1.5)))
	await _sec(2.0)
	_aim(f.center())
	player.set(&"input_enabled", true)  # Le rayon d'interaction peut dépendre de l'entrée.
	await _sec(0.8)
	await _shot("09_interieur_invite_porte")
	player.set(&"input_enabled", false)
	# HUD : objets en main, faim et fatigue entamées, un effet actif.
	var inv: Inventory = game.items.inventory_of(1)
	for item: StringName in [&"planches", &"conserve", &"viande_crue", &"pilule_rouge", &"barre_de_fer", &"rechaud"]:
		if SurvivalRegistry.item(item) != null:
			inv.add(ItemStack.new(item, 3 if item == &"planches" else 1))
	game.items.inventory_changed(1)
	var stats: SurvivorStats = SurvivorStats.of(player)
	stats.add_satiety(-75.0)
	stats.add_fatigue(55.0)
	stats.add_health(-35.0)
	stats.apply_effect(&"acouphene", 1)
	_aim(_at_door(f, Vector3(0.0, 1.3, 6.0)))  # Regard vers l'intérieur de la maison.
	await _sec(1.2)
	await _shot("10_hud_survie")
	game.inventory_screen.open()
	await _sec(0.6)
	await _shot("10b_inventaire_ouvert")
	game.inventory_screen.close()
	await _sec(0.3)
	# Porte barricadée vue de l'intérieur.
	game.shelter.set_barricade(f.house_seed, &"planches")
	_place(_at_door(f, Vector3(0.4, 0.15, 1.8)))
	await _sec(0.5)
	_aim(f.center() + Vector3.DOWN * 0.1)
	await _sec(1.0)
	await _shot("11_porte_barricadee")
	stats.effects.clear()
	game.shelter.set_barricade(f.house_seed, &"")
	await _sec(1.5)


# --------------------------------------------------------------------------- jour

func _day(f: FrontDoor) -> void:
	var t: SurvivalTuning = game.tuning
	game.cycle.set_clock(1, t.night_seconds + t.daylight_ramp_seconds + 5.0)
	stats_full()
	# Dehors, en plein jour.
	_place(_ground(_at_door(f, Vector3(-2.0, 0.0, -10.0))) + Vector3.UP * 0.1)
	await _sec(1.0)
	_aim(f.center() + Vector3.UP * 1.5)
	await _sec(3.0)
	await _shot("13_jour_dehors")
	# Même vue sans l'effet « ébloui » (flou blanc) : le rendu du jour seul.
	game.sun.process_mode = Node.PROCESS_MODE_DISABLED
	SurvivorStats.of(player).effects.clear()
	await _sec(1.5)
	await _shot("13b_jour_dehors_sans_eblouissement")
	game.sun.process_mode = Node.PROCESS_MODE_INHERIT
	# Dedans, porte ouverte : l'extérieur brûle par les ouvertures.
	stats_full()
	f.door.open()
	f.door.snap(f.door.open_angle)
	_place(_at_door(f, Vector3(0.0, 0.15, 1.4)))
	await _sec(1.0)
	_aim(f.center() + Vector3.UP * 0.2)
	await _sec(3.0)
	await _shot("14_jour_depuis_interieur")


func stats_full() -> void:
	var stats: SurvivorStats = SurvivorStats.of(player)
	stats.effects.clear()
	stats.add_health(100.0)
