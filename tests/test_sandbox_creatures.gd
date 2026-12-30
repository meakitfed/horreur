extends TestCase
## Bac à sable, scène jouée directement (F6 de l'éditeur) : monstres enfermés, sans prise à travers la vitre, puis
## libérés ; saisie sans danger ; chien qui obéit, relation, besoins, mort et remplaçant.

const SCENE := preload("res://sandbox/sandbox.tscn")

var _s: Sandbox


func run(tree: SceneTree) -> void:
	_s = SCENE.instantiate()
	tree.root.add_child(_s)
	await wait_real(tree, func() -> bool: return _s.is_open, 30.0)
	check(_s.is_open, "le bac à sable ne s'ouvre pas")
	if _s.is_open:
		await _check_dog(tree)
		_s.press(&"chien/retirer")
		await _check_monster(tree)
		await _check_procedural(tree)
	_s.queue_free()
	await tree.process_frame


# --------------------------------------------------------------------------- monstres

func _cage(id: StringName) -> SandboxCage:
	for c: Node in _s.site.find_children("*", "SandboxCage", true, false):
		if (c as SandboxCage).id() == id:
			return c as SandboxCage
	return null


func _inside(cage: SandboxCage, m: Node3D) -> bool:
	return cage.area().grow(0.1).has_point(Vector2(m.global_position.x, m.global_position.z))


func _check_monster(tree: SceneTree) -> void:
	var id: StringName = MonsterRegistry.DEFS[0].id
	var cage: SandboxDefCage = _cage(id) as SandboxDefCage
	var key: String = "monstre/%s/" % id
	# Au plus près de la vitre que la barrière permet : on pousse dessus.
	_s.player.global_position = cage.to_global(Vector3(0.0, 0.05, _s.tuning.rail_distance + 1.0))
	for i: int in 90:
		_s.player.move_and_collide(cage.global_basis * Vector3(0.0, 0.0, -0.03))
		await tree.physics_frame
	var gap: float = cage.to_local(_s.player.global_position).z
	check(gap >= _s.tuning.rail_distance, "la barrière laisse passer le joueur (%.2f m)" % gap)
	_s.press(StringName(key + "apparaitre"))
	check(cage.has_monster(), "monstre non apparu")
	var m: Monster = cage.monster
	var grabbed: Array[bool] = [false]
	m.attack.started.connect(func(_p: Node3D) -> void: grabbed[0] = true)
	m.alert_to(_s.player.global_position)
	await physics_frames(tree, 120 * 8)
	check(_inside(cage, m), "monstre sorti d'une cage fermée")
	check(not grabbed[0], "saisie à travers la vitre")
	_s.press(StringName(key + "dormir"))
	var at: Vector3 = m.global_position
	await physics_frames(tree, 60)
	check(m.global_position.distance_to(at) < 0.01, "monstre endormi qui bouge")
	_s.press(StringName(key + "dormir"))
	_s.press(StringName(key + "porte"))
	_s.player.global_position = cage.to_global(Vector3(0.0, 0.05, _s.tuning.corridor - 1.0))
	m.alert_to(_s.player.global_position)
	for i: int in 30:
		if grabbed[0] or not _inside(cage, m):
			break
		m.alert_to(_s.player.global_position)
		await physics_frames(tree, 60)
	check(not _inside(cage, m), "monstre libéré qui ne sort pas (%s)" % m.get_state_name())
	for i: int in 30:
		if grabbed[0]:
			break
		await physics_frames(tree, 60)
	if grabbed[0]:
		await wait_real(tree, func() -> bool: return not m.attack.active, 12.0)
		check(not m.attack.active and not _s.game.run.is_over, "saisie sans fin ou mortelle")
		check(_s.player.is_physics_processing(), "joueur encore figé après la saisie")
	else:
		check(false, "le monstre libéré n'attaque pas (%s)" % m.get_state_name())
	_s.press(StringName(key + "retirer"))
	check(not cage.has_monster(), "monstre non retiré")
	_s.press(StringName(key + "porte"))
	await physics_frames(tree, 180)


func _check_procedural(tree: SceneTree) -> void:
	var cage: SandboxProcCage = _cage(&"procedural") as SandboxProcCage
	_s.player.global_position = cage.to_global(Vector3(0.0, 0.05, _s.tuning.corridor - 1.0))
	for a: PMArchetype in PMArchetypeRegistry.LIST:
		_s.press(StringName("archetype/%s" % a.id))
		await wait_real(tree, cage.has_monster, 15.0)
		check(cage.has_monster() and cage.monster().genome.archetype_id == a.id, "archétype %s non apparu" % a.id)
		await physics_frames(tree, 120)
		check(cage.has_monster() and _inside(cage, cage.monster()), "%s sorti de la cage" % a.id)
	# Un archétype hardi : les craintifs restent au fond, la lampe du joueur les fige.
	_s.press(&"archetype/grand_maigre")
	await wait_real(tree, cage.has_monster, 15.0)
	_s.press(&"monstre/procedural/porte")
	var out: bool = false
	for i: int in 40:
		await physics_frames(tree, 60)
		out = out or not _inside(cage, cage.monster())
		if out:
			break
	check(out, "monstre procédural libéré qui ne sort pas")
	_s.press(&"monstre/procedural/retirer")
	await physics_frames(tree, 2)
	check(not cage.has_monster(), "monstre procédural non retiré")


# --------------------------------------------------------------------------- chien

func _check_dog(tree: SceneTree) -> void:
	var dog: Companion = _s.dogs.first()
	check(dog != null, "pas de chien dans l'enclos")
	if dog == null:
		return
	var room: SandboxRoom = _s.site.room_of(&"chien")
	_s.player.global_position = room.to_global(Vector3(0.0, 0.05, -4.0))
	for i: int in dog.def.levels.size():
		_s.press(StringName("chien/palier/%s" % dog.def.levels[i].id))
		check(dog.mind.bonds.level_index(1) == i, "palier %s non atteint" % dog.def.levels[i].id)
	_s.press(&"chien/maitre")
	check(dog.mind.masters.master == 1, "le joueur n'est pas devenu son maître")
	for n: NeedDef in dog.def.needs:
		_s.press(StringName("chien/%s/plein" % n.id))
		check(dog.mind.needs.get_need(n.id) > 0.99, "besoin %s non rempli" % n.id)
		_s.press(StringName("chien/%s/vide" % n.id))
	_s.press(&"chien/energy/plein")
	await physics_frames(tree, 120)
	var sat: bool = false
	for i: int in 4:
		_s.speech.say("%s, assis !" % dog.dog_name, Utterance.TEXT)
		for f: int in 12:
			await physics_frames(tree, 30)
			sat = sat or dog.body.animator.get_pose() == &"sit"
		if sat:
			break
	check(sat, "le chien ne s'assoit pas (%s)" % dog.activity())
	var board: SandboxDogBoard = room.get(&"board")
	check(board.phrase.contains("assis"), "phrase absente du tableau : %s" % board.phrase)
	check(board.order != SandboxDogBoard.NOTHING and board.confidence.ends_with("%"), "ordre absent du tableau : %s" % board.order)
	check(board.answer == "il obéit", "réponse du tableau : %s" % board.answer)
	_s.press(&"chien/blesser")
	check(dog.mind.health < dog.def.tuning.health, "chien non blessé")
	_s.press(&"chien/a_terre")
	check(dog.is_downed(), "chien pas à terre")
	_s.press(&"chien/soigner")
	check(not dog.is_downed() and is_equal_approx(dog.mind.health, dog.def.tuning.health), "chien non soigné")
	_s.press(&"chien/gamelle")
	check(_s.game.items.dropped.has("d:bac_gamelle"), "gamelle vide")
	_s.press(&"chien/tuer")
	check(dog.is_dead(), "chien vivant")
	await physics_frames(tree, 30)
	_s.press(&"chien/nouveau")
	await physics_frames(tree, 10)
	check(_s.dogs.first() != null and not _s.dogs.first().is_dead(), "pas de nouveau chien")
