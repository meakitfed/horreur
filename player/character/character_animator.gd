class_name CharacterAnimator
extends AnimationTree
## Arbre d'animation du corps d'un personnage (CharacterModel), construit en code :
##   machine à états « sm » : move (idle/walk/run selon la vitesse), crouch (idle/marche
##   accroupie), jump (impulsion, enchaîne seule sur fall), fall, land (réception, revient seule
##   sur move) ;
##   puis un geste ponctuel (OneShot « gesture », haut du corps seulement) : wave, door, switch,
##   strike (coup ou lancer d'une arme).
## Piloté par set_state(état, vitesse) et gesture(nom) ; état réseau léger (STATE_*).

enum { STATE_MOVE, STATE_CROUCH, STATE_JUMP, STATE_FALL }

const STATE_NAMES: Array[StringName] = [&"move", &"crouch", &"jump", &"fall"]
const GESTURES: Array[StringName] = [&"wave", &"door", &"switch", &"strike"]
## Vitesse de lecture de chaque geste (les clips sources sont lents).
const GESTURE_SPEED: Dictionary[StringName, float] = {&"wave": 1.3, &"door": 2.2, &"switch": 2.6, &"strike": 1.6}
## Os animés par un geste (haut du corps) : les jambes gardent la locomotion.
const UPPER_ROOTS: Array[String] = ["Abdomen"]

var _playback: AnimationNodeStateMachinePlayback
var _state: int = STATE_MOVE
var _was_air: bool = false
## Temps restant de réception (s) : l'état « land » est gardé jusque-là.
var _landing: float = 0.0
var _model: CharacterModel


## Arbre prêt à l'emploi pour model, ajouté à côté de son AnimationPlayer (même racine des pistes).
static func create(model: CharacterModel, walk_speed: float, run_speed: float, crouch_speed: float) -> CharacterAnimator:
	var t := CharacterAnimator.new()
	t.name = "Animator"
	t._model = model
	t.tree_root = _build(model, walk_speed, run_speed, crouch_speed)
	model.anim_player.get_parent().add_child(t)
	return t


func _ready() -> void:
	anim_player = get_path_to(_model.anim_player)
	active = true
	_playback = get(&"parameters/sm/playback")


static func _anim(anim_name: StringName) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = CharacterModel.anim(anim_name)
	return a


static func _blend(points: Array, values: Array[float]) -> AnimationNodeBlendSpace1D:
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = values[values.size() - 1]
	for i: int in points.size():
		bs.add_blend_point(_anim(points[i]), values[i], -1, StringName(points[i]))
	return bs


static func _build(model: CharacterModel, walk: float, run: float, crouch: float) -> AnimationNodeBlendTree:
	var sm := AnimationNodeStateMachine.new()
	sm.add_node(&"move", _blend([&"idle", &"walk", &"run"], [0.0, walk, run]), Vector2(0, 0))
	sm.add_node(&"crouch", _blend([&"crouch_idle", &"crouch_walk"], [0.0, crouch]), Vector2(0, 150))
	sm.add_node(&"jump", _anim(&"jump_start"), Vector2(250, 0))
	sm.add_node(&"fall", _anim(&"fall"), Vector2(500, 0))
	sm.add_node(&"land", _anim(&"land"), Vector2(500, 150))
	var names: Array[StringName] = [&"move", &"crouch", &"jump", &"fall", &"land"]
	for a: StringName in names:
		for b: StringName in names:
			if a == b:
				continue
			var t: AnimationNodeStateMachineTransition = _transition(0.18)
			# Enchaînements automatiques en fin de clip : impulsion -> chute, réception -> marche.
			if (a == &"jump" and b == &"fall") or (a == &"land" and b == &"move"):
				t.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
				t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
			sm.add_transition(a, b, t)
	sm.add_transition(&"Start", &"move", _transition(0.0))

	var pick := AnimationNodeTransition.new()
	for g: StringName in GESTURES:
		pick.add_input(String(g))
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.15
	shot.fadeout_time = 0.25
	shot.filter_enabled = true
	for path: NodePath in _upper_body_paths(model):
		shot.set_filter_path(path, true)

	var root := AnimationNodeBlendTree.new()
	root.add_node(&"sm", sm, Vector2(0, 0))
	root.add_node(&"gesture", shot, Vector2(600, 0))
	root.add_node(&"gesture_speed", AnimationNodeTimeScale.new(), Vector2(400, 200))
	root.add_node(&"gesture_pick", pick, Vector2(200, 200))
	for i: int in GESTURES.size():
		root.add_node(GESTURES[i], _anim(GESTURES[i]), Vector2(0, 200 + 120 * i))
		root.connect_node(&"gesture_pick", i, GESTURES[i])
	root.connect_node(&"gesture_speed", 0, &"gesture_pick")
	root.connect_node(&"gesture", 0, &"sm")
	root.connect_node(&"gesture", 1, &"gesture_speed")
	root.connect_node(&"output", 0, &"gesture")
	return root


static func _transition(xfade: float) -> AnimationNodeStateMachineTransition:
	var t := AnimationNodeStateMachineTransition.new()
	t.xfade_time = xfade
	return t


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


## État de locomotion (STATE_*), vitesse horizontale (m/s), temps écoulé (s).
func set_state(state: int, speed: float, delta: float = 0.0) -> void:
	set(&"parameters/sm/move/blend_position", speed)
	set(&"parameters/sm/crouch/blend_position", speed)
	if _playback == null:
		return
	var air: bool = state == STATE_JUMP or state == STATE_FALL
	var target: StringName = STATE_NAMES[clampi(state, 0, STATE_NAMES.size() - 1)]
	if _was_air and not air and state != STATE_CROUCH:
		_landing = 0.3
	_was_air = air
	_landing = maxf(_landing - delta, 0.0)
	if _landing > 0.0 and state == STATE_MOVE:
		target = &"land"
	_state = state
	var current: StringName = _playback.get_current_node()
	# La réception se joue jusqu'au bout (retour automatique sur move), sauf si l'on repart.
	if current == &"land" and target == &"move" and speed < 0.5:
		return
	# L'impulsion enchaîne seule sur la chute.
	if current == &"jump" and target == &"fall":
		return
	if current != target:
		_playback.travel(target)


## Joue un geste du haut du corps (wave, door, switch, strike).
func gesture(kind: StringName) -> void:
	if not GESTURES.has(kind):
		return
	set(&"parameters/gesture_pick/transition_request", String(kind))
	set(&"parameters/gesture_speed/scale", GESTURE_SPEED.get(kind, 1.0))
	set(&"parameters/gesture/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nœud courant de la machine à états (move, crouch, jump, fall, land).
func current_state() -> StringName:
	return _playback.get_current_node() if _playback != null else &""


func is_gesture_playing() -> bool:
	return bool(get(&"parameters/gesture/active"))
