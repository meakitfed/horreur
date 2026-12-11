class_name HouseDoor
extends RigidBody3D
## Battant de porte d'une maison : corps cinématique (RigidBody3D gelé) qui tourne sur ses gonds.
##
## - Interaction : un Interactable enfant (touche E) ouvre ou ferme le battant ; rotation
##   amortie (ressort critique), grincement variable par porte (sons synthétisés dans audio/),
##   loquet à la fermeture.
## - Obstacle : à chaque pas de rotation, la forme du battant (un peu réduite) est testée à sa
##   prochaine position contre la couche 1 ; si un corps la gêne (meuble, objet, personnage), le
##   battant s'arrête contre lui (bruit sourd) et n'insiste pas.
## - Navigation : un RigidBody3D n'est pas un collisionneur statique, donc le navmesh (cuit avec
##   PARSED_GEOMETRY_STATIC_COLLIDERS) passe par les portes fermées comme par des ouvertures.
## - Poussée (choix documenté) : la porte détecte elle-même les corps qui vont la franchir ; le
##   code des monstres n'est pas modifié. Une Area3D fixe (capteur, sœur du battant) couvre
##   l'embrasure et tout le débattement du battant. Créature = tout CharacterBody3D hors du
##   groupe "player" (aucun groupe ni couche n'est imposé aux monstres) : dès qu'elle entre
##   dans le capteur, le battant l'ignore (exceptions de collision dans les deux sens, jusqu'à
##   sa sortie) : elle ne peut jamais être arrêtée par une porte, ouverte ou fermée ; si elle
##   avance dans l'axe vers le plan de la porte (> MONSTER_PUSH_SPEED m/s), la porte s'ouvre
##   vite (poussée). Le joueur (groupe "player") pousse de même s'il marche dans l'axe vers la
##   porte à plus de PUSH_SPEED m/s (player_pushes = false : seulement la touche E) ; sinon le
##   battant le bloque normalement.
## - Battant sorti d'un gond (fixed) : figé, sans interaction ; son capteur laisse seulement
##   passer la créature (exceptions de collision).
## Repère du battant (local) : x de 0 (gonds) vers la poignée (x de -w à 0 si hand = -1), y vers
## le haut, z de -t à 0 (z = 0 : face côté ouverture). closed_xf : pose fermée dans le repère du
## parent (axe des gonds en origine).

## Le battant s'ouvre-t-il quand le joueur marche dedans ? (La créature pousse toujours.)
static var player_pushes: bool = true

const PUSH_SPEED := 0.3
const MONSTER_PUSH_SPEED := 0.05
const MAX_SPEED := 5.0
const CREAKS: Array[AudioStream] = [
	preload("res://procgen/house/features/openings/audio/creak_0.wav"),
	preload("res://procgen/house/features/openings/audio/creak_1.wav"),
	preload("res://procgen/house/features/openings/audio/creak_2.wav"),
	preload("res://procgen/house/features/openings/audio/creak_3.wav"),
]
const LATCH := preload("res://procgen/house/features/openings/audio/latch.wav")
const SHUT := preload("res://procgen/house/features/openings/audio/close.wav")
const BUMP := preload("res://procgen/house/features/openings/audio/bump.wav")

## Le battant a bougé (angle d'ouverture en radians).
signal moved(angle: float)
## Le battant s'est arrêté contre un obstacle.
signal blocked(by: Object)

var closed_xf := Transform3D.IDENTITY
## Signe de la rotation (autour de +Y) qui ouvre le battant.
var turn_sign: float = 1.0
## Taille du battant (largeur, hauteur, épaisseur) et sens (miroir si -1).
var size := Vector3(0.8, 2.0, 0.04)
var hand: float = 1.0
var angle: float = 0.0
var target: float = 0.0
var open_angle: float = deg_to_rad(88.0)
var max_angle: float = deg_to_rad(96.0)
var speed: float = 0.0
## Battant figé (sorti d'un gond).
var fixed: bool = false
## Graine des sons de cette porte (grincement choisi, hauteur, force).
var sound_seed: int = 0

var _stiff: float = 16.0
var _rng := RandomNumberGenerator.new()
var _creakiness: float = 1.0
var _pitch: float = 1.0
var _creak: AudioStreamPlayer3D
var _fx: AudioStreamPlayer3D
var _sensor: Area3D
var _near: Array[PhysicsBody3D] = []
var _passing: Array[PhysicsBody3D] = []
var _it: Interactable
var _query_shape := BoxShape3D.new()
var _visual: MultiMesh
var _visual_index: int = -1
var _visual_holder: Node
var _was_moving: bool = false


## Prépare la porte (avant add_child). angle : ouverture initiale (radians).
func setup(p_closed_xf: Transform3D, p_turn_sign: float, p_size: Vector3, p_hand: float, p_angle: float, p_sound_seed: int) -> void:
	closed_xf = p_closed_xf
	turn_sign = p_turn_sign
	size = p_size
	hand = p_hand
	angle = clampf(p_angle, 0.0, max_angle)
	target = angle
	sound_seed = p_sound_seed
	_rng.seed = p_sound_seed
	_creakiness = 0.0 if _rng.randf() < 0.15 else _rng.randf_range(0.35, 1.0)
	_pitch = _rng.randf_range(0.8, 1.2)
	open_angle = deg_to_rad(_rng.randf_range(80.0, 92.0))
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	collision_layer = 1
	collision_mask = 0
	set_meta(&"surface", &"wood")
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(size.x - 0.004, size.y, size.z)
	cs.shape = box
	cs.position = _leaf_center()
	add_child(cs)
	# Forme du test d'obstacle : réduite pour ne pas toucher l'embrasure, le sol ni le linteau.
	_query_shape.size = Vector3(size.x - 0.07, size.y - 0.05, size.z)
	transform = pose(angle)


## Pose figée (battant sorti d'un gond) : pas d'interaction, pas de capteur.
func setup_fixed(xf: Transform3D) -> void:
	fixed = true
	transform = xf
	set_physics_process(false)


## Capteur de passage (Area3D fixe à ajouter au même parent que la porte). Battant figé : il
## sert seulement à laisser passer la créature.
func make_sensor() -> Area3D:
	_sensor = Area3D.new()
	_sensor.name = String(name) + "Sensor"
	_sensor.collision_layer = 0
	_sensor.collision_mask = 1
	_sensor.monitorable = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x + 0.3, size.y, 2.0 * (size.x + 0.3))
	cs.shape = box
	_sensor.add_child(cs)
	_sensor.transform = closed_xf * Transform3D(Basis.IDENTITY, _leaf_center())
	_sensor.body_entered.connect(_on_body_entered)
	_sensor.body_exited.connect(_on_body_exited)
	return _sensor


func _ready() -> void:
	if fixed:
		set_physics_process(false)
		return
	_it = Interactable.new()
	_it.name = "Interactable"
	_it.prompt = _prompt()
	_it.interacted.connect(func(_by: Node3D) -> void: toggle())
	add_child(_it)
	set_physics_process(not is_equal_approx(angle, target))


## Pose du battant (repère du parent) pour une ouverture a (radians).
func pose(a: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn_sign * a) * closed_xf.basis, closed_xf.origin)


func is_open() -> bool:
	return angle > deg_to_rad(4.0)


## Ouvre (à a radians, ou à l'ouverture habituelle de la porte).
func open(a: float = -1.0) -> void:
	if fixed:
		return
	target = clampf(a if a >= 0.0 else open_angle, 0.0, max_angle)
	_stiff = 14.0
	_wake()


func close() -> void:
	if fixed:
		return
	target = 0.0
	_stiff = 14.0
	_wake()


## Pose immédiate (sans animation ni son) à l'ouverture a.
func snap(a: float) -> void:
	if fixed:
		return
	angle = clampf(a, 0.0, max_angle)
	target = angle
	speed = 0.0
	_was_moving = false
	transform = pose(angle)
	_sync_visual()
	if _it != null:
		_it.prompt = _prompt()


## Bascule (interaction) : ferme si elle s'ouvre ou est ouverte, ouvre sinon.
func toggle() -> void:
	if target > 0.01 or (target == angle and is_open()):
		close()
	else:
		open()


## Lie un dessin (instance idx d'un MultiMesh, repère du parent) qui suit le battant.
func bind_visual(mm: MultiMesh, idx: int, holder: Node) -> void:
	_visual = mm
	_visual_index = idx
	_visual_holder = holder
	_sync_visual()


func _physics_process(dt: float) -> void:
	_update_push()
	if fixed:
		if _near.is_empty():
			set_physics_process(false)
		return
	var settled: bool = absf(target - angle) < 0.002 and absf(speed) < 0.02
	if settled:
		if _was_moving:
			_on_settled()
		if _near.is_empty():
			set_physics_process(false)
		return
	_was_moving = true
	var c: float = 2.0 * sqrt(_stiff)
	speed = clampf(speed + (_stiff * (target - angle) - c * speed) * dt, -MAX_SPEED, MAX_SPEED)
	var next: float = clampf(angle + speed * dt, 0.0, max_angle)
	var hit: Object = _obstacle(next)
	if hit != null:
		if absf(speed) > 0.6:
			_play_fx(BUMP, clampf(absf(speed) / 3.0, 0.2, 1.0))
		speed = 0.0
		target = angle
		blocked.emit(hit)
		_on_settled()
		return
	angle = next
	transform = pose(angle)
	_sync_visual()
	_update_creak()
	moved.emit(angle)


func _on_settled() -> void:
	var was_closing: bool = target < 0.001 and _was_moving
	_was_moving = false
	speed = 0.0
	angle = target
	transform = pose(angle)
	_sync_visual()
	if _creak != null:
		_creak.stop()
	if was_closing:
		_play_fx(SHUT, 0.8)
	if _it != null:
		_it.prompt = _prompt()


func _prompt() -> String:
	return "Fermer" if is_open() else "Ouvrir"


func _wake() -> void:
	if _it != null:
		_it.prompt = "Fermer" if target > 0.01 else "Ouvrir"
	if not is_inside_tree():
		angle = target
		transform = pose(angle)
		return
	if absf(target - angle) > 0.002 and angle < 0.01 and target > angle:
		_play_fx(LATCH, 0.6)
	_start_creak()
	set_physics_process(true)


# --- Poussée -------------------------------------------------------------------------------

func _on_body_entered(b: Node3D) -> void:
	if b is CharacterBody3D and b != self and not _near.has(b):
		_near.append(b as PhysicsBody3D)
		set_physics_process(true)


func _on_body_exited(b: Node3D) -> void:
	var pb: PhysicsBody3D = b as PhysicsBody3D
	_near.erase(pb)
	if _passing.has(pb):
		_passing.erase(pb)
		if is_instance_valid(pb):
			remove_collision_exception_with(pb)
			pb.remove_collision_exception_with(self)


func _update_push() -> void:
	if _near.is_empty():
		return
	var parent: Node3D = get_parent() as Node3D
	var pg: Transform3D = parent.global_transform if parent != null else Transform3D.IDENTITY
	var center: Vector3 = pg * (closed_xf * _leaf_center())
	var n: Vector3 = (pg.basis * closed_xf.basis.z).normalized()
	var u: Vector3 = (pg.basis * closed_xf.basis.x).normalized()
	for b: PhysicsBody3D in _near:
		var cb: CharacterBody3D = b as CharacterBody3D
		if not is_instance_valid(b) or cb == null:
			continue
		var is_player: bool = cb.is_in_group(&"player")
		if is_player and (_passing.has(cb) or not player_pushes):
			continue
		# Créature (tout personnage qui n'est pas le joueur) : le battant l'ignore dès qu'elle
		# entre dans le capteur, quelle que soit sa direction ; elle ne peut jamais s'y coincer.
		if not is_player and not _passing.has(cb):
			_let_through(cb)
		var rel: Vector3 = cb.global_position - center
		var dist: float = rel.dot(n)
		var toward: float = -signf(dist) * cb.velocity.dot(n) if absf(dist) > 0.01 else absf(cb.velocity.dot(n))
		var threshold: float = PUSH_SPEED if is_player else MONSTER_PUSH_SPEED
		if absf(rel.dot(u)) < size.x * 0.5 + 0.15 and toward > threshold:
			if not _passing.has(cb):
				_let_through(cb)
			if not fixed and target < open_angle - 0.05:
				target = open_angle
				_stiff = 40.0
				_wake()


func _let_through(cb: CharacterBody3D) -> void:
	_passing.append(cb)
	add_collision_exception_with(cb)
	cb.add_collision_exception_with(self)


# --- Obstacles -----------------------------------------------------------------------------

## Corps (couche 1) que le battant toucherait à l'ouverture a ; null si libre.
func _obstacle(a: float) -> Object:
	if not is_inside_tree():
		return null
	var parent: Node3D = get_parent() as Node3D
	var pg: Transform3D = parent.global_transform if parent != null else Transform3D.IDENTITY
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _query_shape
	q.transform = pg * pose(a) * Transform3D(Basis.IDENTITY, _leaf_center())
	q.collision_mask = 1
	q.collide_with_areas = false
	var ex: Array[RID] = [get_rid()]
	for b: PhysicsBody3D in _passing:
		if is_instance_valid(b):
			ex.append(b.get_rid())
	q.exclude = ex
	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(q, 4)
	for h: Dictionary in hits:
		var col: Object = h.get("collider")
		if col != null and col != self:
			return col
	return null


func _leaf_center() -> Vector3:
	return Vector3(hand * size.x * 0.5, size.y * 0.5, -size.z * 0.5)


func _sync_visual() -> void:
	if _visual != null and _visual_index >= 0 and is_instance_valid(_visual_holder):
		_visual.set_instance_transform(_visual_index, transform)


# --- Sons ----------------------------------------------------------------------------------

func _start_creak() -> void:
	if _creakiness <= 0.0 or not is_inside_tree():
		return
	if _creak == null:
		_creak = _player("Creak")
	_creak.stream = CREAKS[_rng.randi() % CREAKS.size()]
	_creak.pitch_scale = _pitch * _rng.randf_range(0.92, 1.08)
	_creak.volume_db = -30.0
	_creak.play(_rng.randf_range(0.0, 0.25))


func _update_creak() -> void:
	if _creak == null or not _creak.playing:
		return
	var k: float = clampf(absf(speed) / 2.2, 0.08, 1.0) * _creakiness
	_creak.volume_db = linear_to_db(k) - 4.0


func _play_fx(stream: AudioStream, gain: float) -> void:
	if not is_inside_tree():
		return
	if _fx == null:
		_fx = _player("Fx")
	_fx.stream = stream
	_fx.pitch_scale = _pitch * _rng.randf_range(0.95, 1.05)
	_fx.volume_db = linear_to_db(gain) - 2.0
	_fx.play()


func _player(node_name: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	p.unit_size = 3.0
	p.max_distance = 30.0
	p.position = _leaf_center()
	add_child(p)
	return p
