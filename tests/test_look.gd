extends TestCase
## Regard des personnages (player/character/look/) : direction finale de la tête et des yeux contre
## le regard demandé, limites, passage par 180°, vitesses, indépendance au nombre d'images par
## seconde, réseau (compactage, interpolation), distant cohérent avec le local, yeux, attention,
## parole, aperçu du menu. Les mesures sont prises sur la pose finale (os attachés à la tête).

const PLAYER := preload("res://player/player.tscn")
const DT := 1.0 / 120.0


func run(tree: SceneTree) -> void:
	_check_motor_limits()
	_check_wrap()
	_check_lead_and_turn()
	_check_extremes()
	_check_framerate()
	_check_stream()
	_check_attention_angles()
	await _check_models(tree)
	await _check_players(tree)
	await _check_picker(tree)


func _motor(yaw: float = 0.0) -> LookMotor:
	var m := LookMotor.new(CharacterLook.PROFILE)
	m.reset(yaw, 0.0)
	return m


func _sum(states: Array[Vector2]) -> float:
	var s: float = 0.0
	for v: Vector2 in states:
		s += v.x
	return s


func _within_limits(m: LookMotor) -> bool:
	for i: int in m.yaw.size():
		var b: LookBone = m.profile.bones[i]
		if absf(m.yaw[i].x) > deg_to_rad(b.yaw_max) + 0.001 or m.pitch[i].x > deg_to_rad(b.up_max) + 0.001 \
				or m.pitch[i].x < -deg_to_rad(b.down_max) - 0.001:
			return false
	return true


func _check_motor_limits() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var m: LookMotor = _motor()
	var ok: bool = true
	var worst_bone: float = 0.0
	var worst_body: float = 0.0
	var yaw: float = 0.0
	var pitch: float = 0.0
	for f: int in 6000:
		if f % 40 == 0:
			yaw = rng.randf_range(-20.0, 20.0)
			pitch = deg_to_rad(rng.randf_range(-88.0, 88.0))
		var before: PackedFloat64Array = []
		for i: int in m.yaw.size():
			before.append(m.yaw[i].x)
		var body: float = m.body.x
		m.step(DT, yaw, pitch, 2.0 if f % 900 > 600 else 0.0, (f / 500) % 4)
		ok = ok and _within_limits(m)
		worst_body = maxf(worst_body, absf(m.body.x - body) / DT)
		# Vitesse dans le monde : l'os tourne avec le corps.
		for i: int in m.yaw.size():
			worst_bone = maxf(worst_bone, absf(m.yaw[i].x - before[i]) / DT)
	print("  vitesses extrêmes (°/s) : corps %.0f, os %.0f" % [rad_to_deg(worst_body), rad_to_deg(worst_bone)])
	check(ok, "limites anatomiques dépassées")
	check(rad_to_deg(worst_body) < 1000.0, "corps : %.0f °/s" % rad_to_deg(worst_body))
	check(rad_to_deg(worst_bone) < 1500.0, "os : %.0f °/s" % rad_to_deg(worst_bone))


## De 170° à -170° : 20° par le plus court, jamais un tour complet.
func _check_wrap() -> void:
	var m: LookMotor = _motor(deg_to_rad(170.0))
	var worst: float = 0.0
	for f: int in 240:
		var before: float = m.body.x + _sum(m.yaw)
		m.step(DT, deg_to_rad(-170.0), 0.0, 0.0, 0)
		worst = maxf(worst, absf(m.body.x + _sum(m.yaw) - before) / DT)
	check(absf(rad_to_deg(m.gaze_yaw) - 190.0) < 0.01, "passage par 180° : regard déroulé à %.1f°" % rad_to_deg(m.gaze_yaw))
	check(absf(rad_to_deg(m.body.x + _sum(m.yaw)) - 190.0) < 0.5 and rad_to_deg(worst) < 300.0, "passage par 180° : tête à %.1f°, %.0f °/s" % [rad_to_deg(m.body.x + _sum(m.yaw)), rad_to_deg(worst)])
	# Un tour et demi vers la gauche : le corps suit vers la gauche.
	m = _motor()
	var back: float = 0.0
	for f: int in 360:
		var body: float = m.body.x
		m.step(DT, wrapf(minf(f / 180.0, 1.0) * 3.0 * PI, -PI, PI), 0.0, 0.0, 0)
		back = maxf(back, body - m.body.x)
	check(back < 0.001, "le corps repart en arrière pendant un tour (%.3f)" % back)


func _check_lead_and_turn() -> void:
	# 40° : sous le seuil, les pieds ne bougent pas ; la tête part avant le buste.
	var m: LookMotor = _motor()
	for f: int in 12:
		m.step(DT, deg_to_rad(40.0), 0.0, 0.0, 0)
	var tip: int = m.yaw.size() - 1
	var chest: float = _sum(m.yaw) - m.yaw[tip].x - m.yaw[tip - 1].x
	check(_sum(m.yaw) > chest * 2.0, "la tête (%.1f°) ne part pas avant le buste (%.1f°)" % [rad_to_deg(_sum(m.yaw)), rad_to_deg(chest)])
	for f: int in 108:
		m.step(DT, deg_to_rad(40.0), 0.0, 0.0, 0)
	check(absf(m.body.x) < 0.001 and not m.turning, "les pieds bougent sous le seuil")
	check(absf(rad_to_deg(_sum(m.yaw)) - 40.0) < 0.5, "tête à %.1f° au lieu de 40°" % rad_to_deg(_sum(m.yaw)))
	# 90° : le corps rejoint le regard, la tête ne quitte pas sa cible pendant qu'il tourne.
	var turned: bool = false
	var drift: float = 0.0
	for f: int in 240:
		m.step(DT, deg_to_rad(90.0), 0.0, 0.0, 0)
		turned = turned or m.turning
		if f > 50:
			drift = maxf(drift, absf(90.0 - rad_to_deg(m.body.x + _sum(m.yaw))))
	check(turned and not m.turning and absf(m.offset()) < deg_to_rad(2.0), "le corps n'a pas suivi (reste %.1f°)" % rad_to_deg(m.offset()))
	check(drift < 8.0, "la tête quitte le regard pendant la rotation du corps (%.1f°)" % drift)
	# En marche : le corps suit sans seuil.
	for f: int in 120:
		m.step(DT, deg_to_rad(110.0), 0.0, 2.0, 0)
	check(absf(m.offset()) < 0.02, "en marche, le corps ne suit pas (%.1f°)" % rad_to_deg(m.offset()))


## Tout en haut, tout en bas, debout, accroupi ou en l'air : les os et les yeux couvrent le regard.
func _check_extremes() -> void:
	var p: LookProfile = CharacterLook.PROFILE
	for state: int in 4:
		for side: float in [1.0, -1.0]:
			var m: LookMotor = _motor()
			for f: int in 240:
				m.step(DT, 0.0, deg_to_rad(88.0) * side, 0.0, state)
			var rest: float = 88.0 - absf(rad_to_deg(_sum(m.pitch)))
			check(rest < (p.eye_up_max if side > 0.0 else p.eye_down_max), "état %d : il manque %.1f° aux yeux" % [state, rest])


func _check_framerate() -> void:
	var a: LookMotor = _motor()
	var b: LookMotor = _motor()
	var ea := LookEyeMotor.new(CharacterLook.PROFILE, 3)
	var eb := LookEyeMotor.new(CharacterLook.PROFILE, 3)
	var worst: float = 0.0
	var eyes: float = 0.0
	for f: int in 300:
		var from: Vector2 = _path((f) / 30.0)
		var to: Vector2 = _path((f + 1) / 30.0)
		for k: int in 4:
			var g: Vector2 = from.lerp(to, (k + 1) / 4.0)
			a.step(1.0 / 120.0, g.x, g.y, 0.0, 0)
			ea.step(1.0 / 120.0, 0.0)
		b.step(1.0 / 30.0, to.x, to.y, 0.0, 0)
		eb.step(1.0 / 30.0, 0.0)
		worst = maxf(worst, absf(a.body.x - b.body.x))
		for i: int in a.yaw.size():
			worst = maxf(worst, maxf(absf(a.yaw[i].x - b.yaw[i].x), absf(a.pitch[i].x - b.pitch[i].x)))
		eyes = maxf(eyes, maxf(ea.shift.distance_to(eb.shift), absf(ea.blink - eb.blink)))
	check(rad_to_deg(worst) < 0.5, "30 et 120 images/s diffèrent de %.2f°" % rad_to_deg(worst))
	check(eyes < 0.01, "yeux : 30 et 120 images/s diffèrent (%.3f)" % eyes)


func _path(t: float) -> Vector2:
	return Vector2(sin(t * 0.9) * 2.5 + t * 0.6, sin(t * 1.7) * 1.2)


func _check_stream() -> void:
	var worst: float = 0.0
	for i: int in 2000:
		var y: float = -PI + TAU * i / 2000.0
		var p: float = deg_to_rad(-88.0 + 176.0 * i / 2000.0)
		var packed: int = LookStream.pack(y, p)
		check(packed >= -0x80000000 and packed <= 0x7FFFFFFF, "regard hors de 32 bits")
		var l: Vector2 = LookStream.unpack(packed)
		worst = maxf(worst, maxf(absf(angle_difference(l.x, y)), absf(l.y - p)))
	check(rad_to_deg(worst) < 0.01, "compactage : erreur de %.4f°" % rad_to_deg(worst))
	# Rotation continue à 90°/s, 20 envois par seconde, arrivées irrégulières, un paquet sur 10 perdu.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var s := LookStream.new(20.0)
	var arrivals: Array[Vector2] = []
	for i: int in 200:
		if i % 10 != 7:
			arrivals.append(Vector2(i / 20.0 + rng.randf() * 0.02, deg_to_rad(90.0) * i / 20.0))
	var top: float = 0.0
	var low: float = 1000.0
	var lag: float = 0.0
	var stuck: int = 0
	for f: int in 1150:
		var t: float = f * DT
		while not arrivals.is_empty() and arrivals[0].x <= t:
			s.push(wrapf(arrivals[0].y, -PI, PI), 0.0)
			arrivals.remove_at(0)
		var before: float = s.yaw
		s.sample(DT)
		if f > 60:
			var v: float = rad_to_deg(s.yaw - before) / DT
			top = maxf(top, v)
			low = minf(low, v)
			stuck += 1 if v < 1.0 else 0
			lag = maxf(lag, absf(90.0 * t - rad_to_deg(s.yaw)))
	print("  flux réseau : %.0f à %.0f °/s pour 90, retard max %.1f°" % [low, top, lag])
	check(stuck < 35 and top < 200.0, "regard distant saccadé (%.0f à %.0f °/s, %d images figées)" % [low, top, stuck])
	check(lag < 15.0, "regard distant en retard de %.1f°" % lag)


func _check_attention_angles() -> void:
	var a: Vector2 = LookAttention.angles(Vector3.ZERO, Basis.IDENTITY, Vector3(-1.0, 1.0, -10.0))
	check(a.x > 0.0 and a.y > 0.0 and a.length() < 0.2, "angles d'attention faux (%s)" % a)
	check(LookAttention.angles(Vector3.ZERO, Basis.IDENTITY, Vector3(0.0, 0.0, 5.0)).length() > PI, "point derrière accepté")


## Chaque modèle, dans chaque posture : tête proche du regard, yeux exactement dessus.
func _check_models(tree: SceneTree) -> void:
	var gazes: Array[Vector2] = [Vector2(0, 0), Vector2(45, 0), Vector2(-45, 20), Vector2(0, 88), Vector2(0, -88), Vector2(30, -60)]
	var clips: Array[StringName] = [&"idle", &"walk", &"run", &"crouch_idle", &"fall", &"wave", &"strike"]
	for c: int in CharacterRoster.count():
		var who: String = CharacterRoster.get_def(c)["id"]
		var root := Node3D.new()
		tree.root.add_child(root)
		var m: CharacterModel = CharacterModel.create(c)
		root.add_child(m)
		var look: CharacterLook = CharacterLook.attach(m, null, true, c)
		look.motor.body_locked = true
		check(look.eyes != null and look.eyes.get_child_count() == 2, "%s : yeux non créés" % who)
		if look.eyes != null:
			for ball: Node3D in look.eyes.get_children():
				check(absf(absf(ball.position.x) - 0.042) < 0.01, "%s : œil mal placé (%s)" % [who, ball.position])
		var probe := BoneAttachment3D.new()
		probe.bone_name = "Head"
		m.skeleton.add_child(probe)
		var worst_head: float = 0.0
		var worst_eyes: float = 0.0
		var jump: float = 0.0
		for clip: StringName in clips:
			m.anim_player.play(CharacterModel.anim(clip))
			for g: Vector2 in gazes:
				var last := Vector3.ZERO
				for f: int in 90:
					look.aim(DT, deg_to_rad(g.x), deg_to_rad(g.y))
					await tree.process_frame
					var dir: Vector3 = probe.global_basis * LookModifier.bind_pose(m.skeleton, "Head").basis.inverse() * Vector3.BACK
					if f > 0:
						jump = maxf(jump, last.angle_to(dir) / DT)
					last = dir
				var want: Vector3 = m.skeleton.global_basis * LookModifier.aim(deg_to_rad(g.x), deg_to_rad(g.y)) * Vector3.BACK
				worst_head = maxf(worst_head, last.angle_to(want))
				worst_eyes = maxf(worst_eyes, look.eye_direction().angle_to(want))
				check(last.angle_to(look.head_direction()) < 0.01, "%s : pose de tête non appliquée" % who)
		print("  %s : écart tête %.1f°, yeux %.1f°, vitesse max %.0f °/s" % [who, rad_to_deg(worst_head), rad_to_deg(worst_eyes), rad_to_deg(jump)])
		check(rad_to_deg(worst_head) < 15.0, "%s : tête à %.1f° du regard" % [who, rad_to_deg(worst_head)])
		check(rad_to_deg(worst_eyes) < 3.0, "%s : yeux à %.1f° du regard" % [who, rad_to_deg(worst_eyes)])
		check(rad_to_deg(jump) < 1500.0, "%s : tête à %.0f °/s" % [who, rad_to_deg(jump)])
		root.queue_free()
		await tree.process_frame


## Distant piloté par l'état réseau contre local : même direction de tête, corps découplé.
func _check_players(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(40.0, 1.0, 40.0)
	cs.shape = shape
	floor_body.add_child(cs)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var local: CharacterBody3D = PLAYER.instantiate()
	local.name = "1"
	local.set_multiplayer_authority(1)
	root.add_child(local)
	var remote: CharacterBody3D = PLAYER.instantiate()
	remote.name = "2"
	remote.set_multiplayer_authority(2)
	remote.position = Vector3(5.0, 0.0, 0.0)
	root.add_child(remote)
	await physics_frames(tree, 5)
	var ll: CharacterLook = (local.get_node("Avatar") as PlayerAvatar).look
	var rl: CharacterLook = (remote.get_node("Avatar") as PlayerAvatar).look
	check(ll.eyes == null and rl.eyes != null, "yeux : absents du distant ou créés pour l'ombre du local")
	# Le local tourne de 170° à -150° en baissant les yeux ; le distant reçoit 20 états par seconde.
	for f: int in 480:
		var t: float = clampf((f - 60) / 90.0, 0.0, 1.0)
		var yaw: float = wrapf(deg_to_rad(170.0 + 40.0 * t), -PI, PI)
		var pitch: float = deg_to_rad(-30.0 * t)
		local.rotation.y = yaw
		local.set(&"_pitch", pitch)
		if f % 6 == 0:
			remote.call(&"_rpc_pose", Vector3(5.0, 0.0, 0.0), LookStream.pack(yaw, pitch), 1.75, true, 0)
		await tree.physics_frame
		if f == 200:
			check(rad_to_deg(rl.body_yaw_offset) > 25.0, "corps non découplé du regard (%.1f°)" % rad_to_deg(rl.body_yaw_offset))
	var gap: float = rad_to_deg(ll.head_direction().angle_to(rl.head_direction()))
	check(gap < 4.0, "tête du distant à %.1f° de celle du local" % gap)
	var want: Vector3 = Basis(Vector3.UP, local.rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(-30.0)) * Vector3.FORWARD
	var off: float = rad_to_deg(rl.eye_direction().angle_to(want))
	check(off < 11.0, "yeux du distant à %.1f° du vrai regard" % off)
	check(rad_to_deg(rl.head_direction().angle_to(want)) < 8.0, "tête du distant à %.1f° du vrai regard" % rad_to_deg(rl.head_direction().angle_to(want)))
	# Ordre des modificateurs : le regard avant les bras.
	var sk: Skeleton3D = (remote.get_node("Avatar") as PlayerAvatar).model.skeleton
	var after: bool = false
	for n: Node in sk.get_children():
		if n == rl.modifier:
			after = true
		elif n is SkeletonModifier3D:
			var script: Script = n.get_script() as Script
			var loco: bool = script != null and script.resource_path.contains("/locomotion/")
			check(after != loco, "ordre des modificateurs : %s %s le regard" % [n.name, "après" if after else "avant"])
	await _check_glance(tree, local, remote, rl)
	# Parole : la tête bouge à peine, les yeux restent sur le regard.
	var voice: VoicePlayback = VoicePlayback.attach(remote)
	var nod: float = 0.0
	for f: int in 60:
		voice.level = 1.0
		await tree.physics_frame
		nod = maxf(nod, rad_to_deg(absf(rl.modifier.nod)))
	check(nod > 0.5 and nod < 3.0, "hochement de parole : %.1f°" % nod)
	root.queue_free()
	await tree.process_frame


## Un coéquipier près du centre du regard : les yeux s'y posent, la tête ne bouge pas.
func _check_glance(tree: SceneTree, local: Node3D, remote: Node3D, rl: CharacterLook) -> void:
	var eye: Vector3 = (remote.get_node("Head") as Node3D).global_position
	var dir: Vector3 = (local.get_node("Head") as Node3D).global_position - eye
	var yaw: float = atan2(-dir.x, -dir.z) + deg_to_rad(6.0)
	var most: float = 0.0
	var head: float = 0.0
	for f: int in 720:
		if f % 6 == 0:
			remote.call(&"_rpc_pose", Vector3(5.0, 0.0, 0.0), LookStream.pack(yaw, 0.0), 1.75, true, 0)
		await tree.physics_frame
		if f > 240:
			var want: Vector3 = Basis(Vector3.UP, yaw) * Vector3.FORWARD
			most = maxf(most, rad_to_deg(rl.eye_direction().angle_to(want)))
			head = maxf(head, rad_to_deg(rl.head_direction().angle_to(want)))
	check(most > 4.0, "les yeux ne se posent jamais sur le coéquipier (%.1f°)" % most)
	check(most < CharacterLook.PROFILE.glance_max + 2.0, "coup d'œil trop loin du regard (%.1f°)" % most)
	check(head < 8.0, "la tête quitte le regard pendant un coup d'œil (%.1f°)" % head)


func _check_picker(tree: SceneTree) -> void:
	var picker := CharacterPicker.new()
	tree.root.add_child(picker)
	var table: Node3D = picker.get(&"_turntable")
	var look: CharacterLook = picker.get(&"_look")
	check(look != null and look.eyes != null, "aperçu du menu sans regard")
	table.rotation.y = PI - 0.6
	for f: int in 60:
		await tree.process_frame
	var to_cam: Vector3 = Vector3(0.0, 0.0, 1.0)
	check(look.head_direction().dot(to_cam) > 0.97, "l'aperçu ne regarde pas la caméra (%s)" % look.head_direction())
	picker.queue_free()
	await tree.process_frame
