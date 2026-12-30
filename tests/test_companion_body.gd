extends "res://tests/companion_body_case.gd"
## Corps du chien (docs/compagnons/chien, § 4 et 5 du design) : données, clips et allures, déplacement sur un
## petit navmesh, portes, joueurs, pente, corps distant, fuites. Expression : test_companion_expression.gd.


func run(tree: SceneTree) -> void:
	_open(tree)
	_check_data()
	_check_gaits()
	await _check_no_navmesh()
	await _add_navmesh()
	await _check_travel()
	await _check_door()
	await _check_stoop()
	await _check_push()
	await _check_slope()
	await _check_remote()
	await _close()


# --- Données (PRE-3, TEC-2)

func _check_data() -> void:
	var t: CompanionTuning = _body.tuning
	for id: StringName in t.clips:
		check(_body.animator.has_clip(id), "clip absent : %s -> %s" % [id, t.clip(id)])
	check(t.clips.size() == _body.animator.player.get_animation_list().size(), "un clip du modèle n'a pas d'identifiant")
	var used: Array[StringName] = []
	used.append_array(t.levels.keys())
	used.append_array(t.fades.keys())
	used.append_array(t.reference_speeds.keys())
	used.append_array(t.mobile_gestures + t.no_look + t.expressive + t.own_mouth)
	for id: StringName in used:
		check(t.clips.has(id), "réglage sur une animation inconnue : %s" % id)
	for bones: Array[StringName] in [t.look_bones, t.tail_bones, t.ear_bones, [t.root_bone, t.chest_bone, t.jaw_bone] as Array[StringName]]:
		for b: StringName in bones:
			check(_body.skeleton.find_bone(b) >= 0, "os absent : %s" % b)
	check(t.look_shares.size() == t.look_bones.size() and t.tail_shares.size() == t.tail_bones.size(), "parts et os en nombre différent")
	for id: StringName in [&"bark", &"growl", &"snarl", &"whine", &"howl", &"yelp", &"pant"]:
		check(t.sounds.has(id) and not t.sounds[id].streams.is_empty() and not t.sounds[id].streams.has(null), "son absent : %s" % id)
	for mood: StringName in [&"wag", &"wag_fast", &"low", &"tucked", &"high", &"still"]:
		check(t.tail_moods.has(mood), "humeur de queue absente : %s" % mood)
	for n: Node in _dog.find_children("*", "MeshInstance3D", true, false):
		var m: BaseMaterial3D = (n as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
		check(m != null and m.roughness >= 0.8 and m.metallic < 0.05 and not m.emission_enabled, "matière : brille dans le noir")
	check(_dog.collision_layer & 1 == 0, "le chien bloquerait joueurs et monstres (couche 1)")


## La vitesse de référence est celle où la patte posée recule exactement avec le sol.
func _check_gaits() -> void:
	var sk: Skeleton3D = _body.skeleton
	var paw: int = sk.find_bone(&"doigts_av.L")
	var player: AnimationPlayer = _body.animator.player
	for id: StringName in _body.tuning.reference_speeds:
		var clip: Animation = player.get_animation(_body.tuning.clip(id))
		player.play(_body.tuning.clip(id), 0.0)
		var spots: Array[Vector3] = []
		for k: int in 61:
			player.seek(clip.length * k / 60.0, true)
			spots.append(sk.get_bone_global_pose(paw).origin)
		var low: float = INF
		for p: Vector3 in spots:
			low = minf(low, p.y)
		var total: float = 0.0
		var count: int = 0
		for k: int in 60:
			if spots[k].y < low + 0.006 and spots[k + 1].y < low + 0.006:
				total += (spots[k + 1].z - spots[k].z) / (clip.length / 60.0)
				count += 1
		var real: float = total / maxi(count, 1)
		check(absf(real / _body.tuning.reference_speeds[id] - 1.0) < 0.1, "%s : le pied glisse (%.2f m/s mesuré)" % [id, real])
	player.play(_body.tuning.clip(&"idle"), 0.0)


# --- Déplacement

func _check_no_navmesh() -> void:
	_body.go_to(Vector3(0, 0, -6), &"trot", 0.5)
	await physics_frames(_tree, 60)
	check(Vector2(_dog.position.x, _dog.position.z).length() < 0.02, "sans navmesh, il devait rester sur place")
	check(_dog.is_on_floor(), "il ne tient pas au sol")
	_body.halt()


func _check_travel() -> void:
	# Coin : tout droit vers -Z puis à droite (le navmesh est en L).
	var goal := Vector3(9, 0, -9)
	var top: float = 0.0
	var seen: Dictionary[StringName, bool] = {}
	var worst_turn: float = 0.0
	var backward: float = 0.0
	_body.go_to(goal, &"run", 0.6)
	check(not _body.arrived(), "go_to : déjà arrivé ?")
	var frames: int = 0
	while not _body.arrived() and frames < 1200:
		var yaw: float = _dog.rotation.y
		await _tree.physics_frame
		frames += 1
		top = maxf(top, _body.speed())
		seen[_body.animator.current()] = true
		worst_turn = maxf(worst_turn, absf(wrapf(_dog.rotation.y - yaw, -PI, PI)) / DT)
		if _body.speed() > 0.5:
			backward = maxf(backward, (-_dog.global_basis.z).angle_to(Vector3(_dog.velocity.x, 0, _dog.velocity.z)))
		check(not _body.is_stuck(), "bloqué en route") if frames % 60 == 0 else null
	check(_body.arrived() and _flat(goal) < 0.75, "pas arrivé : à %.2f m après %d images" % [_flat(goal), frames])
	check(frames < 720, "trop lent (%d images)" % frames)
	check(top > 4.0, "il ne galope pas (%.1f m/s)" % top)
	check(seen.has(&"trot") and seen.has(&"run"), "allures vues : %s" % [seen.keys()])
	check(worst_turn < _body.tuning.turn_slow + 0.2, "rotation trop vive : %.1f rad/s" % worst_turn)
	check(rad_to_deg(backward) < _body.tuning.crab_angle + 2.0, "il glisse de travers : %.0f°" % rad_to_deg(backward))
	await physics_frames(_tree, 60)
	check(_body.speed() < 0.05 and _body.animator.current() == &"idle", "arrivé, il devait s'arrêter (%s)" % _body.animator.current())
	check(_body.target_reachable(), "cible dite inaccessible")
	# Demi-tour sur place, puis lien vers l'autre îlot.
	_body.face(_dog.global_position + _dog.global_basis.z * 3.0)
	var yaw0: float = _dog.rotation.y
	await physics_frames(_tree, 180)
	check(absf(absf(wrapf(_dog.rotation.y - yaw0, -PI, PI)) - PI) < 0.08, "face : pas retourné")
	_body.go_to(Vector3(14, 0, -9), &"trot", 0.4)
	check(await _arrive(900) and _flat(Vector3(14, 0, -9)) < 0.6, "lien de navigation non franchi")


func _check_door() -> void:
	var door := HouseDoor.new()
	door.name = "Door"
	door.setup(Transform3D(Basis.IDENTITY, Vector3(-1.5, 0, -3)), 1.0, Vector3(3.0, 2.0, 0.04), 1.0, 0.0, 1)
	_world.add_child(door)
	_body.teleport(Vector3.ZERO, 0.0)
	await physics_frames(_tree, 2)
	check(not _body.blocked_by_door(), "porte vue de trop loin")
	_body.go_to(Vector3(0, 0, -6), &"trot", 0.4)
	await physics_frames(_tree, 500)
	check(_body.blocked_by_door() and _body.is_stuck(), "porte fermée : pas vue, ou pas dit bloqué")
	check(_dog.position.z > -3.0, "il a traversé la porte fermée")
	door.angle = deg_to_rad(80.0)  # Ouverte sans jouer l'animation ; le battant gêne encore le passage.
	door.target = door.angle
	door.transform = door.pose(door.angle)
	check(await _arrive(700) and not _body.blocked_by_door(), "porte ouverte : pas passé")
	door.queue_free()
	# Battant sorti d'un gond : personne ne l'ouvrira, il passe.
	var loose := HouseDoor.new()
	loose.setup(Transform3D(Basis.IDENTITY, Vector3(-1.5, 0, -3)), 1.0, Vector3(3.0, 2.0, 0.04), 1.0, 0.0, 1)
	loose.setup_fixed(loose.transform)
	_world.add_child(loose)
	_body.teleport(Vector3.ZERO, 0.0)
	_body.go_to(Vector3(0, 0, -6), &"trot", 0.4)
	check(await _arrive(700) and not _body.blocked_by_door(), "battant sorti d'un gond : pas passé")
	loose.queue_free()


## Le navmesh monte sur un palier plus haut que son pas : il s'y hisse au lieu de piétiner contre le bord.
func _check_stoop() -> void:
	var step: StaticBody3D = _box(Vector3(4, 0.6, 4), Transform3D(Basis.IDENTITY, Vector3(-30, 0.3, 3)))
	var nm: NavigationMesh = NavigationStep.new_navmesh()
	nm.vertices = PackedVector3Array([Vector3(-31.5, 0, 10), Vector3(-28.5, 0, 10), Vector3(-31.5, 0, 5.4), Vector3(-28.5, 0, 5.4),
			Vector3(-31.5, 0.6, 4.6), Vector3(-28.5, 0.6, 4.6), Vector3(-31.5, 0.6, 1.5), Vector3(-28.5, 0.6, 1.5)])
	for poly: PackedInt32Array in [PackedInt32Array([2, 3, 1, 0]), PackedInt32Array([4, 5, 3, 2]), PackedInt32Array([6, 7, 5, 4])]:
		nm.add_polygon(poly)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	_world.add_child(region)
	await wait_real(_tree, func() -> bool: return _body.closest_point(Vector3(-30, 0, 9)).distance_to(Vector3(-30, 0, 9)) < 0.5, 10.0)
	_body.teleport(Vector3(-30, 0, 9), 0.0)
	_body.go_to(Vector3(-30, 0.6, 2.5), &"walk", 0.4)
	check(await _arrive(1800) and _dog.global_position.y > 0.5, "bloqué au pied du palier : %s" % _dog.global_position)
	step.free()
	region.free()


## Un joueur sur son chemin ne l'arrête pas ; collé à lui, il s'écarte.
func _check_push() -> void:
	var player := CharacterBody3D.new()
	player.add_to_group(&"player")
	var cs := CollisionShape3D.new()
	cs.shape = CapsuleShape3D.new()
	cs.position.y = 1.0
	player.add_child(cs)
	_world.add_child(player)
	player.global_position = Vector3(0, 0.02, -3)
	_body.teleport(Vector3.ZERO, 0.0)
	await physics_frames(_tree, 130)
	_body.go_to(Vector3(0, 0, -6), &"trot", 0.4)
	check(await _arrive(700), "un joueur l'arrête")
	player.global_position = _dog.global_position + Vector3(0.2, 0, 0)
	await physics_frames(_tree, 120)
	check(_dog.global_position.distance_to(player.global_position) > 0.3, "il ne s'écarte pas du joueur")
	check(player.velocity == Vector3.ZERO, "le joueur a été poussé")
	player.free()
	await physics_frames(_tree, 20)  # Joueur parti : aucune erreur.


# --- Pente, réseau

func _check_slope() -> void:
	var ramp: StaticBody3D = _box(Vector3(4, 0.4, 12), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(20.0)), Vector3(-30, 2, 0)))
	_body.teleport(Vector3(-30, 2.4, 0), 0.0)
	await physics_frames(_tree, 120)
	check(absf(rad_to_deg(_body.modifier.slope_pitch) - 20.0) < 4.0, "pente : %.0f° au lieu de 20°" % rad_to_deg(_body.modifier.slope_pitch))
	ramp.free()


func _check_remote() -> void:
	_body.teleport(Vector3(0, 0, 0), 0.0)
	await physics_frames(_tree, 60)
	_body.remote = true
	_body.apply_snapshot([&"", false, false, Vector3.ZERO, 0.0, &"wag", 1.0, 0.0])
	for i: int in 90:
		_dog.position.z -= 2.7 * DT
		await _tree.physics_frame
	check(_body.animator.current() == &"trot", "corps distant : %s au lieu du trot" % _body.animator.current())
	check(_body.snapshot()[5] == &"wag" and _body.snapshot().size() == 8, "instantané")
	_body.remote = false
