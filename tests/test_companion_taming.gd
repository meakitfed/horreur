extends "res://tests/companion_brain_case.gd"
## Un joueur ordinaire qui reste avec un chien inconnu : il marche vers lui dès qu'il s'éloigne, sans
## nourriture ni caresse. Le chien ne doit pas passer son temps à fuir et doit finir par l'adopter (REL-7).

const WALK := 2.4
const LIMIT := 390.0


func run(tree: SceneTree) -> void:
	await _open_brain(tree)
	for rng_seed: int in [5, 23]:
		await _follow(rng_seed)
	_clear_players()
	_world.queue_free()
	await tree.process_frame


func _follow(rng_seed: int) -> void:
	_clear_players()
	await _new_dog(rng_seed)
	var p: Node3D = _player(1, Vector3(0, 0, 14))
	var stats := {&"near": 0, &"flee": 0, &"frames": 0, &"time": 0.0, &"going": false}
	var acts: Dictionary[StringName, int] = {}
	var times: Dictionary[StringName, float] = {}
	await _run(LIMIT, func() -> bool:
		stats.time += DT
		stats.frames += 1
		var to: Vector3 = dog.global_position - p.global_position
		to.y = 0.0
		# Il s'approche à 3 m, puis attend que le chien soit reparti à plus de 5 m.
		if to.length() > 5.0:
			stats.going = true
		elif to.length() < 3.0:
			stats.going = false
		if bool(stats.going):
			p.global_position += to.normalized() * WALK * DT
			p.look_at(p.global_position + to)
		stats.near += 1 if to.length() < 9.0 else 0
		var act: StringName = dog.activity()
		acts[act] = acts.get(act, 0) + 1
		stats.flee += 1 if [&"step_aside", &"shy", &"flee", &"greet_wary"].has(act) else 0
		var level: StringName = dog.mind.bonds.level(1).id
		if not times.has(level):
			times[level] = float(stats.time) / 60.0
		return dog.mind.masters.master == 1)
	var minutes: float = float(stats.time) / 60.0
	var near: float = float(stats.near) / float(stats.frames)
	var flee: float = float(stats.flee) / float(stats.frames)
	print("    graine %d : maître %s à %.1f min, paliers %s, près %.0f %%, s'écarte %.0f %%, peur %.2f, %s" % [rng_seed,
			dog.mind.masters.master, minutes, times, near * 100.0, flee * 100.0, dog.mind.needs.get_need(&"fear"), acts])
	check(dog.mind.masters.master == 1, "pas adopté en %.1f min en le suivant à pied" % minutes)
	check(near > 0.85, "il reste loin : près %.0f %% du temps" % (near * 100.0))
	check(flee < 0.25, "il passe %.0f %% du temps à s'écarter" % (flee * 100.0))
