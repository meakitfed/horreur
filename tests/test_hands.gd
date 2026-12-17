extends TestCase
## Mains des personnages (player/character/grip/, actions/, arms/), mesurées sur la pose finale :
## objet enfant de la main, paume et doigts sur l'objet, seconde main sur son point, pour tous les
## objets, à l'arrêt, en marche, en course et accroupi, corps et vue subjective ; main sur la cible au
## contact (poignée, interrupteur, objet, bouche) ; interruptions ; aucun saut ; aucune fuite.

const PLAYER := preload("res://player/player.tscn")
const DT := 1.0 / 120.0
## Déplacement maximal du poignet par rapport au corps (m/s) : un saut de pose le dépasse.
const MAX_HAND_SPEED := 14.0
## Saut : une image JUMP_RATIO fois plus rapide que la précédente, au-delà de JUMP_MIN m/s.
const JUMP_RATIO := 3.0
const JUMP_MIN := 5.0

var _root: Node3D
var _local: CharacterBody3D
var _remote: CharacterBody3D
var _last: Dictionary[String, Vector3] = {}
var _worst_speed: float = 0.0
var _worst_where: String = ""
var _speed: Dictionary[String, float] = {}
var _jumps: PackedStringArray = []
var _tag: String = ""


func run(tree: SceneTree) -> void:
	for c: Callable in [_check_resources, _check_auto, _check_span]:
		c.call()
	_root = Node3D.new()
	tree.root.add_child(_root)
	_root.add_child(_box(Vector3(400.0, 1.0, 400.0), Vector3(0.0, -0.5, 0.0)))
	_local = _player(1, Vector3.ZERO)
	_remote = _player(2, Vector3(5.0, 0.0, 0.0))
	await physics_frames(tree, 20)
	await _check_items(tree)
	await _check_contacts(tree)
	await _check_consume(tree)
	await _check_interrupt(tree)
	await _check_leaks(tree)
	check(_jumps.is_empty(), "sauts de pose : %s" % ", ".join(_jumps.slice(0, 6)))
	check(_worst_speed < MAX_HAND_SPEED, "saut de la main : %.1f m/s (%s)" % [_worst_speed, _worst_where])
	for a: StringName in [&"move_forward", &"sprint", &"crouch"]:
		Input.action_release(a)
	_root.queue_free()
	await tree.process_frame


# --------------------------------------------------------------------------- données

func _check_resources() -> void:
	for a: HandAction in HandActionLibrary.DEFS:
		check(a != null and a.id != &"" and a.duration > 0.0 and not a.keys.is_empty(), "action incomplète")
		check(a.clip == &"" or CharacterAnimator.GESTURES.has(a.clip), "%s : clip inconnu %s" % [a.id, a.clip])
		check(a.contact <= a.duration, "%s : contact après la fin" % a.id)
		for keys: Array[ActionKey] in [a.keys, a.other_keys]:
			for i: int in range(1, keys.size()):
				check(keys[i].time > keys[i - 1].time, "%s : étapes mal ordonnées" % a.id)
			if a.loop_to > 0.0 and not keys.is_empty():
				var s: ActionKey = _key_at(keys, a.loop_from)
				var e: ActionKey = _key_at(keys, a.loop_to)
				check(s != null and e != null and s.offset == e.offset and s.rotation_degrees == e.rotation_degrees, "%s : boucle qui saute" % a.id)
	for d: ItemDef in SurvivalRegistry.ITEMS:
		var g: GripDef = GripLibrary.of(d)
		check(GripLibrary.DEFS.has(g) and g.carry != null, "%s : pas de prise déclarée" % d.id)
		check(HandActionLibrary.has(g.use_action) and HandActionLibrary.has(g.attack_action), "%s : action inconnue" % d.id)


func _key_at(keys: Array[ActionKey], t: float) -> ActionKey:
	for k: ActionKey in keys:
		if is_equal_approx(k.time, t):
			return k
	return null


## Repli automatique : petit -> pincé, barre -> une main, gros -> deux mains.
func _check_auto() -> void:
	var small := GripShape.cylinder(0.01, 0.02)
	var bar := GripShape.cylinder(0.015, 0.9)
	var crate := GripShape.new()
	crate.size = Vector3(0.4, 0.3, 0.3)
	check(GripLibrary.auto(small).kind == GripDef.Kind.PINCH, "petit objet non pincé")
	check(not GripLibrary.auto(bar).two_handed and GripLibrary.auto(bar).thumb == Vector3.UP, "barre mal tenue")
	check(GripLibrary.auto(crate).two_handed, "caisse tenue à une main")
	check(absf(bar.distance(Vector3(0.1, 0.0, 0.0)) - 0.085) < 1e-4 and absf(crate.depth(Vector3.ZERO, Vector3.UP) - 0.15) < 1e-3, "distances à la forme")


func _check_span() -> void:
	var a: HandAction = HandActionLibrary.of(&"door")
	var s: Array = HandActionPlayer.span(a.keys, a.contact, a.duration)
	check(s[0] == a.keys[1] and is_zero_approx(s[2]), "au contact, la main n'est pas sur son étape")
	s = HandActionPlayer.span(a.keys, a.duration, a.duration)
	check(s[1] == null and is_equal_approx(s[2], 1.0), "à la fin, la main n'est pas revenue")


# --------------------------------------------------------------------------- objets tenus

func _check_items(tree: SceneTree) -> void:
	var worst: Dictionary[String, float] = {}
	for character: int in [0, 2]:
		(_avatar(_local) as PlayerAvatar).set_character(character)
		(_avatar(_remote) as PlayerAvatar).set_character(character)
		_last.clear()
		for d: ItemDef in SurvivalRegistry.ITEMS:
			_tag = "perso %d, %s" % [character, d.id]
			for p: CharacterBody3D in [_local, _remote]:
				HeldItemView.show_on(p, d.id)
				check(HeldItemView.held_on(p) != null, "%s : objet non montré" % _tag)
			for mode: String in ["arrêt", "marche", "course", "accroupi"]:
				await _move(tree, mode, 50)
				for rig: Array in _rigs():
					var gap: float = _measure(rig[1] as HandProps, "%s, %s, %s" % [_tag, mode, rig[0]])
					worst[mode] = maxf(worst.get(mode, 0.0), gap)
			for rig: Array in _rigs():
				_check_fingers(rig[1] as HandProps, "%s, %s" % [_tag, rig[0]], d)
			_check_view(d)
	print("  écart main-prise maximal (mm) : ", ", ".join(worst.keys().map(func(m: String) -> String: return "%s %.2f" % [m, worst[m] * 1000.0])))
	for p: CharacterBody3D in [_local, _remote]:
		HeldItemView.show_on(p, &"")
	await _move(tree, "arrêt", 60)
	for rig: Array in _rigs():
		var props: HandProps = rig[1]
		check(props.held == null and not props.torch_on_chest() and props.torch.get_parent() == props.hand(false), "%s : lampe pas revenue en main" % rig[0])


## Écart (m) entre les paumes et leurs points de prise, sur la pose finale.
func _measure(p: HandProps, where: String) -> float:
	var two: bool = p.grip.two_handed
	var main: ArmChannel = p.rig.right if two else p.rig.left
	check(p.held.get_parent() == p.hand(not two), "%s : objet pas dans la main" % where)
	var gap: float = (p.hand(not two).global_transform * main.frame.contact.origin).distance_to(p.held.global_transform * main.grip.palm_on_item.origin)
	var place: Transform3D = p.held.global_transform.affine_inverse() * p.hand(not two).global_transform
	if p.grip.kind == GripDef.Kind.PALM:
		gap = maxf(gap, absf(main.grip.shape.distance(place * main.frame.contact.origin)))
	if two:
		var s: ArmChannel = p.rig.left
		gap = maxf(gap, (p.hand(true).global_transform * s.frame.contact.origin).distance_to(p.held.global_transform * s.grip.palm_on_item.origin))
		check(p.torch_on_chest(), "%s : lampe pas sur la poitrine" % where)
	else:
		# Lampe : dans la main droite, pointée vers le regard.
		check(p.torch.get_parent() == p.hand(false), "%s : lampe pas dans la main" % where)
		gap = maxf(gap, (p.torch.global_transform * GripLibrary.TORCH.point).distance_to(p.hand(false).global_transform * (p.rig.right.grip.item * GripLibrary.TORCH.point)))
		var off: float = rad_to_deg((-p.torch.global_basis.z).angle_to(-p.rig.aim.z))
		check(off < 12.0, "%s : lampe à %.0f° du regard" % [where, off])
	check(gap < 0.01, "%s : main à %.1f mm de la prise" % [where, gap * 1000.0])
	return gap


## Doigts sur l'objet : au moins deux le touchent, aucun ne le traverse.
func _check_fingers(p: HandProps, where: String, d: ItemDef) -> void:
	var main: ArmChannel = p.rig.right if p.grip.two_handed else p.rig.left
	var to_item: Transform3D = main.grip.item.affine_inverse()
	var touching: int = 0
	var deepest: float = 0.0
	for f: int in 5:
		var pts: Array[Vector3] = main.frame.joints(main.fingers, f)
		var nearest: float = INF
		for i: int in pts.size() - 1:
			for k: int in [1, 2, 3]:
				nearest = minf(nearest, main.grip.shape.distance(to_item * pts[i].lerp(pts[i + 1], k / 3.0)))
		touching += int(nearest < HandFrame.FINGER_RADIUS + 0.006)
		deepest = maxf(deepest, HandFrame.FINGER_RADIUS - nearest)
	check(touching >= 2, "%s : %d doigt(s) sur l'objet" % [where, touching])
	check(deepest < 0.009, "%s : doigt enfoncé de %.0f mm" % [where, deepest * 1000.0])


## Vue subjective : rien ne traverse la caméra, l'objet est dans le champ.
func _check_view(d: ItemDef) -> void:
	var p: HandProps = _avatar(_local).fp_arms.props
	var cam: Camera3D = _local.get_node("Head/Camera3D")
	var to_cam: Transform3D = cam.global_transform.affine_inverse()
	var main: ArmChannel = p.rig.right if p.grip.two_handed else p.rig.left
	var near: float = INF
	for a: int in 9:
		for b: int in 9:
			for c: int in 9:
				var q: Vector3 = main.grip.shape.center + main.grip.shape.size * (Vector3(a, b, c) / 8.0 - Vector3.ONE * 0.5)
				var v: Vector3 = to_cam * p.held.global_transform * q
				near = minf(near, v.length())
	check(near > 0.08, "%s : objet à %.0f mm de la caméra" % [d.id, near * 1000.0])
	for is_left: bool in [true, false]:
		var w: Vector3 = to_cam * p.hand(is_left).global_position
		check(w.length() > 0.12, "%s : main à %.0f mm de la caméra" % [d.id, w.length() * 1000.0])
	var at: Vector3 = to_cam * p.held.global_transform * p.grip.point
	var down: float = rad_to_deg(atan2(-at.y, -at.z))
	check(at.z < -0.15 and down < cam.fov * 0.5 + 4.0, "%s : hors du champ (%s, %.0f° bas)" % [d.id, at, down])


# --------------------------------------------------------------------------- actions

func _check_contacts(tree: SceneTree) -> void:
	_tag = "contacts"
	await _move(tree, "arrêt", 90)
	# Cible à portée de bras : surface verticale devant chaque joueur, avec ou sans GripPoint.
	for id: StringName in [&"door", &"switch", &"pickup"]:
		for handle: bool in [true, false]:
			var bodies: Array[StaticBody3D] = []
			for p: CharacterBody3D in [_local, _remote]:
				var b: StaticBody3D = _target_body(p, Vector3(-0.12, 1.25, -0.5), handle)
				bodies.append(b)
			await physics_frames(tree, 2)
			for i: int in 2:
				var p: CharacterBody3D = [_local, _remote][i]
				var point: Vector3 = bodies[i].global_transform * Vector3(0.03, -0.02, 0.05)
				if p == _local:
					p.call(&"begin_gesture", id, point)
				else:
					p.call(&"_rpc_gesture", id, point)
			await _until(tree, HandActionLibrary.of(id).contact)
			for rig: Array in _rigs():
				var r: ArmRig = (rig[1] as HandProps).rig
				var gap: float = _effector_gap(rig[1] as HandProps, r)
				print("  %s%s, %s : main à %.1f mm de la cible" % [id, " (poignée)" if handle else "", rig[0], gap * 1000.0])
				check(gap < 0.01, "%s (%s) %s : main à %.1f mm de la cible au contact" % [id, "poignée" if handle else "point", rig[0], gap * 1000.0])
			for b: StaticBody3D in bodies:
				b.queue_free()
			await _frames(tree, 110)
			check(not _avatar(_local).actions.is_playing(), "%s : action jamais finie" % id)
	# Objet par terre : le corps se penche et plie les genoux.
	var floor_item: StaticBody3D = _target_body(_remote, Vector3(0.0, 0.1, -0.55), true)
	await physics_frames(tree, 2)
	_remote.call(&"_rpc_gesture", &"pickup", floor_item.global_position)
	await _until(tree, 0.3)
	var props: HandProps = _avatar(_remote).props
	var left_gap: float = _effector_gap(props, props.rig)
	print("  objet au sol : main à %.0f mm, bassin abaissé de %.0f mm" % [left_gap * 1000.0, props.rig.drop * 1000.0])
	check(props.rig.drop > 0.2 and left_gap < 0.35, "le corps ne se baisse pas vers le sol (%.2f m, main à %.2f m)" % [props.rig.drop, left_gap])
	floor_item.queue_free()
	await _frames(tree, 120)
	check(props.rig.drop < 0.01, "le corps reste baissé")


## Distance entre le point de la main et son but, sur la pose finale.
func _effector_gap(p: HandProps, r: ArmRig) -> float:
	var ch: ArmChannel = r.acting(r.actions.action) if r.actions.action != null else r.left
	return (p.hand(ch.is_left()).global_transform * r.last_pivot).distance_to(r.get_skeleton().global_transform * r.last_goal.origin)


func _check_consume(tree: SceneTree) -> void:
	for id: StringName in [&"conserve", &"viande_crue", &"pilule_rouge", &"vaccin_digestif"]:
		_tag = "consommer " + id
		for p: CharacterBody3D in [_local, _remote]:
			HeldItemView.show_on(p, id)
		await _frames(tree, 60)
		var use: StringName = HandJobs.use_action(SurvivalRegistry.item(id))
		for p: CharacterBody3D in [_local, _remote]:
			p.call(&"play_action", use)
		await _until(tree, HandActionLibrary.of(use).contact)
		for rig: Array in _rigs():
			var p: HandProps = rig[1]
			var gap: float = _effector_gap(p, p.rig)
			print("  %s %s, %s : %.1f mm" % [use, id, rig[0], gap * 1000.0])
			check(gap < 0.015, "%s, %s : objet à %.1f mm de son but" % [id, rig[0], gap * 1000.0])
		await _frames(tree, 200)
		check(_avatar(_local).actions.is_playing(use), "%s : la boucle s'arrête seule" % use)
		for p: CharacterBody3D in [_local, _remote]:
			_avatar(p).stop_action()
		await _frames(tree, 60)
	# Coups : l'arme part et revient ; la bouteille quitte la main.
	for id: StringName in [&"barre_de_fer", &"couteau", &"bouteille"]:
		_tag = "frapper " + id
		for p: CharacterBody3D in [_local, _remote]:
			HeldItemView.show_on(p, id)
		await _frames(tree, 60)
		var a: HandAction = HandActionLibrary.of(WeaponFx.action_of(SurvivalRegistry.item(id)))
		for p: CharacterBody3D in [_local, _remote]:
			p.call(&"play_action", a.id)
		await _until(tree, a.contact + 0.03)
		check(HeldItemView.held_on(_remote).visible == (a.release_item <= 0.0), "%s : visibilité au contact" % id)
		await _frames(tree, 130)
		check(HeldItemView.held_on(_remote).visible, "%s : objet resté masqué" % id)


func _check_interrupt(tree: SceneTree) -> void:
	_tag = "interruption"
	for far: bool in [false, true]:
		var b: StaticBody3D = _target_body(_remote, Vector3(0.0, 1.2, -0.5), true)
		await physics_frames(tree, 2)
		_remote.call(&"_rpc_gesture", &"door", b.global_position)
		await _until(tree, 0.15)
		check(_avatar(_remote).actions.is_playing(&"door"), "action non lancée")
		if far:
			b.global_position += Vector3(0.0, 0.0, -30.0)
		else:
			b.free()
		await _frames(tree, 3)
		check(not _avatar(_remote).actions.is_playing(), "main toujours tendue vers %s" % ("un objet trop loin" if far else "un objet disparu"))
		await _frames(tree, 60)
		if is_instance_valid(b):
			b.queue_free()


func _check_leaks(tree: SceneTree) -> void:
	_tag = "échanges"
	for p: CharacterBody3D in [_local, _remote]:
		HeldItemView.show_on(p, &"")
	await _frames(tree, 10)
	var before: int = _root.find_children("*", "", true, false).size()
	for i: int in 60:
		for p: CharacterBody3D in [_local, _remote]:
			HeldItemView.show_on(p, SurvivalRegistry.ITEMS[i % SurvivalRegistry.ITEMS.size()].id)
		await _frames(tree, 4)
	for p: CharacterBody3D in [_local, _remote]:
		HeldItemView.show_on(p, &"")
	await _frames(tree, 10)
	var after: int = _root.find_children("*", "", true, false).size()
	check(after == before, "nœuds en trop après 60 changements d'objet : %d" % (after - before))
	# Personnage changé en pleine partie : l'objet reste en main.
	HeldItemView.show_on(_remote, &"couteau")
	_avatar(_remote).set_character(1)
	check(HeldItemView.held_on(_remote) != null, "objet perdu en changeant de personnage")


func _avatar(p: Node) -> PlayerAvatar:
	return p.call(&"avatar") as PlayerAvatar


## Squelettes mesurés : [nom, HandProps] (corps du distant, vue subjective du local).
func _rigs() -> Array[Array]:
	return [["corps", _avatar(_remote).props], ["vue", _avatar(_local).fp_arms.props]]


func _move(tree: SceneTree, mode: String, frames: int) -> void:
	for a: StringName in [&"move_forward", &"sprint", &"crouch"]:
		Input.action_release(a)
	if mode != "arrêt":
		Input.action_press(&"move_forward")
	if mode == "course":
		Input.action_press(&"sprint")
	if mode == "accroupi":
		Input.action_press(&"crouch")
	await _frames(tree, frames)


## Avance ; le distant suit le local à 5 m ; note la vitesse des poignets.
func _frames(tree: SceneTree, n: int) -> void:
	for i: int in n:
		_remote.call(&"_rpc_state", _local.global_position + Vector3(5.0, 0.0, 0.0), _local.rotation.y, 0.0,
				float(_local.get(&"_current_height")), true, int(_local.call(&"anim_state")))
		await tree.process_frame
		_track()


## Attend l'instant t de l'action en cours (à une image près).
func _until(tree: SceneTree, t: float) -> void:
	for i: int in 240:
		if _avatar(_remote).actions.time >= t - 0.0001:
			break
		await _frames(tree, 1)
	await _frames(tree, 1)


func _track() -> void:
	for rig: Array in _rigs():
		var p: HandProps = rig[1]
		for is_left: bool in [true, false]:
			var key: String = "%s %s" % [rig[0], is_left]
			var at: Vector3 = p.rig.channel(is_left).arm
			if _last.has(key):
				var v: float = at.distance_to(_last[key]) / DT
				if v > JUMP_MIN and v > JUMP_RATIO * _speed.get(key, 0.0):
					_jumps.append("%s %.1f m/s après %.1f (%s, action %s à %.3f s)" % [key, v, _speed.get(key, 0.0), _tag,
						p.rig.actions.action.id if p.rig.actions.action != null else &"-", p.rig.actions.time])
				_speed[key] = v
				if v > _worst_speed:
					_worst_speed = v
					_worst_where = "%s, main %s, %s" % [rig[0], "gauche" if is_left else "droite", _tag]
			_last[key] = at


func _target_body(p: Node3D, at: Vector3, handle: bool) -> StaticBody3D:
	var b: StaticBody3D = _box(Vector3(0.3, 0.3, 0.1), Vector3.ZERO)
	b.collision_layer = Interactable.LAYER
	b.add_child(Interactable.new())
	if handle:
		GripPoint.add(b, Transform3D(Basis.IDENTITY, Vector3(0.02, 0.0, 0.08)), ActionKey.Style.GRASP)
	_root.add_child(b)
	b.global_transform = p.global_transform * Transform3D(Basis.IDENTITY, at)
	return b


func _player(id: int, pos: Vector3) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	p.position = pos
	_root.add_child(p)
	return p


func _box(size: Vector3, pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	b.position = pos
	return b
