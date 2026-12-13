extends TestCase
## Monstres procéduraux : instanciation, animation (pieds au sol en marchant, pas de NaN), voix,
## comportements de groupe ; mesures de temps.

const SEEDS: int = 40


func run(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var world := PMWorld.new()
	var build_total: float = 0.0
	var pose_us: int = 0
	var poses: int = 0
	for s: int in SEEDS:
		var m := ProcMonster.new()
		root.add_child(m)
		m.setup(PMGenome.from_seed(500 + s), null)
		build_total += m.build_ms
		m.audio.set_muted(true)
		# Marche en ligne droite : la racine avance, les pieds se plantent.
		for f: int in 50:
			m.velocity = Vector3(0.0, 0.0, m.phen.speed)
			m.global_position += m.velocity / 60.0
			m.animator.velocity = m.velocity
			m.animator._process(1.0 / 60.0)
			var t0: int = Time.get_ticks_usec()
			m.animator.pose_now()
			pose_us += Time.get_ticks_usec() - t0
			poses += 1
		_check_pose(s, m)
		m.queue_free()
	await tree.process_frame
	print("  construction moyenne : %.1f ms, pose : %.3f ms par image" % [build_total / float(SEEDS), float(pose_us) / float(poses) / 1000.0])
	await _voice()
	await _group(tree, root, world)
	root.queue_free()


func _check_pose(s: int, m: ProcMonster) -> void:
	var tag: String = "graine %d (%s)" % [500 + s, m.phen.plan_name()]
	var sk: Skeleton3D = m.skeleton
	for i: int in sk.get_bone_count():
		var pose: Transform3D = sk.get_bone_global_pose(i)
		if not (pose.origin.is_finite() and pose.basis.x.is_finite() and pose.basis.y.is_finite()):
			check(false, "%s : pose NaN (os %s)" % [tag, sk.get_bone_name(i)])
			return
	var inv: Transform3D = m.pivot.global_transform.affine_inverse()
	for k: int in m.animator.gait.walking.size():
		if m.animator.gait.stepping[k]:
			continue
		var limb: PMBodySpec.Limb = m.spec.limbs[m.animator.gait.walking[k]]
		var b: int = limb.bones[2]
		var tip: Vector3 = m.animator.deltas[b] * m.spec.tails_pos[b]
		check(absf(tip.y) < 0.06, "%s : pied planté hors sol (%.3f)" % [tag, tip.y])
		var planted: Vector3 = inv * m.animator.gait.planted[k]
		check(Vector2(planted.x, planted.z).distance_to(Vector2(tip.x, tip.z)) < limb.lengths[2] * 2.0 + 0.3,
				"%s : pied loin de son appui" % tag)
	check(m.animator.head_point().y > -0.05, "%s : tête sous le sol" % tag)


func _voice() -> void:
	var t0: int = Time.get_ticks_usec()
	for s: int in 5:
		var bank: Dictionary = PMVoiceBank.build(PMPhenotypeBuilder.build(PMGenome.from_seed(900 + s)))
		check(bank.has(&"breath") and bank.has(&"scream") and bank.has(&"step"), "banque de sons incomplète")
		var growls: Array = bank[&"growl"]
		var a: AudioStreamWAV = (growls[0] as PMVoiceVariant).stems[0]
		check(a.data.size() > 1000, "grognement vide")
	print("  banque de sons : %.0f ms par monstre (fil de travail)" % (float(Time.get_ticks_usec() - t0) / 5000.0))


## Trois monstres dans un monde : cerveaux, relations, lampe et bruit ne plantent pas.
func _group(tree: SceneTree, root: Node3D, world: PMWorld) -> void:
	var group: Array[ProcMonster] = []
	for s: int in [11, 12, 13, 14]:
		var m := ProcMonster.new()
		root.add_child(m)
		m.position = Vector3(float(s - 12) * 1.5, 0.0, 0.0)
		world.monsters.append(m)
		m.setup(PMGenome.from_seed(s), world)
		m.audio.set_muted(true)
		group.append(m)
	world.make_noise(Vector3(2.0, 0.0, 2.0))
	for f: int in 120:
		world.clock += 1.0 / 60.0
		await tree.process_frame
	group[0].play_action(&"attack")
	group[1].play_action(&"scream")
	for f: int in 60:
		world.clock += 1.0 / 60.0
		await tree.process_frame
	for m: ProcMonster in group:
		check(m.brain != null and not m.brain.state_name().is_empty(), "cerveau absent")
		check(m.global_position.is_finite(), "position NaN")
		check(world.bounds.grow(0.5).has_point(Vector2(m.global_position.x, m.global_position.z)), "monstre sorti de la zone")
	for m: ProcMonster in group:
		m.queue_free()
