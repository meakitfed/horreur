extends TestCase
## Briques du multijoueur, sans réseau : joueur local / distant, choix de la cible d'un monstre parmi
## plusieurs joueurs, réplication d'un monstre (instantané -> marionnette), aiguillage des
## interactions (NetInteract), lecture de la voix, réglages.

const SANDBOX := preload("res://monsters/grand_maigre/sandbox/monster_sandbox.tscn")
const PLAYER := preload("res://player/player.tscn")


func run(tree: SceneTree) -> void:
	await _test_players(tree)
	await _test_multi_target(tree)
	await _test_monster_sync(tree)
	await _test_interact_routing(tree)
	await _test_voice(tree)
	_test_settings()


func _test_players(tree: SceneTree) -> void:
	print("-- joueur local / distant")
	var root := Node3D.new()
	tree.root.add_child(root)
	var local: CharacterBody3D = PLAYER.instantiate()
	local.name = "1"
	local.set_multiplayer_authority(1)
	root.add_child(local)
	var remote: CharacterBody3D = PLAYER.instantiate()
	remote.name = "2"
	remote.set_multiplayer_authority(2)
	root.add_child(remote)
	await tree.process_frame
	check(bool(local.call(&"is_local_player")), "le joueur 1 n'est pas local")
	check(not bool(remote.call(&"is_local_player")), "le joueur 2 est local")
	check((local.get_node("Head/Camera3D") as Camera3D).current, "caméra du joueur local inactive")
	check(not (remote.get_node("Head/Camera3D") as Camera3D).current, "caméra du joueur distant active")
	check(remote.get_node_or_null("Head/Camera3D/InteractionRay") == null, "le joueur distant garde son rayon d'interaction")
	var remote_avatar: PlayerAvatar = remote.get_node("Avatar")
	var local_avatar: PlayerAvatar = local.get_node("Avatar")
	check(remote_avatar.model != null and remote_avatar.model.meshes[0].cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "corps du joueur distant invisible")
	check(local_avatar.model != null and local_avatar.model.meshes[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and local_avatar.fp_arms != null, "joueur local : corps visible ou bras subjectifs absents")
	# État reçu : le joueur distant rejoint la position et allume sa lampe.
	remote.call(&"_rpc_state", Vector3(3.0, 0.0, 0.0), 1.0, 0.2, 1.75, false)
	remote.call(&"_rpc_state", Vector3(3.5, 0.0, 0.0), 1.0, 0.2, 1.1, true, CharacterAnimator.STATE_CROUCH)
	await physics_frames(tree, 60)
	check(remote.global_position.distance_to(Vector3(3.5, 0.0, 0.0)) < 0.05, "le joueur distant n'a pas rejoint sa position (%s)" % remote.global_position)
	check(absf(remote.rotation.y - 1.0) < 0.05, "lacet du joueur distant non appliqué")
	check(bool(remote.call(&"is_flashlight_on")), "lampe du joueur distant non synchronisée")
	check((remote.get_node("Collision") as CollisionShape3D).shape.get(&"height") < 1.3, "accroupi du joueur distant non appliqué")
	root.queue_free()
	await tree.process_frame


## Corps de joueur simulé (capsule + lampe), dans le groupe "player".
func _sim_player(parent: Node, pos: Vector3) -> CharacterBody3D:
	var p := CharacterBody3D.new()
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.75
	col.shape = shape
	col.position.y = 0.875
	p.add_child(col)
	var light := SpotLight3D.new()
	light.visible = false
	p.add_child(light)
	p.add_to_group(&"player")
	parent.add_child(p)
	p.global_position = pos
	return p


func _sandbox(tree: SceneTree) -> MonsterSandbox:
	var world: MonsterSandbox = SANDBOX.instantiate() as MonsterSandbox
	world.spawn_player = false
	(world.get_node(^"Monster") as Monster).position = Vector3(0.0, 0.1, 0.0)
	tree.root.add_child(world)
	return world


func _test_multi_target(tree: SceneTree) -> void:
	print("-- cible parmi plusieurs joueurs")
	var world: MonsterSandbox = _sandbox(tree)
	var monster: Monster = world.monster
	monster.rotation.y = 0.0
	# Le joueur lointain, dans le dos, est créé d'abord (c'est lui que la créature prendrait par défaut).
	var far: CharacterBody3D = _sim_player(world, Vector3(0.0, 0.1, 15.0))
	var near: CharacterBody3D = _sim_player(world, Vector3(0.0, 0.1, -4.5))
	monster.perception.set_player(far)
	monster.player = far
	await physics_frames(tree, 30)
	check(monster.player == near, "la créature ne vise pas le joueur visible le plus proche (%s)" % [monster.player])
	check(monster.perception.player == monster.player, "cible du cerveau et de la perception différentes")
	# Le joueur visé disparaît (déconnexion) : elle se rabat sur l'autre.
	monster.perception.locked = false
	near.queue_free()
	await physics_frames(tree, 30)
	check(monster.player == far, "pas de nouvelle cible après le départ d'un joueur")
	world.queue_free()
	await tree.process_frame
	await tree.process_frame


func _test_monster_sync(tree: SceneTree) -> void:
	print("-- réplication d'un monstre")
	var world: MonsterSandbox = _sandbox(tree)
	var monster: Monster = world.monster
	await physics_frames(tree, 5)
	monster.locomotion.rear_target = 0.77
	monster.locomotion.gallop_target = 0.4
	monster.set_eye_glow(2.5)
	monster.audio.set_breath(MonsterAudio.Breath.HEAVY)
	var snapshot: Array = monster.net_sync.call(&"_snapshot")
	snapshot[0] = monster.global_position + Vector3(10.0, 0.0, 0.0)
	snapshot[3] = Monster.STALK
	monster.locomotion.rear_target = 0.0
	monster.locomotion.gallop_target = 0.0
	monster.audio.set_breath(MonsterAudio.Breath.CALM)
	monster.net_sync.call(&"_rpc_state", snapshot)
	check(monster.global_position.distance_to(snapshot[0]) < 0.01, "téléportation de la marionnette non appliquée")
	check(is_equal_approx(monster.locomotion.rear_target, 0.77) and is_equal_approx(monster.locomotion.gallop_target, 0.4), "cibles de la Locomotion non recopiées")
	check(monster.state == Monster.STALK, "état non recopié")
	check(monster.audio.get_breath() == MonsterAudio.Breath.HEAVY, "respiration non recopiée")
	check(is_equal_approx(monster.eye_glow, 2.5), "lueur des yeux non recopiée")
	check(not monster.is_puppet(), "en solo, le monstre doit être piloté localement")
	world.queue_free()
	await tree.process_frame
	await tree.process_frame


func _test_interact_routing(tree: SceneTree) -> void:
	print("-- aiguillage des interactions")
	var root := Node3D.new()
	tree.root.add_child(root)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var relay := NetInteract.new()
	relay.name = "NetInteract"
	relay.root = root
	relay.players = players
	root.add_child(relay)
	var me := Node3D.new()
	me.name = str(tree.root.multiplayer.get_unique_id())
	players.add_child(me)

	# Interactable simple : rejoué par son chemin.
	var body := StaticBody3D.new()
	root.add_child(body)
	var it := Interactable.new()
	body.add_child(it)
	var by: Array[Node3D] = [null]
	it.interacted.connect(func(who: Node3D) -> void: by[0] = who)
	Interactable.router = relay.route
	Interactable.request(it, me)
	check(by[0] == me, "interaction non rejouée (ou mauvais joueur)")

	# Adresse stable fournie par un ancêtre (comme une maison pour ses interrupteurs).
	var holder := Node3D.new()
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar got: int = -1\nfunc net_route_interact(it: Interactable) -> Array:\n\treturn [self, &\"net_toggle\", [int(it.get_meta(&\"id\"))]]\nfunc net_toggle(id: int) -> void:\n\tgot = id\n"
	script.reload()
	holder.set_script(script)
	root.add_child(holder)
	var body2 := StaticBody3D.new()
	holder.add_child(body2)
	var it2 := Interactable.new()
	it2.set_meta(&"id", 42)
	body2.add_child(it2)
	var direct: Array[bool] = [false]
	it2.interacted.connect(func(_w: Node3D) -> void: direct[0] = true)
	Interactable.request(it2, me)
	check(int(holder.get(&"got")) == 42, "adresse stable non utilisée")
	check(not direct[0], "l'Interactable a été appelé au lieu de l'adresse stable")
	Interactable.router = Callable()
	root.queue_free()
	await tree.process_frame


func _test_voice(tree: SceneTree) -> void:
	print("-- lecture de la voix")
	var player := Node3D.new()
	tree.root.add_child(player)
	var v: VoicePlayback = VoicePlayback.attach(player)
	check(VoicePlayback.attach(player) == v, "voix créée deux fois")
	await tree.process_frame
	var pcm := PackedByteArray()
	pcm.resize(960)
	for i: int in 480:
		pcm.encode_s16(i * 2, int(sin(i * 0.1) * 12000.0))
	var pushed: int = v.push_pcm16(pcm)
	check(pushed == 480, "échantillons de voix non poussés (%d)" % pushed)
	check(v.bus == &"Voice", "la voix n'est pas sur le bus Voice")
	player.queue_free()
	await tree.process_frame


func _test_settings() -> void:
	print("-- réglages")
	var path: String = "user://test_settings.cfg"
	Settings.mic_mode = Settings.MicMode.PUSH_TO_TALK
	Settings.voice_db = -7.0
	Settings.master_db = -3.0
	Settings.save_settings(path)
	Settings.mic_mode = Settings.MicMode.OPEN
	Settings.voice_db = 0.0
	Settings.master_db = 0.0
	Settings.load_settings(path)
	check(Settings.mic_mode == Settings.MicMode.PUSH_TO_TALK and is_equal_approx(Settings.voice_db, -7.0) and is_equal_approx(Settings.master_db, -3.0), "réglages mal relus")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Settings.mic_mode = Settings.MicMode.OPEN
	Settings.voice_db = 0.0
	Settings.master_db = 0.0
	Settings.apply()
