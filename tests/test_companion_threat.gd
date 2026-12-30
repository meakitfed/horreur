extends "res://tests/companion_brain_case.gd"
## Menace qui dure : ordres donnés face au monstre, peur qui plafonne puis retombe, monstre lointain oublié, étages ;
## saisie dont la victime disparaît.


func run(tree: SceneTree) -> void:
	await _open_brain(tree)
	await _test_told_in_danger()
	await _test_fear()
	await _test_forgets()
	await _test_floors()
	await _test_gone_victim()
	await _close()


## Un ordre donné face au monstre agit, ou se refuse visiblement ; « chut » agit toujours (DAN-2).
func _test_told_in_danger() -> void:
	for bold: bool in [false, true] as Array[bool]:
		await _new_dog(18)
		_trait(&"courage", 1.0 if bold else 0.6)
		var p: Node3D = _player(2, Vector3(0, 0, 3))
		_make_master(2)
		dog.mind.bonds.state(2).trust = 100.0 if bold else 80.0
		dog.mind.needs.add(&"fear", -1.0)
		var m: Beast = _beast(Vector3(0, 0, -8))
		await _run(8.0, _doing([&"interpose"]))
		check(dog.activity() == &"interpose", "ne s'interpose pas : %s" % dog.activity())
		var said: Array[StringName] = []
		_body.spoke.connect(func(s: StringName, _n: float) -> void: said.append(s))
		var o: Order = OrderParser.parse(_utter("Rex assis", p), dog.listener.order_set, dog.listener.names)[0]
		check(dog._desk._overwhelmed(o, DEF.order_rule(o.id)) == not bold, "ordre face au danger, %s" % ["brave" if bold else "moins brave"])
		if bold:
			dog.mind.accept(o, DEF.order_rule(o.id))
			await _run(1.0)
			check(dog.activity() == &"hold_pose", "ordre accepté sans effet : %s" % dog.activity())
		else:
			dog._desk._refuse_in_danger(o)
			await _run(0.3)
			check(said.has(&"whine") and _body.modifier.look_point.distance_to(p.global_position + Vector3.UP * 1.5) < 0.5, "refus invisible face au danger")
		_say("Rex chut", p)
		said.clear()
		await _run(6.0)
		check(said.is_empty() and dog.mind.silent > 20.0, "« chut » face au monstre : encore %s" % [said])
		m.free()
		_clear_players()


## La peur s'arrête à un plafond qui suit la menace, et retombe vite une fois le danger parti.
func _test_fear() -> void:
	await _new_dog(20)
	_trait(&"courage", 0.7)
	_player(2, Vector3(0, 0, 2))
	_make_master(2)
	var m: Beast = _beast(Vector3(0, 0, -14))
	await _run(90.0, func() -> bool:
		m.global_position = dog.global_position + Vector3(0, 0, -14)
		return false)
	var far: float = dog.mind.needs.get_need(&"fear")
	check(dog.mind.threats.level() == 2 and far > 0.3 and far < 0.65, "monstre qui rôde à 14 m : peur %.2f" % far)
	await _run(60.0, func() -> bool:
		m.global_position = dog.global_position + Vector3(0, 0, -5)
		return false)
	var near: float = dog.mind.needs.get_need(&"fear")
	check(near > far + 0.1, "monstre tout près : peur %.2f, pas plus que de loin" % near)
	m.free()
	await _run(45.0)
	check(dog.mind.needs.get_need(&"fear") < 0.3, "encore terrifié 45 s après : %.2f" % dog.mind.needs.get_need(&"fear"))
	_clear_players()


## Un monstre déjà senti, parti en chasse au bout du monde, ne l'inquiète plus.
func _test_forgets() -> void:
	await _new_dog(22)
	var m: Monster = _monster(Vector3(0, 0, -20))
	await _run(1.0)
	check(dog.mind.threats.all().size() == 1, "monstre non senti")
	m.change_state(Monster.CHASE)
	m.global_position = Vector3(0, 0, -88)
	await _run(1.0)
	check(dog.mind.threats.level() == 0 and dog.mind.threats.all().is_empty(), "sent un monstre à 88 m : degré %d" % dog.mind.threats.level())
	m.global_position = Vector3(0, 0, -20)
	await _run(1.0)
	check(m.attack.started.get_connections().size() <= 2 and dog.mind.threats.all().size() == 1, "saisie branchée plusieurs fois")
	m.free()


## Le monstre est à l'étage du dessous : il ne le frappe pas à travers le plancher.
func _test_floors() -> void:
	await _new_dog(24)
	var p: Node3D = _player(2, Vector3(0.5, -2.7, -1.0))
	_make_master(2)
	var m: Monster = _monster(Vector3(0, -2.7, 0))
	m._bind_player(p)
	m.change_state(Monster.ATTACK)
	m.set_physics_process(false)
	await _run(2.0)
	check(not dog.is_downed() and m.attack.active, "sacrifice à travers le plancher")
	m.attack.release()
	m.free()
	_clear_players()


## Joueur déconnecté pendant la saisie : elle s'arrête, sans erreur.
func _test_gone_victim() -> void:
	var p: Node3D = _player(2, Vector3(20, 0, -1.5))
	var m: Monster = _monster(Vector3(20, 0, 0))
	m._bind_player(p)
	m.change_state(Monster.ATTACK)
	m.set_physics_process(true)
	await _run(0.3)
	check(m.attack.active, "saisie de test")
	p.queue_free()
	await _run(1.0)
	check(not m.attack.active and m.state != Monster.ATTACK, "saisie sans victime : %s" % m.state)
	m.free()
	_clear_players()
