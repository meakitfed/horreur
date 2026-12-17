class_name CharacterAnimator
extends AnimationTree
## Animation du corps d'un personnage (CharacterModel). Arbre construit en code :
##   « loco » (LocomotionNode) : états et allures choisis par GaitMotor (locomotion/) ;
##   « gesture » (OneShot, haut du corps seulement) : wave, door, switch, strike, pickup.
## Puis, sur le squelette : LegModifier (élan du corps, pieds et bassin), avant le regard et les bras.
## Piloté par set_state(état, vitesse) et gesture(nom) ; état réseau léger (STATE_*). La direction vient
## de la vitesse du CharacterBody3D qui porte le modèle, ou de set_velocity().

enum { STATE_MOVE, STATE_CROUCH, STATE_JUMP, STATE_FALL }

## État -> LocoState (locomotion/states/).
const STATE_NAMES: Array[StringName] = [&"move", &"crouch", &"jump", &"fall"]
const GESTURES: Array[StringName] = [&"wave", &"door", &"switch", &"strike", &"pickup"]
## Vitesse de lecture de chaque geste (les clips sources sont lents).
const GESTURE_SPEED: Dictionary[StringName, float] = {&"wave": 1.3, &"door": 2.2, &"switch": 2.6, &"strike": 1.6, &"pickup": 1.2}
## Os animés par un geste (haut du corps) : les jambes gardent la locomotion.
const UPPER_ROOTS: Array[String] = ["Abdomen"]
const SETTINGS: LocomotionSettings = preload("res://player/character/locomotion/locomotion_default.tres")

var motor: GaitMotor
var body: BodyMotor
var legs: LegModifier
## Vitesse locale au corps affiché (m/s) : x vers la gauche, y vers l'avant.
var local_velocity := Vector2.ZERO

var _state: StringName = &"move"
var _was_air: bool = false
var _fall_speed: float = 0.0
## Temps restant de réception (s) et place du clip de réception.
var _landing: float = 0.0
var _land_part: float = 0.0
var _model: CharacterModel
var _who: CharacterBody3D
var _velocity := Vector3.INF
var _run_speed: float = 4.2
var _steps_read: int = 0


## Arbre prêt à l'emploi pour model, ajouté à côté de son AnimationPlayer (même racine des pistes).
static func create(model: CharacterModel, walk_speed: float, run_speed: float, crouch_speed: float) -> CharacterAnimator:
	var t := CharacterAnimator.new()
	t.name = "Animator"
	t._model = model
	t._run_speed = run_speed
	var speeds: Dictionary[StringName, float] = {&"walk": walk_speed, &"run": run_speed, &"crouch_walk": crouch_speed}
	t.motor = GaitMotor.new(SETTINGS, model.anim_player.get_animation_library(CharacterModel.LIB), speeds)
	t.body = BodyMotor.new(SETTINGS, t.get_instance_id() % 1000)
	_add_reset(model)
	t.tree_root = _build(model, t.motor)
	t.legs = LegModifier.create(t.motor, t.body, model)
	model.anim_player.get_parent().add_child(t)
	model.skeleton.add_child(t.legs)
	for n: Node in model.skeleton.get_children():
		if n is SkeletonModifier3D:
			model.skeleton.move_child(t.legs, n.get_index())
			break
	return t


func _ready() -> void:
	anim_player = get_path_to(_model.anim_player)
	active = true
	var n: Node = get_parent()
	while n != null and not n is CharacterBody3D:
		n = n.get_parent()
	_who = n as CharacterBody3D
	if legs != null:
		legs.who = _who


static func _anim(anim_name: StringName) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = CharacterModel.anim(anim_name)
	return a


## Pose de référence des mélanges (clip « RESET ») : première image du repos. Sans elle, Godot part du
## repos du squelette, une pose tordue sur ces modèles, et les mélanges passent par des poses aberrantes.
static func _add_reset(model: CharacterModel) -> void:
	var ap: AnimationPlayer = model.anim_player
	if ap.has_animation(&"RESET"):
		return
	var idle: Animation = ap.get_animation(CharacterModel.anim(&"idle"))
	var reset := Animation.new()
	reset.length = 0.001
	for i: int in idle.get_track_count():
		var t: int = reset.add_track(idle.track_get_type(i))
		reset.track_set_path(t, idle.track_get_path(i))
		reset.track_insert_key(t, 0.0, idle.track_get_key_value(i, 0))
	if not ap.has_animation_library(&""):
		ap.add_animation_library(&"", AnimationLibrary.new())
	ap.get_animation_library(&"").add_animation(&"RESET", reset)


static func _build(model: CharacterModel, p_motor: GaitMotor) -> AnimationNodeBlendTree:
	var loco := LocomotionNode.new()
	loco.motor = p_motor
	var pick := AnimationNodeTransition.new()
	for g: StringName in GESTURES:
		pick.add_input(String(g))
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.18
	shot.fadeout_time = 0.3
	shot.fadein_curve = _ease()
	shot.fadeout_curve = _ease()
	shot.filter_enabled = true
	for path: NodePath in _upper_body_paths(model):
		shot.set_filter_path(path, true)

	var root := AnimationNodeBlendTree.new()
	root.add_node(&"loco", loco, Vector2(0, 0))
	root.add_node(&"gesture", shot, Vector2(600, 0))
	root.add_node(&"gesture_speed", AnimationNodeTimeScale.new(), Vector2(400, 200))
	root.add_node(&"gesture_pick", pick, Vector2(200, 200))
	for i: int in GESTURES.size():
		root.add_node(GESTURES[i], _anim(GESTURES[i]), Vector2(0, 200 + 120 * i))
		root.connect_node(&"gesture_pick", i, GESTURES[i])
	root.connect_node(&"gesture_speed", 0, &"gesture_pick")
	root.connect_node(&"gesture", 0, &"loco")
	root.connect_node(&"gesture", 1, &"gesture_speed")
	root.connect_node(&"output", 0, &"gesture")
	return root


## Fondu sans à-coup (départ et arrivée à vitesse nulle).
static func _ease() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2.ZERO)
	c.add_point(Vector2.ONE)
	return c


## Chemins (relatifs à l'AnimationPlayer) des os du haut du corps.
static func _upper_body_paths(model: CharacterModel) -> Array[NodePath]:
	var sk: Skeleton3D = model.skeleton
	var prefix: String = String(model.anim_player.get_node(model.anim_player.root_node).get_path_to(sk))
	var out: Array[NodePath] = []
	var stack: Array[int] = []
	for r: String in UPPER_ROOTS:
		stack.append(sk.find_bone(r))
	while not stack.is_empty():
		var b: int = stack.pop_back()
		out.append(NodePath("%s:%s" % [prefix, sk.get_bone_name(b)]))
		for c: int in sk.get_bone_children(b):
			stack.append(c)
	return out


## Vitesse du corps dans le monde (m/s), à la place de celle du CharacterBody3D parent.
func set_velocity(world: Vector3) -> void:
	_velocity = world


## À chaque image : état de locomotion (STATE_*), vitesse horizontale (m/s, sert si le modèle n'est pas
## porté par un joueur), temps écoulé (s).
func set_state(state: int, speed: float, delta: float = 0.0) -> void:
	if not is_inside_tree():
		return
	var v := Vector3(0.0, 0.0, speed)
	var world: Vector3 = _velocity if _velocity.is_finite() else (_who.velocity if _who != null else Vector3.INF)
	if world.is_finite():
		v = _model.skeleton.global_basis.orthonormalized().inverse() * world
	local_velocity = Vector2(v.x, v.z)
	legs.shadow_only = not _model.meshes.is_empty() and _model.meshes[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var wanted: StringName = STATE_NAMES[clampi(state, 0, STATE_NAMES.size() - 1)]
	_track_fall(state == STATE_JUMP or state == STATE_FALL, v.y, delta)
	if _landing > 0.0 and wanted == &"move":
		wanted = &"land"
	# L'impulsion va à son terme avant la chute.
	if _state == &"jump" and wanted == &"fall" and not motor.finished(&"jump"):
		wanted = &"jump"
	_state = wanted
	motor.step(delta, wanted, local_velocity, _land_part if wanted == &"land" else 1.0)
	body.step(delta, motor, legs.turn_speed(), _run_speed)


## Réception : flexion et place du clip proportionnelles à la vitesse de chute.
func _track_fall(air: bool, up_speed: float, delta: float) -> void:
	_landing = maxf(_landing - delta, 0.0)
	if air:
		_fall_speed = maxf(_fall_speed, -up_speed)
		_landing = 0.0
	elif _was_air:
		body.land(_fall_speed)
		var hard: float = clampf(inverse_lerp(SETTINGS.land_soft, SETTINGS.land_hard, _fall_speed), 0.0, 1.0)
		# En pleine course, on repart sans s'arrêter sur la réception.
		_land_part = hard * (0.4 if local_velocity.length() > 1.0 else 1.0)
		_landing = lerpf(SETTINGS.land_time.x, SETTINGS.land_time.y, _land_part)
		_fall_speed = 0.0
	_was_air = air


## Joue un geste du haut du corps (wave, door, switch, strike).
func gesture(kind: StringName) -> void:
	if not GESTURES.has(kind):
		return
	set(&"parameters/gesture_pick/transition_request", String(kind))
	set(&"parameters/gesture_speed/scale", GESTURE_SPEED.get(kind, 1.0))
	set(&"parameters/gesture/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## État courant (move, crouch, jump, fall, land).
func current_state() -> StringName:
	return _state


func is_gesture_playing() -> bool:
	return bool(get(&"parameters/gesture/active"))


## Vrai une fois par pied qui se pose (bruits de pas).
func consume_step() -> bool:
	var landed: bool = motor.steps != _steps_read
	_steps_read = motor.steps
	return landed


## Phase du balancement de la vue : un pas = PI, creux juste après la pose du pied.
func bob_phase() -> float:
	return motor.phase * TAU + PI * 0.35
