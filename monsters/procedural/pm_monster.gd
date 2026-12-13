class_name ProcMonster
extends Node3D
## Monstre procédural complet, construit depuis un génome : squelette + maillage skinné unique,
## animation (PMAnimator), voix (PMAudio) et, si un PMWorld est fourni, comportement (PMBrain).
## Le nœud racine se déplace au sol (avant = +Z local) ; « Pivot » porte le corps (retourné au
## plafond pour un Plafonnier).

signal footstep(world_pos: Vector3, weight: float)
signal action_started(action: StringName)

var genome: PMGenome
var phen: PMPhenotype
var spec: PMBodySpec
var world: PMWorld

var pivot: Node3D
var skeleton: Skeleton3D
var body_mesh: MeshInstance3D
var animator: PMAnimator
var audio: PMAudio
var brain: PMBrain

var desired_velocity: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
## Accélération lissée du corps (m/s²), voir _integrate_velocity.
var _accel: Vector3 = Vector3.ZERO
var face_point: Vector3 = Vector3.ZERO
var has_face_point: bool = false
var frozen: bool = false
var excitement: float = 0.0
var light_exposure: float = 0.0
var carried_by: ProcMonster = null
var on_ceiling: bool = false
## Temps de construction (ms), pour les mesures de la visionneuse et des tests.
var build_ms: float = 0.0
## Part de ce temps passée sur le fil principal (assemblage des nœuds).
var main_thread_ms: float = 0.0
## Marionnette : la position est posée de l'extérieur (réseau), pas intégrée ici.
var puppet: bool = false

## Reflet des yeux (tapetum lissé, PMEyeGlow) ; eye_glow.energy = émission courante.
var eye_glow: PMEyeGlow


func setup(g: PMGenome, w: PMWorld = null, shared_bank: Dictionary = {}) -> void:
	setup_prebuilt(prebuild(g), w, shared_bank)


## Partie lourde et sans nœud de la construction (phénotype, corps, maillage) : peut tourner sur
## un fil de travail. Résultat à passer à setup_prebuilt() sur le fil principal.
static func prebuild(g: PMGenome) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var ph: PMPhenotype = PMPhenotypeBuilder.build(g)
	var sp: PMBodySpec = PMBodyPlanner.build(ph)
	var mesh: ArrayMesh = PMMeshBuilder.build(sp)
	return {&"genome": g, &"phen": ph, &"spec": sp, &"mesh": mesh,
			&"ms": float(Time.get_ticks_usec() - t0) / 1000.0}


## Assemble les nœuds depuis prebuild(). with_brain = false : marionnette pilotée de l'extérieur
## (réseau) ; le monde sert alors seulement au sol.
func setup_prebuilt(data: Dictionary, w: PMWorld = null, shared_bank: Dictionary = {}, with_brain: bool = true) -> void:
	var t0: int = Time.get_ticks_usec()
	genome = data[&"genome"]
	world = w
	phen = data[&"phen"]
	spec = data[&"spec"]
	name = StringName("Monstre_%d" % genome.seed_id)
	add_to_group(MonsterHit.GROUP)
	pivot = Node3D.new()
	pivot.name = &"Pivot"
	add_child(pivot)
	_build_skeleton(data[&"mesh"])
	animator = PMAnimator.new()
	animator.name = &"Animator"
	add_child(animator)
	animator.setup(spec, phen, skeleton, pivot)
	animator.gait.footfall.connect(_on_footfall)
	audio = PMAudio.new()
	audio.name = &"Audio"
	add_child(audio)
	audio.setup(phen, shared_bank)
	audio.voice_anchor = _voice_point
	if phen.has_fx(&"spores"):
		pivot.add_child(PMSpores.make(phen, spec))
	if world != null and world.uneven_ground:
		animator.gait.ground = world.ground_at
	if world != null and with_brain:
		brain = PMBrain.new()
		brain.name = &"Brain"
		add_child(brain)
		brain.setup(self)
	animator.pose_now()
	main_thread_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	build_ms = main_thread_ms + float(data[&"ms"])


func _build_skeleton(mesh: ArrayMesh) -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = &"Skeleton3D"
	pivot.add_child(skeleton)
	var skin := Skin.new()
	for i: int in spec.bone_count():
		skeleton.add_bone(spec.names[i])
		skeleton.set_bone_rest(i, Transform3D(Basis(), spec.heads_pos[i]))
		skin.add_named_bind(spec.names[i], Transform3D(Basis(), -spec.heads_pos[i]))
	skeleton.reset_bone_poses()
	body_mesh = MeshInstance3D.new()
	body_mesh.name = &"Body"
	mesh.surface_set_material(0, PMMaterials.make_skin(phen))
	eye_glow = PMMaterials.make_eyes(phen)
	mesh.surface_set_material(1, eye_glow.material)
	body_mesh.mesh = mesh
	body_mesh.skin = skin
	body_mesh.skeleton = NodePath("..")
	# Le corps animé dépasse sa boîte de repos (bonds, cou tendu, attaques).
	var grow: float = maxf(spec.bounds.size.length() * 0.45, 0.5)
	body_mesh.custom_aabb = spec.bounds.grow(grow)
	skeleton.add_child(body_mesh)


func play_action(action: StringName) -> void:
	animator.actions.play(action)
	if action == &"attack" or action == &"scream":
		audio.play(&"scream")
	elif action == &"dispute":
		audio.play(&"growl", 1.15)
	elif action == &"flinch":
		audio.play(&"rale", 1.1)
	action_started.emit(action)


## Coup reçu (hôte ; arme d'un joueur) : recul, étourdi puis fuit (PMBrain.on_hit). Sans effet chez
## une marionnette (le cerveau est chez l'hôte). Vrai si le coup porte.
func apply_hit(hit: MonsterHit) -> bool:
	if puppet or brain == null or hit == null:
		return false
	velocity += hit.push_direction() * hit.knockback
	brain.on_hit(hit)
	return true


func look_at_point(world_point: Vector3, weight: float = 1.0) -> void:
	animator.look_target = world_point
	animator.look_weight = weight


func head_world() -> Vector3:
	return animator.head_world()


func forward() -> Vector3:
	return global_transform.basis.z.normalized()


## Rayon approximatif au sol (évitement, relations).
func radius() -> float:
	return maxf(spec.bounds.size.x, spec.bounds.size.z) * 0.4


## Retourne le corps au plafond (Plafonnier) ou le remet au sol.
func set_on_ceiling(value: bool, height: float) -> void:
	on_ceiling = value
	pivot.position = Vector3(0.0, height, 0.0) if value else Vector3.ZERO
	pivot.rotation = Vector3(0.0, 0.0, PI) if value else Vector3.ZERO
	animator.reset_springs()


## Vitesse du corps : cible bornée par ce que la démarche peut suivre (PMGait.max_speed),
## accélération voulue plafonnée puis lissée (pas d'à-coup quand le cerveau change d'avis).
func _integrate_velocity(delta: float) -> void:
	var tu: PMGaitTuning = animator.tuning
	var target := Vector3(desired_velocity.x, 0.0, desired_velocity.z)
	var v_max: float = animator.gait.max_speed()
	if target.length() > v_max:
		target = target.normalized() * v_max
	var max_accel: float = tu.accel_base + excitement * tu.accel_excited
	max_accel *= 1.0 - clampf(PMGaitTuning.arch_value(phen, &"weight"), 0.0, 1.0) * tu.arch_weight_accel  # lourd : démarre lentement
	var wanted: Vector3 = ((target - velocity) * tu.accel_gain).limit_length(max_accel)
	_accel = _accel.lerp(wanted, 1.0 - exp(-delta * tu.accel_response))
	velocity += _accel * delta
	velocity.y = 0.0


func _process(delta: float) -> void:
	if carried_by != null and is_instance_valid(carried_by):
		global_position = carried_by.animator.back_world()
		rotation.y = lerp_angle(rotation.y, carried_by.rotation.y, minf(delta * 3.0, 1.0))
		velocity = carried_by.velocity
	elif puppet:
		pass  # position, cap et vitesse posés par la synchronisation réseau
	elif not frozen:
		_integrate_velocity(delta)
		global_position += velocity * delta
		if world != null:
			global_position = world.settle(self, global_position, radius() * 0.6)
		var dir: Vector3 = velocity
		if has_face_point:
			dir = face_point - global_position
			dir.y = 0.0
		if dir.length() > 0.05:
			var yaw: float = atan2(dir.x, dir.z)
			var turn: float = (2.5 + excitement * 4.0) * delta
			rotation.y = rotate_toward(rotation.y, yaw, turn)
	else:
		velocity = Vector3.ZERO
		_accel = Vector3.ZERO
	animator.velocity = velocity
	animator.frozen = frozen
	animator.excitement = excitement
	animator.speaking = audio.speaking()
	audio.set_excitement(excitement)
	if brain != null:
		audio.set_mood(PMVoiceMood.from_brain_state(brain.state))
	if eye_glow != null:
		eye_glow.update(delta, light_exposure, excitement)


func _voice_point() -> Vector3:
	if phen.has_fx(&"ventriloquist") and not spec.mouths.is_empty():
		var mb: int = spec.mouths[0]
		return pivot.global_transform * (animator.deltas[mb] * spec.heads_pos[mb])
	return head_world()


func _on_footfall(limb: int, world_pos: Vector3, weight: float) -> void:
	var dragged: bool = animator.gait.dragging >= 0 and animator.gait.walking[animator.gait.dragging] == limb
	audio.play_step(world_pos, weight, dragged)
	footstep.emit(world_pos, weight * (1.0 + phen.fx(&"step_shake") * 2.0))

