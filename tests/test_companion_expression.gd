extends "res://tests/companion_body_case.gd"
## Expression du chien (PRE-1, PRE-3, DAN-3) : attitudes et gestes fondus, regard borné, queue et oreilles,
## voix et bruit entendu par les monstres.


## Faux monstre : note les bruits entendus.
class Ear extends Node3D:
	var heard: int = 0
	func alert_to(_at: Vector3, _loudness: float) -> void:
		heard += 1
	func apply_hit(_hit: MonsterHit) -> bool:
		return false


func run(tree: SceneTree) -> void:
	_open(tree)
	await _add_navmesh()
	await _check_poses()
	await _check_look()
	await _check_mood()
	await _check_voice()
	await _close()


# --- Animations

func _check_poses() -> void:
	_body.teleport(Vector3(0, 0, -2), 0.0)
	await physics_frames(_tree, 90)
	var worst: float = 0.0
	var where: String = ""
	for id: StringName in [&"sit", &"lie", &"sleep", &"", &"belly", &"growl", &"fear", &"rest", &"alert"]:
		_body.pose(id)
		var jump: float = await _worst_jump(100)
		if jump > worst:
			worst = jump
			where = "vers %s" % id
		check(_body.animator.current() == (id if id != &"" else &"idle"), "attitude %s non tenue" % id)
	# Geste par-dessus l'assis, puis retour.
	_body.pose(&"sit")
	await physics_frames(_tree, 60)
	for g: StringName in [&"paw", &"scratch", &"shake", &"hit", &"attack", &"die"]:
		var length: float = _body.play(g)
		check(length > 0.3 and _body.animator.current() == g, "geste %s non joué" % g)
		var jump: float = await _worst_jump(int(length / DT) + 10)
		if jump > worst:
			worst = jump
			where = "geste %s" % g
		check(_body.animator.current() == &"sit", "après %s : %s au lieu d'assis" % [g, _body.animator.current()])
	check(worst < 24.0, "saut d'animation de %.0f° en une image (%s)" % [worst, where])
	check(_body.play(&"yawn") > 1.0 and _body.modifier.get_micro() == &"yawn", "bâillement non joué")
	# Couché, il se relève avant de partir.
	_body.pose(&"lie")
	await physics_frames(_tree, 150)
	var from: Vector3 = _dog.global_position
	_body.go_to(Vector3(0, 0, -7), &"walk", 0.4)
	await physics_frames(_tree, 30)
	check(_dog.global_position.distance_to(from) < 0.02, "il part avant d'être relevé")
	check(await _arrive(1000), "couché puis go_to : pas arrivé")
	check(_body.animator.get_pose() == &"", "l'attitude au sol devait être abandonnée")
	_body.limping = true
	_body.go_to(Vector3(0, 0, -3), &"run", 0.4)
	await physics_frames(_tree, 120)
	check(_body.animator.current() == &"limp" and _body.speed() <= _body.tuning.limp_speed + 0.05, "il ne boite pas")
	_body.limping = false
	_body.halt()


## Plus grande rotation (degrés) d'un os en une image, pendant frames images.
func _worst_jump(frames: int) -> float:
	var sk: Skeleton3D = _body.skeleton
	var last: Array[Quaternion] = []
	for b: int in sk.get_bone_count():
		last.append(sk.get_bone_pose_rotation(b))
	var worst: float = 0.0
	for i: int in frames:
		await _tree.process_frame
		for b: int in last.size():
			var q: Quaternion = sk.get_bone_pose_rotation(b)
			worst = maxf(worst, rad_to_deg(q.angle_to(last[b])))
			last[b] = q
	return worst


# --- Regard, queue

func _check_look() -> void:
	_body.teleport(Vector3(0, 0, -2), 0.0)
	_body.pose(&"")
	await physics_frames(_tree, 90)
	var m: CompanionPoseModifier = _body.modifier
	var t: CompanionTuning = _body.tuning
	var top: Array[float] = [0.0, INF, -INF]
	var cases: Array[Array] = [[Vector3(-3, 0.6, -5), 45.0], [Vector3(3, 0.6, -5), -45.0], [Vector3(-3, 0.6, 1), t.look_yaw_max],
			[Vector3(0.3, 0.6, 3), -t.look_yaw_max], [Vector3(0, 8, -3), NAN], [Vector3(0, 0, -2.6), NAN]]
	for c: Array in cases:
		_body.look_at_point(c[0] as Vector3, 1.0)
		for i: int in 90:
			await _tree.process_frame
			top = [maxf(top[0], absf(m.head_yaw)), minf(top[1], m.head_pitch), maxf(top[2], m.head_pitch)]
		var want: float = c[1]
		# Derrière lui, les deux côtés se valent.
		var got: float = m.head_yaw if absf(want) < t.look_yaw_max else absf(m.head_yaw) * signf(want)
		check(is_nan(want) or absf(got - want) < 9.0, "regard vers %s : %.0f° au lieu de %.0f°" % [c[0], m.head_yaw, want])
	check(top[0] < t.look_yaw_max + 8.0, "la tête tourne trop : %.0f°" % top[0])
	check(top[1] > t.look_pitch_min - 8.0 and top[2] < t.look_pitch_max + 8.0, "tangage hors limites : %.0f° à %.0f°" % [top[1], top[2]])
	check(top[2] > 25.0 and top[1] < -10.0, "il ne lève ni ne baisse la tête : %.0f° à %.0f°" % [top[1], top[2]])
	_body.look_clear()
	await physics_frames(_tree, 120)
	check(absf(m.head_yaw) < 12.0, "regard non relâché : %.0f°" % m.head_yaw)


func _check_mood() -> void:
	var m: CompanionPoseModifier = _body.modifier
	var range_of: Dictionary[StringName, float] = {}
	var lift: Dictionary[StringName, float] = {}
	for mood: StringName in _body.tuning.tail_moods:
		_body.set_mood(mood, 0.5, 0.2)
		await physics_frames(_tree, 100)
		var lo: float = INF
		var hi: float = -INF
		for i: int in 80:
			await _tree.process_frame
			lo = minf(lo, m.tail_swing)
			hi = maxf(hi, m.tail_swing)
		range_of[mood] = hi - lo
		lift[mood] = m.tail_lift
	check(range_of[&"wag"] > 30.0 and range_of[&"wag_fast"] > range_of[&"wag"], "la queue ne remue pas : %s" % range_of)
	check(range_of[&"still"] < 2.0 and range_of[&"tucked"] < 2.0, "queue immobile qui remue")
	check(lift[&"high"] > 25.0 and lift[&"tucked"] < -40.0 and lift[&"low"] < 0.0, "port de queue : %s" % lift)
	# Les os bougent dans le bon sens : bout de queue, oreilles, gueule (PRE-1).
	_body.set_mood(&"tucked", -1.0, 0.0)
	await physics_frames(_tree, 100)
	var low: Array[Vector3] = await _tips()
	_body.set_mood(&"high", 1.0, 0.0)
	await physics_frames(_tree, 100)
	var high: Array[Vector3] = await _tips()
	check(high[0].y > low[0].y + 0.2, "queue haute à %.2f m, rentrée à %.2f m" % [high[0].y, low[0].y])
	check(low[1].z > high[1].z + 0.02, "oreilles couchées : elles devaient aller en arrière")
	_body.voice.speak(&"yelp")
	await physics_frames(_tree, 10)
	var open: Array[Vector3] = await _tips()
	check(open[2].y < high[2].y - 0.01, "la gueule ne s'ouvre pas vers le bas")
	_body.set_mood(&"low", 0.0, 0.0)


## Bouts de la queue, de l'oreille gauche et de la mâchoire (par rapport à la tête pour les deux derniers),
## une fois le modificateur appliqué.
func _tips() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var sk: Skeleton3D = _body.skeleton
	var read: Callable = func() -> void:
		var head: Transform3D = sk.get_bone_global_pose(sk.find_bone(&"tete"))
		out.append(sk.get_bone_global_pose(sk.find_bone(&"queue4")) * Vector3(0, 0.1, 0))
		out.append(sk.get_bone_global_pose(sk.find_bone(&"oreille.L")) * Vector3(0, 0.1, 0) - head.origin)
		out.append((head.affine_inverse() * sk.get_bone_global_pose(sk.find_bone(&"machoire")) * Vector3(0, 0.1, 0)).rotated(Vector3.RIGHT, -PI / 2.0))
	_body.modifier.modification_processed.connect(read, CONNECT_ONE_SHOT)
	while out.is_empty():
		await _tree.process_frame
	return out


# --- Voix (DAN-3)

func _check_voice() -> void:
	var ear := Ear.new()
	ear.add_to_group(MonsterHit.GROUP)
	_world.add_child(ear)
	ear.global_position = _dog.global_position + Vector3(15, 0, 0)
	var said: Array[StringName] = []
	var gestures: Array[StringName] = []
	_body.spoke.connect(func(id: StringName, _n: float) -> void: said.append(id))
	_body.gestured.connect(func(id: StringName) -> void: gestures.append(id))
	_body.speak(&"bark")
	check(_body.animator.current() == &"bark", "debout, aboyer doit montrer l'aboiement")
	check(ear.heard == 1, "aboiement non entendu par le monstre")
	_body.speak(&"bark", 0.0)
	check(ear.heard == 1 and said.size() == 1, "redemandé aussitôt : un seul bruit")
	await physics_frames(_tree, 140)
	_body.speak(&"whine")
	check(ear.heard == 1, "gémissement entendu à 15 m")
	_body.speak(&"bark", 3.0)
	check(ear.heard == 1, "rayon imposé ignoré")
	check(gestures.is_empty(), "les gestes de la voix sont refaits par speak(), pas envoyés en double")
	await physics_frames(_tree, 140)
	# Assis : la gueule seule.
	_body.pose(&"sit")
	await physics_frames(_tree, 90)
	_body.speak(&"bark")
	var open: float = 0.0
	for i: int in 30:
		await _tree.process_frame
		open = maxf(open, _body.modifier.mouth)
	check(_body.animator.current() == &"sit" and open > 0.8, "assis : il devait aboyer sans se lever (gueule %.1f)" % open)
	# Grognement tenu : plusieurs prises, tant qu'on le redemande.
	var takes: Dictionary[AudioStream, bool] = {}
	for i: int in 300:
		if i % 30 == 0:
			_body.speak(&"growl", 0.0)
		await _tree.process_frame
		check(_body.voice.speaking() == &"growl", "grognement coupé") if i % 60 == 59 else null
		for n: Node in _body.voice.get_children():
			var p: AudioStreamPlayer3D = n as AudioStreamPlayer3D
			check(p.bus == &"SFX" or p.bus == &"Master", "bus %s" % p.bus) if i == 0 else null
			if _body.tuning.sounds[&"growl"].streams.has(p.stream):
				takes[p.stream] = true
	check(takes.size() >= 2, "grognement : une seule prise répétée")
	await physics_frames(_tree, 230)
	check(_body.voice.speaking() == &"", "le grognement devait finir seul")
	_body.pose(&"")
	# Halètement après un galop.
	_body.exertion = 0.8
	await physics_frames(_tree, 20)
	check(_body.voice.speaking() == &"pant" and _body.modifier.mouth > 0.2, "essoufflé, il doit haleter")
	_body.exertion = 0.0
	await physics_frames(_tree, 270)
	check(_body.voice.speaking() == &"", "il halète encore reposé")
	ear.free()
