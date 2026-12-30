extends "res://tests/companion_brain_case.gd"
## Ordres vus du chien : à qui il répond, ce qu'il fait, ce qu'il refuse (ORD-5 à ORD-8).

const ORDERS: OrderSet = preload("res://companions/dog/orders/dog_orders.tres")


func run(tree: SceneTree) -> void:
	await _open_brain(tree)
	await _test_heed()
	await _test_orders()
	await _test_brief()
	await _test_refusal()
	await _test_talk()
	await _test_search_and_fetch()
	await _close()


## Une parole sans son nom : de près, ou en le regardant, et assez claire.
func _test_heed() -> void:
	await _new_dog(3)
	var p: Node3D = _player(2, Vector3(0, 0, 5))
	p.rotation.y = PI  # Dos tourné (il regarde vers +Z).
	var desk: OrderDesk = dog._desk
	var o := Order.create(ORDERS.find(&"sit"), _utter("assis", p))
	o.confidence = 0.6
	check(desk.heeds(o, 3.0), "ordre clair, tout près : ignoré")
	check(not desk.heeds(o, 12.0), "retient une phrase dite au loin, dos tourné")
	p.rotation.y = 0.0
	p.get_node(^"Head").look_at(dog.global_position + Vector3.UP * 0.5)
	check(desk.heeds(o, 12.0), "ignore qui le regarde")
	o.confidence = 0.38
	check(not desk.heeds(o, 3.0), "obéit à une phrase à peine comprise")
	o.named = true
	check(desk.heeds(o, 40.0), "ignore son nom")
	_clear_players()


func _test_orders() -> void:
	await _new_dog(21)
	var p: Node3D = _player(2, Vector3(0, 0, 4))
	var other: Node3D = _player(3, Vector3(12, 0, -8))
	_make_master(2)
	_bond(3, &"ami")
	dog.mind.names_of = func() -> Dictionary: return {2: "Alice", 3: "Bastien"}
	_say("Rex assis", p)
	await _run(2.0)
	check(_body.animator.get_pose() == &"sit" and dog.activity() == &"hold_pose", "assis : %s" % dog.activity())
	check(dog.mind.obedience.learned(&"sit") > 0.0, "ordre réussi non retenu")
	_say("Rex couché", p)
	await _run(1.5)
	check(_body.animator.get_pose() == &"lie", "couché après assis : %s" % _body.animator.get_pose())
	_say("Rex reste", p)
	await _run(1.0)
	check(_body.animator.get_pose() == &"lie", "« reste » le fait se relever")
	p.global_position = Vector3(0, 0, 16)
	await _run(4.0)
	check(_flat(Vector3.ZERO) < 3.5, "« reste » non tenu : suit son maître")
	_say("Rex viens ici", p)
	check(await _run(9.0, func() -> bool: return dog.global_position.distance_to(p.global_position) < 2.2), "ne vient pas")
	_say("Rex va là-bas", p, true, Vector3(-9, 0, 10))
	check(await _run(9.0, func() -> bool: return _flat(Vector3(-9, 0, 10)) < 1.2), "ne va pas au point visé")
	_say("Rex va voir Bastien", p)
	check(await _run(14.0, func() -> bool: return dog.global_position.distance_to(other.global_position) < 2.2), "ne va pas voir Bastien")
	_say("Rex stop", p)
	await _run(0.5)
	check(dog.activity() == &"stop" and _body.speed() < 0.5, "stop ignoré")
	await _run(2.5)
	_say("Rex donne la patte", p)
	check(await _run(4.0, func() -> bool: return _body.animator.get_gesture() == &"paw"), "ne donne pas la patte")
	await _run(1.5)
	var tricks: float = dog.mind.obedience.learned(&"play_dead")
	_say("Rex fais le mort", p)
	await _run(4.0)
	check(_body.animator.get_pose() == &"belly" and dog.mind.obedience.learned(&"play_dead") > tricks, "ne fait pas le mort : %s" % dog.activity())
	_say("Rex chut", p)
	await _run(0.5)
	check(dog.mind.silent > 30.0 and dog.mind.order != null and dog.mind.order.id == &"play_dead", "chut sans effet, ou efface l'ordre en cours")
	_say("Rex va-t'en", p)
	await _run(8.0)
	check(dog.global_position.distance_to(p.global_position) > 10.0, "va-t'en ignoré")
	_say("Rex garde", other)
	await _run(12.0)
	check(dog.activity() == &"guard" and dog.global_position.distance_to(other.global_position) < 5.0, "ne garde pas : %s" % dog.activity())
	_say("Rex suis-moi", p)
	await _run(12.0)
	check(dog.activity() == &"follow_order" and dog.global_position.distance_to(p.global_position) < 5.0, "suis-moi ignoré : %s à %.1f m" % [dog.activity(), dog.global_position.distance_to(p.global_position)])
	_say("Rex doucement", p)
	await _run(0.6)
	p.global_position += Vector3(4, 0, 0)
	await _run(2.0)
	check(_body.mover.pace == &"crawl", "ne rampe pas")
	_clear_players()


## Un ordre bref ne fait qu'interrompre l'ordre durable, qui garde le temps qui lui restait.
func _test_brief() -> void:
	await _new_dog(25)
	var p: Node3D = _player(2, Vector3(0, 0, 4))
	_make_master(2)
	_say("Rex assis", p)
	await _run(1.0)
	_say("Rex reste", p)
	await _run(2.0)
	var left: float = dog.mind.order_time
	for brief: String in ["Rex chut", "Rex aboie", "Rex donne la patte"]:
		_say(brief, p)
		await _run(6.0)
		check(dog.mind.order != null and dog.mind.order.id == &"stay" and dog.activity() == &"hold_pose", "« %s » fait oublier « reste » : %s" % [brief, dog.activity()])
	check(dog.mind.order_time < left and dog.mind.order_time > left - 20.0, "durée de « reste » : %.0f s puis %.0f s" % [left, dog.mind.order_time])
	p.global_position = Vector3(0, 0, 15)
	await _run(4.0)
	check(_flat(Vector3.ZERO) < 2.0, "quitte son poste après un ordre bref")
	_say("Rex aboie", p)
	_say("Rex viens", p)
	await _run(1.0)
	check(dog.mind.order != null and dog.mind.order.id == &"come", "un nouvel ordre durable ne remplace pas l'ancien")
	dog.hurt(5.0, null)
	await _run(0.5)
	check(dog.mind.order == null, "blessé, il garde ses ordres")
	_clear_players()


## ORD-7, ORD-8 : un refus se voit, attaquer demande une forte confiance, répéter agace.
func _test_refusal() -> void:
	await _new_dog(31)
	var p: Node3D = _player(2, Vector3(0, 0, 4))
	_bond(2, &"inconnu")
	await _run(6.0)
	var answers: Array[bool] = []
	dog.order_answered.connect(func(_peer: int, _id: StringName, ok: bool) -> void: answers.append(ok))
	var gestures: Array[StringName] = []
	_body.gestured.connect(func(id: StringName) -> void: gestures.append(id))
	p.global_position = dog.global_position + Vector3(0, 0, 9)
	_say("Rex donne la patte", p, false)
	var shown: bool = await _run(3.0, _doing([&"refuse"]))
	await _run(0.3)
	check(answers == ([false] as Array[bool]) and shown, "refus invisible : %s, %s" % [answers, dog.activity()])
	check(gestures.has(&"tilt_head") or gestures.has(&"yawn"), "refus sans geste : %s" % [gestures])
	var desk: OrderDesk = dog._desk
	var attack: Order = OrderParser.parse(_utter("Rex attaque", p), dog.listener.order_set, dog.listener.names)[0]
	_bond(2, &"ami")
	check(desk.chance(attack) == 0.0, "attaque sans confiance forte (ORD-8)")
	_bond(2, &"intime")
	var calm: float = desk.chance(attack)
	for i: int in 4:
		dog.mind.obedience.note_asked(&"attack")
	check(calm > 0.2 and desk.chance(attack) < calm, "répéter n'agace pas")
	# Jamais contre un joueur : visé, sans monstre, l'ordre n'a pas de cible.
	_say("Rex attaque", p, true, p.global_position)
	var bitten: bool = await _run(2.0, func() -> bool: return _body.animator.get_gesture() == &"attack")
	check(not bitten, "attaque un joueur")
	_clear_players()


## ORD-5, ORD-6 : félicitations, gronderie, douceur, nom (maître seulement).
func _test_talk() -> void:
	await _new_dog(41)
	var p: Node3D = _player(2, Vector3(0, 0, 3))
	var other: Node3D = _player(3, Vector3(3, 0, 0))
	_make_master(2, &"ami")
	_bond(3, &"connu")
	var cares: Array[String] = []
	dog.cared.connect(func(peer: int, e: CareEvent) -> void: cares.append("%d:%s" % [peer, e.id]))
	dog.mind.obedience.note_obeyed(&"sit")
	var before: float = dog.mind.obedience.learned(&"sit")
	_say("bon chien Rex", p, false)
	_say("Rex méchant chien", other, false)
	check(cares.has("2:praise") and cares.has("3:scold"), "paroles sans effet : %s" % [cares])
	check(dog.mind.obedience.learned(&"sit") > before, "féliciter n'ancre pas l'ordre")
	_say("Rex tu t'appelles Biscuit", other, false)
	check(dog.dog_name == "Rex", "un autre que le maître l'a renommé")
	_say("tu t'appelles Biscuit", p, false)
	check(dog.dog_name == "Biscuit" and dog.listener.names.has("Biscuit") and dog.listener.names.has("chien"), "nom : %s" % dog.dog_name)
	_clear_players()


## « Cherche à manger » mène à l'objet encore là ; « rapporte » passe par le contrat des jouets.
func _test_search_and_fetch() -> void:
	var p: Node3D = _player(1, Vector3(0, 0, 3))
	var game: SurvivalGame = SurvivalGame.create(players)
	_world.add_child(game)
	await _new_dog(95, game)
	_make_master(1)
	var goal := Vector3(9, 0, -6)
	game.sync.broadcast(&"dropped", ["d:1", ItemStack.new(&"bandage").to_array(), Vector3(2, 0, 0)])
	game.sync.broadcast(&"dropped", ["d:2", ItemStack.new(&"conserve").to_array(), goal])
	var barks: Array[float] = []
	_body.spoke.connect(func(s: StringName, n: float) -> void:
		if s == &"bark":
			barks.append(n))
	_say("Rex cherche à manger", p)
	check(await _run(15.0, func() -> bool: return _flat(goal) < 1.2 and not barks.is_empty()), "ne trouve pas la conserve (%s)" % dog.activity())
	check(not barks.is_empty() and barks[0] < 10.0, "aboie fort devant sa trouvaille")
	var toy := Toy.new()
	_world.add_child(toy)
	toy.global_position = Vector3(-7, 0, 5)
	_say("Rex rapporte la balle", p)
	check(await _run(12.0, func() -> bool: return dog.mind.carrying == &"ball"), "ne prend pas la balle")
	check(await _run(12.0, func() -> bool: return toy.dropped), "ne rapporte pas la balle")
	check(toy.global_position.distance_to(p.global_position) < 2.5 and dog.mind.carrying == &"", "balle rendue trop loin")
	_clear_players()
	game.free()
	toy.free()


class Toy extends Node3D:
	var holder: Node3D
	var dropped: bool = false
	func _init() -> void: add_to_group(&"companion_toy")
	func held() -> bool: return holder != null
	func take(c: Node3D) -> void: holder = c
	func release(at: Vector3) -> void:
		holder = null
		dropped = true
		global_position = at
