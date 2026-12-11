extends TestCase
## Personnages jouables : 4 modèles et leurs bibliothèques d'animations complètes ; joueur local
## (saut : impulsion puis chute puis réception ; accroupi : capsule, vitesse, caméra, reste
## accroupi sous un plafond ; salut ; bras subjectifs avec la lampe dans le champ, corps réduit
## à son ombre) ; joueur distant (état d'animation et geste reçus) ; choix de personnage
## synchronisé (CharacterChoice) appliqué aux corps.

const PLAYER := preload("res://player/player.tscn")


func run(tree: SceneTree) -> void:
	_check_roster()
	var root := Node3D.new()
	tree.root.add_child(root)
	var floor_body := _box(Vector3(40.0, 1.0, 40.0), Vector3(0.0, -0.5, 0.0))
	root.add_child(floor_body)
	var local: CharacterBody3D = PLAYER.instantiate()
	local.name = "1"
	local.set_multiplayer_authority(1)
	root.add_child(local)
	var remote: CharacterBody3D = PLAYER.instantiate()
	remote.name = "2"
	remote.set_multiplayer_authority(2)
	root.add_child(remote)
	remote.global_position = Vector3(5.0, 0.0, 0.0)
	await physics_frames(tree, 30)
	await _check_jump(tree, local)
	await _check_crouch(tree, root, local)
	await _check_wave_and_arms(tree, local)
	await _check_remote(tree, remote)
	await _check_choice(tree, local, remote)
	Input.action_release(&"crouch")
	Input.action_release(&"move_forward")
	root.queue_free()
	await tree.process_frame


func _check_roster() -> void:
	check(CharacterRoster.count() == 4, "%d personnages au lieu de 4" % CharacterRoster.count())
	for i: int in CharacterRoster.count():
		var lib: AnimationLibrary = load(CharacterRoster.anim_path(i))
		check(lib != null, "bibliothèque d'animations absente : %s" % CharacterRoster.anim_path(i))
		if lib == null:
			continue
		for a: StringName in CharacterRoster.ANIMS:
			check(lib.has_animation(a), "%s : animation « %s » absente" % [CharacterRoster.get_def(i)["id"], a])
		var m: CharacterModel = CharacterModel.create(i)
		check(m.skeleton.get_bone_count() == 62 and m.skeleton.find_bone("Wrist.R") >= 0, "squelette inattendu (%d)" % i)
		check(not m.meshes.is_empty() and m.meshes[0].get_surface_override_material(0) != null, "matériaux non harmonisés (%d)" % i)
		m.free()


func _animator(p: Node) -> CharacterAnimator:
	return (p.get_node("Avatar") as PlayerAvatar).animator


func _check_jump(tree: SceneTree, p: CharacterBody3D) -> void:
	check(p.is_on_floor(), "joueur pas au sol au départ")
	var y0: float = p.global_position.y
	var seen: Dictionary[StringName, bool] = {}
	var states: Dictionary[int, bool] = {}
	var top: float = y0
	Input.action_press(&"jump")
	for f: int in 240:
		await tree.physics_frame
		if f == 2:
			Input.action_release(&"jump")
		top = maxf(top, p.global_position.y)
		states[int(p.call(&"anim_state"))] = true
		seen[_animator(p).current_state()] = true
	check(top > y0 + 0.4, "saut trop bas (%.2f m)" % (top - y0))
	check(states.has(CharacterAnimator.STATE_JUMP), "états de saut non vus : %s" % [states.keys()])
	check(seen.has(&"jump") and seen.has(&"land"), "animations de saut non jouées : %s" % [seen.keys()])
	check(p.is_on_floor() and _animator(p).current_state() == &"move", "pas revenu à la marche après la réception (%s)" % _animator(p).current_state())


func _check_crouch(tree: SceneTree, root: Node3D, p: CharacterBody3D) -> void:
	var shape: CapsuleShape3D = (p.get_node("Collision") as CollisionShape3D).shape
	var head: Node3D = p.get_node("Head")
	var stand_head: float = head.position.y
	Input.action_press(&"crouch")
	await physics_frames(tree, 60)
	check(shape.height < 1.2 and head.position.y < stand_head - 0.4, "accroupi : capsule %.2f, tête %.2f" % [shape.height, head.position.y])
	check(int(p.call(&"anim_state")) == CharacterAnimator.STATE_CROUCH and _animator(p).current_state() == &"crouch", "animation accroupie non jouée")
	Input.action_press(&"move_forward")
	await physics_frames(tree, 60)
	var speed: float = Vector2(p.velocity.x, p.velocity.z).length()
	check(speed > 0.5 and speed <= float(p.get(&"crouch_speed")) + 0.05, "vitesse accroupie %.2f" % speed)
	Input.action_release(&"move_forward")
	await physics_frames(tree, 30)
	# Plafond à 1,4 m : relâcher la touche ne relève pas le joueur.
	var ceiling := _box(Vector3(4.0, 0.2, 4.0), p.global_position + Vector3(0.0, 1.5, 0.0))
	root.add_child(ceiling)
	await physics_frames(tree, 2)
	Input.action_release(&"crouch")
	await physics_frames(tree, 60)
	check(bool(p.call(&"is_crouching")) and shape.height < 1.2, "le joueur s'est relevé sous le plafond (%.2f)" % shape.height)
	ceiling.queue_free()
	await physics_frames(tree, 90)
	check(not bool(p.call(&"is_crouching")) and shape.height > 1.7, "le joueur ne se relève pas sans plafond (%.2f)" % shape.height)


func _check_wave_and_arms(tree: SceneTree, p: CharacterBody3D) -> void:
	var avatar: PlayerAvatar = p.get_node("Avatar")
	var cam: Camera3D = p.get_node("Head/Camera3D")
	check(avatar.fp_arms != null and avatar.fp_arms.get_parent() == cam, "bras subjectifs absents")
	for mi: MeshInstance3D in avatar.model.meshes:
		check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "le joueur local voit son corps (%s)" % mi.name)
	for mi: MeshInstance3D in avatar.fp_arms.model.parts("Head"):
		check(not mi.visible, "tête visible dans les bras subjectifs")
	await physics_frames(tree, 5)
	# La lampe est dans le champ, devant et un peu en bas à droite.
	var tip: Vector3 = cam.global_transform.affine_inverse() * avatar.fp_arms.torch_tip().global_position
	var down: float = rad_to_deg(atan2(-tip.y, -tip.z))
	var side: float = rad_to_deg(atan2(tip.x, -tip.z))
	check(tip.z < -0.15 and down > 0.0 and down < cam.fov * 0.5 - 4.0 and side > 0.0 and side < 40.0,
		"lampe hors du champ (caméra : %s, %.0f° bas, %.0f° côté)" % [tip, down, side])
	var light: SpotLight3D = p.get_node("Flashlight")
	check(light.global_position.distance_to(avatar.fp_arms.torch_tip().global_position) < 0.05, "le faisceau ne part pas de la lampe")
	check((light.light_cull_mask & PlayerAvatar.LOCAL_LAYER) == 0, "la lampe éclaire les bras du joueur local")
	Input.action_press(&"wave")
	await physics_frames(tree, 2)
	Input.action_release(&"wave")
	await physics_frames(tree, 20)
	check(_animator(p).is_gesture_playing(), "salut non joué par le corps")
	check(avatar.fp_arms.reach_amount() > 0.5, "salut non visible en vue subjective")


func _check_remote(tree: SceneTree, p: CharacterBody3D) -> void:
	p.call(&"_rpc_state", Vector3(5.0, 3.0, 0.0), 0.0, 0.0, 1.75, true, CharacterAnimator.STATE_FALL)
	await physics_frames(tree, 30)
	var st: StringName = _animator(p).current_state()
	check(st == &"fall" or st == &"jump", "état de chute reçu non joué (%s)" % st)
	p.call(&"_rpc_gesture", &"door")
	await physics_frames(tree, 10)
	check(_animator(p).is_gesture_playing(), "geste reçu non joué")
	var avatar: PlayerAvatar = p.get_node("Avatar")
	check(avatar.fp_arms == null and avatar.model.meshes[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "corps distant mal affiché")
	# Lampe tenue devant la poitrine, au bout du bras droit.
	p.call(&"_rpc_state", Vector3(5.0, 0.0, 0.0), 0.0, 0.0, 1.75, true, CharacterAnimator.STATE_MOVE)
	await physics_frames(tree, 120)
	var tip: Vector3 = p.global_transform.affine_inverse() * avatar.torch.tip.global_position
	check(tip.z < -0.2 and tip.y > 0.9 and tip.y < 1.6 and tip.x > 0.0, "lampe du corps distant mal tenue (%s)" % tip)
	# (Pose modifiée lue par la BoneAttachment3D : le squelette rend la pose animée hors de sa mise à jour.)
	var hand: Vector3 = p.global_transform.affine_inverse() * (avatar.torch.get_parent() as Node3D).global_position
	check(hand.x > 0.0 and hand.z < -0.1, "la lampe n'est pas dans la main droite (%s)" % hand)


func _check_choice(tree: SceneTree, local: Node, remote: Node) -> void:
	var lv: PlayerAvatar = local.get_node("Avatar")
	var rv: PlayerAvatar = remote.get_node("Avatar")
	CharacterChoice.set_mine(2)
	CharacterChoice.set_all({1: 2, 2: 3})
	await tree.process_frame
	await tree.process_frame
	check(lv.index == 2 and lv.fp_arms.model.index == 2, "choix local non appliqué (%d)" % lv.index)
	check(rv.index == 3, "choix du joueur distant non appliqué (%d)" % rv.index)
	CharacterChoice.set_all({1: 2, 2: 2})
	await tree.process_frame
	check(rv.index == 2 and lv.index == 2, "deux joueurs ne peuvent pas prendre le même personnage")
	CharacterChoice.set_mine(0)
	CharacterChoice.set_all({})


func _box(size: Vector3, pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	b.position = pos
	return b
