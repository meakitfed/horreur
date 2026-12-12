class_name PMMonsterViewer
extends Node3D
## Visionneuse de monstres procéduraux (F6) : un monstre à la fois au centre de la box, nouvelle
## graine en un clic, mutation, croisement, groupe de 3 pour voir les interactions, lampe, bruit.
## La graine de départ change à chaque lancement (la visionneuse n'est pas le monde du jeu) ;
## chaque monstre reste reproductible par sa graine affichée.

var world := PMViewerWorld.new()
var camera: PMViewerCamera
var ui: PMViewerUI
var monsters: Array[ProcMonster] = []
var history: Array[PMGenome] = []
var index: int = -1
var next_seed: int = 0
var sound_on: bool = true
var _ops: int = 0
var _refresh: float = 0.0
var _build_ms: float = 0.0


func _ready() -> void:
	add_child(PMViewerRoom.new())
	camera = PMViewerCamera.new()
	camera.name = &"Camera"
	add_child(camera)
	camera.current = true
	world.camera = camera
	var half: float = PMViewerRoom.SIZE * 0.5 - 0.4
	world.bounds = Rect2(-half, -half, half * 2.0, half * 2.0)
	world.ceiling_height = PMViewerRoom.HEIGHT
	ui = PMViewerUI.new()
	add_child(ui)
	ui.command.connect(run_command)
	ui.seed_entered.connect(func(s: int) -> void: show_genome(PMGenome.from_seed(s), true))
	next_seed = int(Time.get_unix_time_from_system()) % 100000
	run_command(&"next")


func _process(delta: float) -> void:
	world.clock += delta
	if not monsters.is_empty() and is_instance_valid(monsters[0]):
		var m: ProcMonster = monsters[0]
		var h: float = clampf(m.spec.bounds.get_center().y, 0.4, 2.2)
		if m.on_ceiling:
			h = PMViewerRoom.HEIGHT - 0.6
		camera.target = Vector3(m.global_position.x * 0.6, h, m.global_position.z * 0.6)
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.3
		ui.info.text = PMViewerUI.describe(monsters, _build_ms)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_RIGHT, KEY_SPACE, KEY_N:
			run_command(&"next")
		KEY_LEFT, KEY_P:
			run_command(&"prev")
		KEY_M:
			run_command(&"mutate")
		KEY_C:
			run_command(&"cross")
		KEY_G:
			run_command(&"group")
		KEY_F:
			run_command(&"lamp")
		KEY_B:
			run_command(&"noise")
		KEY_A:
			run_command(&"attack")
		KEY_S:
			run_command(&"sound")


func run_command(cmd: StringName) -> void:
	match cmd:
		&"next":
			if index < history.size() - 1:
				index += 1
				_spawn([history[index]])
			else:
				next_seed += 1
				show_genome(PMGenome.from_seed(next_seed), true)
		&"prev":
			if index > 0:
				index -= 1
				_spawn([history[index]])
		&"mutate":
			if index >= 0:
				_ops += 1
				show_genome(PMMutation.mutate(history[index], _ops, 0.45), true)
				ui.flash("MUTATION")
		&"cross":
			if index >= 0:
				_ops += 1
				var other: PMGenome = history[index - 1] if index > 0 else PMGenome.from_seed(next_seed + 7919)
				show_genome(PMMutation.crossover(history[index], other, _ops), true)
				ui.flash("HYBRIDE")
		&"group":
			if index >= 0:
				var group: Array[PMGenome] = [history[index]]
				for k: int in 2:
					next_seed += 1
					group.append(PMGenome.from_seed(next_seed))
				_spawn(group)
				ui.flash("GROUPE")
		&"lamp":
			camera.toggle_flashlight()
		&"noise":
			world.make_noise(world.player_ground())
			ui.flash("BRUIT !")
			camera.add_shake(0.2)
		&"attack":
			for m: ProcMonster in monsters:
				m.look_at_point(world.player_eye(), 1.0)
				m.play_action(&"attack")
		&"sound":
			sound_on = not sound_on
			for m: ProcMonster in monsters:
				m.audio.set_muted(not sound_on)


## Ajoute le génome à l'historique (après la position courante) et l'affiche.
func show_genome(g: PMGenome, record: bool) -> void:
	if record:
		history.resize(index + 1)
		history.append(g)
		index = history.size() - 1
	ui.seed_edit.text = str(g.seed_id)
	_spawn([g])


func _spawn(genomes: Array[PMGenome]) -> void:
	for m: ProcMonster in monsters:
		if is_instance_valid(m):
			m.queue_free()
	monsters.clear()
	world.monsters.clear()
	var t0: int = Time.get_ticks_usec()
	var leader: ProcMonster = null
	for i: int in genomes.size():
		var pos := Vector3.ZERO
		if genomes.size() > 1:
			var a: float = TAU * float(i) / float(genomes.size()) + 0.5
			pos = Vector3(cos(a), 0.0, sin(a)) * 2.6
		leader = _add_monster(genomes[i], pos, {})
	# Essaim : le monstre vient en nuée de petits cousins (micro-mutations, même voix).
	if genomes.size() == 1 and leader.phen.has_fx(&"swarm"):
		var count: int = int(leader.phen.fx(&"swarm"))
		for k: int in count:
			var cousin: PMGenome = PMMutation.mutate(genomes[0], 1000 + k, 0.08)
			cousin.genes = _keep_body_plan(genomes[0], cousin)
			var a2: float = TAU * float(k) / float(count)
			var clone: ProcMonster = _add_monster(cousin, Vector3(cos(a2), 0.0, sin(a2)) * 1.6, {})
			clone.audio.bank_source = leader.audio
	_build_ms = float(Time.get_ticks_usec() - t0) / 1000.0 / float(maxi(monsters.size(), 1))
	if not monsters.is_empty():
		ui.seed_edit.text = str(monsters[0].genome.seed_id)


func _add_monster(g: PMGenome, pos: Vector3, bank: Dictionary) -> ProcMonster:
	var m := ProcMonster.new()
	add_child(m)
	m.position = pos
	world.monsters.append(m)
	m.setup(g, world, bank)
	m.rotation.y = atan2(-pos.x, 6.0 - pos.z)  # tourné vers la caméra
	m.audio.set_muted(not sound_on)
	m.footstep.connect(_on_footstep)
	monsters.append(m)
	return m


func _keep_body_plan(source: PMGenome, cousin: PMGenome) -> PackedFloat32Array:
	var genes: PackedFloat32Array = cousin.genes
	for gene: StringName in [&"plan", &"head_count", &"skin_type", &"scale"]:
		genes[PMGeneTable.index_of(gene)] = source.get_gene(gene)
	return genes


func _on_footstep(world_pos: Vector3, weight: float) -> void:
	var d: float = world_pos.distance_to(camera.global_position)
	if weight > 0.7:
		camera.add_shake((weight - 0.7) * 0.5 / maxf(d * 0.3, 1.0))
