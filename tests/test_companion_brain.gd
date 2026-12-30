extends "res://tests/companion_brain_case.gd"
## Cerveau du chien : CMP-1 à CMP-9, MAI-5, REL-6, promesse 1, TEC-4.

const ORDERS: OrderSet = preload("res://companions/dog/orders/dog_orders.tres")


func run(tree: SceneTree) -> void:
	_test_data()
	await _open_brain(tree)
	_test_bark_chances()
	await _test_first_sight()
	await _test_follow()
	await _test_whims()
	await _test_ground_food()
	await _test_mourning()
	await _test_hit_by_friend()
	await _test_door_and_startle()
	await _test_lost()
	var ms: float = float(_usec) / maxf(_ticks, 1.0) / 1000.0
	print("    cerveau : %.3f ms par image physique en moyenne (%d images)" % [ms, _ticks])
	check(ms < 0.25, "cerveau trop cher : %.3f ms par image (TEC-4)" % ms)
	await _close()


## Chaque ordre et chaque accueil mène à un comportement du bon étage ; chaque clip cité existe.
func _test_data() -> void:
	var ids: Dictionary = {}
	for b: BehaviourDef in DEF.behaviours:
		check(not ids.has(b.id), "comportement en double : %s" % b.id)
		ids[b.id] = b
		check(b.logic != null and b.logic.new() is Behaviour, "%s : logique absente" % b.id)
		var clips: Array = (b.params.get(&"clips", []) as Array) + (b.params.get(&"gestures", []) as Array)
		if b.params.has(&"pose"):
			clips.append(b.params[&"pose"])
		for c: StringName in clips:
			check(DEF.tuning.clips.has(c) or DEF.tuning.micro_gestures.has(c), "%s : geste inconnu %s" % [b.id, c])
	for r: OrderRule in DEF.order_rules:
		var b: BehaviourDef = ids.get(r.behaviour)
		check(r.behaviour == &"" or (b != null and b.tier == BehaviourDef.Tier.ORDER), "ordre %s sans comportement" % r.order)
	for l: BondLevel in DEF.levels:
		check(ids.has(l.greeting) and (ids[l.greeting] as BehaviourDef).tier == BehaviourDef.Tier.SOCIAL, "accueil absent : %s" % l.greeting)
	for def: OrderDef in ORDERS.orders:
		check(not def.is_order() or DEF.order_rule(def.id) != null, "ordre sans règle : %s" % def.id)


## Promesse 1 : plus il connaît quelqu'un, moins il aboie à sa vue.
func _test_bark_chances() -> void:
	var p: Node3D = _player(2, Vector3(0, 0, 30))
	var barks: Dictionary[StringName, float] = {}
	for level: StringName in [&"hostile", &"inconnu", &"connu", &"ami", &"intime"] as Array[StringName]:
		_bond(2, level)
		var n: int = 0
		for i: int in 600:
			n += int(dog.mind.people.meet(2, p).bark)
		barks[level] = n / 600.0
	check(barks[&"inconnu"] > 0.6 and barks[&"hostile"] > 0.7, "un inconnu le laisse muet : %s" % [barks])
	check(barks[&"inconnu"] > barks[&"connu"] * 2.0 and barks[&"connu"] > barks[&"ami"] * 2.0, "paliers mal étagés : %s" % [barks])
	check(barks[&"intime"] == 0.0, "aboie sur un intime")
	dog.mind.silent = 5.0
	_bond(2, &"hostile")
	check(not dog.mind.people.meet(2, p).bark, "« chut » n'empêche pas d'aboyer")
	_clear_players()


## La même arrivée, vécue jusqu'au bruit entendu par un monstre ; recharge par joueur (CMP-5, DAN-3).
func _test_first_sight() -> void:
	var heard: Dictionary[StringName, int] = {}
	var greeted: Dictionary[StringName, int] = {}
	for level: StringName in [&"inconnu", &"intime"] as Array[StringName]:
		heard[level] = 0
		greeted[level] = 0
		for i: int in 8:
			await _new_dog(100 + i)
			var ear := Beast.new()
			_world.add_child(ear)
			ear.global_position = Vector3(0, 0, -25)
			ear.remove_from_group(MonsterHit.GROUP)
			_bond(2, level)
			var said: Array[StringName] = []
			_body.spoke.connect(func(sound: StringName, noise: float) -> void:
				if sound == &"bark" and noise >= 26.0:
					said.append(sound))
			_player(2, Vector3(0, 0, 13))
			greeted[level] += int(await _run(2.5, _doing([DEF.levels[DEF.level_index(level)].greeting])))
			await _run(1.5)
			heard[level] += int(not said.is_empty())
			var met: PeopleSense.Person = dog.mind.people.of(dog.mind.player_of(2))
			check(met != null and met.recharge > 20.0, "pas de recharge après l'accueil")
			ear.free()
			_clear_players()
	check(greeted[&"inconnu"] == 8 and greeted[&"intime"] == 8, "accueils joués : %s" % [greeted])
	check(heard[&"inconnu"] >= 4 and heard[&"intime"] == 0, "aboiements à la vue : %s" % [heard])


## CMP-1 : suivre de façon lâche. Le maître marche, trotte, s'arrête.
func _test_follow() -> void:
	await _new_dog(7)
	var p: Node3D = _player(2, Vector3(0, 0, 3))
	_make_master(2)
	var gaps := PackedFloat32Array()
	var stats: Dictionary[StringName, int] = {&"ahead": 0, &"behind": 0, &"sniff": 0, &"fast": 0}
	var angle: Array[float] = [0.0]
	var speed: Array[float] = [1.7]
	var walk: Callable = func() -> bool:
		# Grand cercle : le maître ne sort jamais du terrain.
		angle[0] += speed[0] / 18.0 * DT
		var at := Vector3(sin(angle[0]) * 18.0, 0.0, 3.0 + (1.0 - cos(angle[0])) * 18.0 - 18.0)
		var heading: Vector3 = (at - p.global_position).normalized()
		p.global_position = at
		var to: Vector3 = dog.global_position - at
		gaps.append(to.length())
		stats[&"ahead"] += int(to.dot(heading) > 1.0)
		stats[&"behind"] += int(to.dot(heading) < -1.0)
		stats[&"sniff"] += int(_body.animator.get_gesture() == &"sniff")
		stats[&"fast"] += int(_body.speed() > 3.4)
		return false
	p.global_position = Vector3(0, 0, -15)
	await _run(70.0, walk)
	speed[0] = 4.0
	await _run(15.0, walk)
	var mean: float = 0.0
	var top: float = 0.0
	for g: float in gaps:
		mean += g / gaps.size()
	for g: float in gaps.slice(int(20.0 / DT)):
		top = maxf(top, g)
	print("    suivi : écart moyen %.1f m, max %.1f m, devant %d %%, derrière %d %%" % [mean, top, stats[&"ahead"] * 100 / gaps.size(), stats[&"behind"] * 100 / gaps.size()])
	check(mean > 1.8 and mean < 8.0, "écart moyen au maître : %.1f m" % mean)
	check(top < 22.0, "maître perdu : %.1f m" % top)
	check(stats[&"ahead"] > gaps.size() / 20 and stats[&"behind"] > gaps.size() / 20, "toujours à la même place : %s" % [stats])
	check(stats[&"sniff"] > 60, "ne s'arrête jamais renifler")
	check(stats[&"fast"] > 60, "ne galope jamais pour rattraper")
	_clear_players()


## CMP-2, CMP-4, CMP-6 : au calme, des envies variées, puis il s'installe près de son maître.
func _test_whims() -> void:
	await _new_dog(11)
	var p: Node3D = _player(2, Vector3(2, 0, 0))
	_make_master(2)
	dog.mind.needs.add(&"fear", -1.0)
	dog.mind.needs.add(&"energy", -0.45)
	var seen: Dictionary[StringName, int] = {}
	var far: Array[float] = [0.0]
	dog.brain.changed.connect(func(id: StringName) -> void: seen[id] = seen.get(id, 0) + 1)
	await _run(150.0, func() -> bool:
		far[0] = maxf(far[0], dog.global_position.distance_to(p.global_position))
		return false)
	print("    au calme : %s" % [seen])
	check(seen.size() >= 5, "peu d'envies : %s" % [seen])
	check(seen.has(&"sit") or seen.has(&"lie"), "ne s'installe jamais")
	check(seen.has(&"sleep"), "ne s'endort pas, fatigué et au calme")
	check(far[0] < 14.0, "s'éloigne de son maître immobile : %.1f m" % far[0])
	# L'humeur et la personnalité pèsent sur les envies.
	var mad: Behaviour = dog.brain.find(&"zoomies")
	dog.mind.needs.add(&"energy", 1.0)
	dog.global_position = Vector3.ZERO
	_trait(&"playful", 0.9)
	var wild: float = mad.urge()
	_trait(&"playful", 0.2)
	var tame: float = mad.urge()
	dog.mind.needs.add(&"fear", 1.0)
	check(wild > tame * 1.8 and tame > 0.0 and mad.urge() < tame * 0.5, "folie insensible au caractère : %.2f %.2f" % [wild, tame])
	_clear_players()


## Aliment au sol : mangé, au bénéfice de qui l'a posé ; un inconnu qui s'agite tout près l'en empêche (immobile, non).
func _test_ground_food() -> void:
	await _new_dog(51)
	var p: Node3D = _player(2, Vector3(0, 0, 7))
	_bond(2, &"inconnu")
	dog.mind.needs.add(&"hunger", 0.4)
	dog.offer_ground_food("", Vector3(0, 0, 6.5), 2)
	check(not await _run(3.0, func() -> bool:
		p.global_position.x = sin(dog.mind.clock() * 3.0) * 0.6
		return dog.activity() == &"eat_ground"), "vient manger aux pieds d'un inconnu qui s'agite")
	p.global_position = Vector3(0, 0, 14)
	var trust: float = dog.mind.bonds.state(2).trust
	check(await _run(30.0, func() -> bool: return dog.mind.bonds.state(2).trust > trust + 5.0), "ne mange pas (%s)" % dog.activity())
	check(dog.mind.ground_food.is_empty() and dog.mind.needs.get_need(&"hunger") < 0.6, "repas sans effet")
	_clear_players()


## MAI-5 : maître mort, il va à l'endroit et gémit, puis le deuil finit.
func _test_mourning() -> void:
	await _new_dog(61)
	var p: Node3D = _player(2, Vector3(0, 0, 9))
	_make_master(2)
	await _run(0.5)
	p.remove_from_group(&"player")
	p.global_position = Vector3(30, 0, 30)
	var cries: Array[StringName] = []
	_body.spoke.connect(func(s: StringName, _n: float) -> void: cries.append(s))
	await _run(12.0)
	check(dog.activity() == &"mourn" and _flat(Vector3(0, 0, 9)) < 3.0, "ne pleure pas son maître : %s" % dog.activity())
	check(cries.has(&"whine"), "deuil muet")
	dog.mind.masters.mourning_left = 0.1
	await _run(0.6)
	check(dog.activity() != &"mourn", "deuil sans fin")
	_clear_players()


## REL-6 : frappé par un ami, il fuit en gémissant et ne mord pas.
func _test_hit_by_friend() -> void:
	await _new_dog(71)
	var p: Node3D = _player(2, Vector3(0, 0, 1.5))
	_make_master(2)
	var affection: float = dog.mind.bonds.state(2).affection
	dog.hurt(20.0, p)
	var bitten: bool = await _run(5.0, func() -> bool: return _body.animator.get_gesture() == &"attack")
	check(dog.mind.bonds.state(2).affection < affection - 25.0, "coup sans conséquence")
	check(not bitten and dog.activity() == &"shy" and dog.global_position.distance_to(p.global_position) > 7.0,
			"ne fuit pas qui l'a frappé : %s à %.1f m" % [dog.activity(), dog.global_position.distance_to(p.global_position)])
	check(_body.modifier.tail == &"tucked", "queue : %s" % _body.modifier.tail)
	_clear_players()


## CMP-7, CMP-9.
func _test_door_and_startle() -> void:
	await _new_dog(81)
	var p: Node3D = _player(2, Vector3(0, 0, -7))
	_make_master(2)
	var door := Node3D.new()
	_world.add_child(door)
	door.global_position = Vector3(0, 0, -1)
	_body.mover.door = door
	check(await _run(2.0, _doing([&"door"])), "ne gratte pas à la porte : %s" % dog.activity())
	check(await _run(2.0, func() -> bool: return _body.animator.get_gesture() == &"dig"), "porte : pas de geste")
	_body.mover.door = null
	door.free()
	check(await _run(2.0, _doing([&"follow"])), "porte ouverte, il ne passe pas : %s" % dog.activity())
	dog.startle(Vector3(5, 0, 0), 0.9)
	check(await _run(0.5, _doing([&"startle"])), "ne sursaute pas")
	# Un coup tout près (arme sur un meuble, objet lancé) ; au loin, rien.
	await _new_dog(83)
	await _run(1.0)
	dog.hear_blow(Vector3(9, 0, 0))
	check(not await _run(0.5, _doing([&"startle"])), "sursaute pour un coup lointain")
	dog.hear_blow(Vector3(2, 0, 0))
	check(await _run(0.5, _doing([&"startle"])), "un coup à 2 m ne lui fait rien")
	# Un inconnu qui lui court dessus.
	_clear_players()
	await _new_dog(82)
	p = _player(3, Vector3(0, 0, 9))
	await _run(5.0)
	p.global_position = dog.global_position + Vector3(0, 0, 6)
	var trust: float = 5.0
	dog.mind.bonds.state(3).trust = trust
	check(await _run(1.6, func() -> bool:
		p.global_position = p.global_position.move_toward(dog.global_position, 4.2 * DT)
		return dog.activity() == &"step_aside"), "ne s'écarte pas de qui lui court dessus : %s" % dog.activity())
	await _run(0.5)
	check(dog.mind.bonds.state(3).trust < trust, "être poursuivi ne lui fait rien")
	_clear_players()


## CMP-8 : perdu et hors de vue, il rejoint son maître ; jamais sous les yeux d'un joueur.
func _test_lost() -> void:
	await _new_dog(91)
	var p: Node3D = _player(2, Vector3(30, 0, 30))
	_make_master(2)
	dog.set_physics_process(false)  # Le cerveau dort : seul le sauvetage agit.
	_body.teleport(Vector3(-30, 0, -30), 0.0)
	p.look_at(Vector3(-30, 0, -30))
	check(dog._rescue.seen(p.global_position - p.global_basis.z * 10.0), "point devant le joueur : non vu")
	check(not dog._rescue.seen(p.global_position + p.global_basis.z * 10.0), "point dans son dos : vu")
	await physics_frames(_tree, 2)
	for i: int in 12:
		dog._rescue.tick(1.0)
	var d: float = dog.global_position.distance_to(p.global_position)
	check(d > 5.0 and d < 24.0, "ne rejoint pas son maître : %.0f m" % d)
	check(not dog._rescue.seen(dog.global_position), "réapparaît sous ses yeux")
	_clear_players()
