class_name HouseDoor
extends RigidBody3D
## Battant de porte d'une maison : corps cinématique (RigidBody3D gelé) qui tourne sur ses gonds.
##
## - Interaction : un Interactable enfant (touche E) ouvre ou ferme le battant ; rotation
##   amortie (ressort critique), grincement variable par porte (HouseDoorSounds),
##   loquet à la fermeture.
## - Obstacle : à chaque pas de rotation, la forme du battant (un peu réduite) est testée à sa
##   prochaine position contre la couche 1 ; si un corps la gêne (meuble, objet, personnage), le
##   battant s'arrête contre lui (bruit sourd) et n'insiste pas.
## - Navigation : un RigidBody3D n'est pas statique : le navmesh passe par les portes fermées.
## - Poussée (choix documenté) : la porte détecte elle-même les créatures qui vont la franchir ;
##   le code des monstres n'est pas modifié. Une Area3D fixe (capteur, sœur du battant) couvre
##   l'embrasure et le débattement. Créature = tout CharacterBody3D hors du groupe "player" : dès
##   qu'elle entre dans le capteur, le battant l'ignore (exceptions de collision, jusqu'à sa sortie)
##   et s'ouvre vite si elle avance vers son plan (> MONSTER_PUSH_SPEED m/s). Le joueur ne pousse
##   jamais : fermé, le battant le bloque (ouvert, il le laisse passer) ; il ouvre avec la touche E
##   (geste, puis net_set_open rejoué chez tous : état voulu, pas une bascule qui diverge).
## - Battant sorti d'un gond (fixed) : figé, sans interaction ; son capteur laisse seulement
##   passer la créature (exceptions de collision).
## Repère du battant (local) : x de 0 (gonds) vers la poignée (x de -w à 0 si hand = -1), y vers
## le haut, z de -t à 0 (z = 0 : face côté ouverture). closed_xf : pose fermée dans le repère du
## parent (axe des gonds en origine).

const MONSTER_PUSH_SPEED := 0.05
const MAX_SPEED := 5.0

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
var _snd := HouseDoorSounds.new()
var _sensor: Area3D
var _near: Array[PhysicsBody3D] = []
var _passing: Array[PhysicsBody3D] = []
var _it: Interactable
var _query_shape := BoxShape3D.new()
var _visual: MultiMesh
var _visual_index: int = -1
var _visual_holder: Node
var _was_moving: bool = false
## Un obstacle l'a arrêté en s'ouvrant : E le referme au lieu d'insister.
var _jammed: bool = false

## Prépare la porte (avant add_child). angle : ouverture initiale (radians).
func setup(p_closed_xf: Transform3D, p_turn_sign: float, p_size: Vector3, p_hand: float, p_angle: float, p_sound_seed: int) -> void:
	closed_xf = p_closed_xf
	turn_sign = p_turn_sign
	size = p_size
	hand = p_hand
	angle = clampf(p_angle, 0.0, max_angle)
	target = angle
	sound_seed = p_sound_seed
	open_angle = _snd.setup(self, p_sound_seed, _leaf_center())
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
	_it.gesture = &"door"
	_it.interacted.connect(func(_by: Node3D) -> void: toggle())
	add_child(_it)
	GripPoint.add_door(self)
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
	_jammed = false
	target = clampf(a if a >= 0.0 else open_angle, 0.0, max_angle)
	_stiff = 14.0
	_wake()


func close() -> void:
	if fixed:
		return
	_jammed = false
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
	_jammed = false
	transform = pose(angle)
	_sync_visual()
	if _it != null:
		_it.prompt = _prompt()


## Interaction : ouvre en grand un battant fermé ou entrouvert ; ne ferme que s'il est (ou va être) grand ouvert.
func toggle() -> void:
	net_set_open(wants_open())


func wants_open() -> bool:
	return not _jammed and target < open_angle - deg_to_rad(8.0)


## Réseau (NetInteract) : l'interaction envoie l'état voulu, rejoué tel quel chez tous.
func net_route_interact(_target: Interactable) -> Array:
	return [self, &"net_set_open", [wants_open()]]


func net_set_open(want_open: bool) -> void:
	if want_open: open()
	else: close()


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
			_snd.play_fx(HouseDoorSounds.BUMP, clampf(absf(speed) / 3.0, 0.2, 1.0))
		_jammed = target > angle
		speed = 0.0
		target = angle
		blocked.emit(hit)
		_on_settled()
		return
	angle = next
	transform = pose(angle)
	_sync_visual()
	_snd.update_creak(speed)
	moved.emit(angle)


func _on_settled() -> void:
	var was_closing: bool = target < 0.001 and _was_moving
	_was_moving = false
	speed = 0.0
	angle = target
	transform = pose(angle)
	_sync_visual()
	_snd.stop_creak()
	if was_closing:
		_snd.play_fx(HouseDoorSounds.SHUT, 0.8)
	if _it != null:
		_it.prompt = _prompt()


func _prompt() -> String:
	return "Ouvrir la porte" if wants_open() else "Fermer la porte"


func _wake() -> void:
	if _it != null:
		_it.prompt = _prompt()
	if not is_inside_tree():
		angle = target
		transform = pose(angle)
		return
	if absf(target - angle) > 0.002 and angle < 0.01 and target > angle:
		_snd.play_fx(HouseDoorSounds.LATCH, 0.6)
	_snd.start_creak()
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
		_unlet(pb)


func _unlet(pb: PhysicsBody3D) -> void:
	_passing.erase(pb)
	if is_instance_valid(pb):
		remove_collision_exception_with(pb)
		pb.remove_collision_exception_with(self)


## Le battant (à sa pose actuelle) touche-t-il b ?
func _touches(b: PhysicsBody3D) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = (get_node(^"Shape") as CollisionShape3D).shape
	q.transform = global_transform * Transform3D(Basis.IDENTITY, _leaf_center())
	q.collision_mask = b.collision_layer
	for h: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 8):
		if h.get("collider") == b:
			return true
	return false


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
		if cb.is_in_group(&"player"):  # Il ne pousse pas (touche E). Battant qui bouge ou ouvert :
			# il traverse le joueur (collé contre la porte, E l'ouvre quand même) ; refermé et ne le
			# touchant plus : il le bloque de nouveau.
			var swinging: bool = absf(target - angle) > 0.002 or angle > deg_to_rad(45.0)
			if swinging and not _passing.has(cb):
				_let_through(cb)
			elif not swinging and _passing.has(cb) and not _touches(cb):
				_unlet(cb)
			continue
		# Créature : le battant l'ignore dès qu'elle entre dans le capteur, quelle que soit sa
		# direction ; elle ne peut jamais s'y coincer.
		if not _passing.has(cb):
			_let_through(cb)
		var rel: Vector3 = cb.global_position - center
		var dist: float = rel.dot(n)
		var toward: float = -signf(dist) * cb.velocity.dot(n) if absf(dist) > 0.01 else absf(cb.velocity.dot(n))
		if absf(rel.dot(u)) < size.x * 0.5 + 0.15 and toward > MONSTER_PUSH_SPEED:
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
