class_name CompanionAnimator
extends Node
## Animation d'un compagnon : choisit le clip (geste > allure > attitude), le fond dans le précédent et
## règle sa vitesse sur la vitesse réelle du corps. Parle en identifiants du jeu (CompanionTuning.clips).

## Un geste commence (recopié chez les autres joueurs) ou finit.
signal gesture_started(id: StringName)
signal gesture_ended(id: StringName)

const IDLE := &"idle"
## Vitesse (m/s) et rotation (rad/s) à partir desquelles les pattes marchent.
const MOVE_START := 0.16
const MOVE_STOP := 0.07
const TURN_START := 0.7
const TURN_STOP := 0.3
## Rayon (m) des pattes autour du corps : vitesse au sol quand il tourne sur place.
const TURN_RADIUS := 0.28
## Un geste commence à se fondre dans la suite ce temps (s) avant sa fin.
const GESTURE_TAIL := 0.12

var tuning: CompanionTuning
var player: AnimationPlayer

## Réglés par CompanionBody.
var limping: bool = false
var crawling: bool = false

var _pose: StringName = &""
var _current: StringName = &""
var _gesture: StringName = &""
var _gesture_left: float = 0.0
var _rise: float = 0.0
var _speed: float = 0.0
var _turn: float = 0.0
var _moving: bool = false
var _gait: StringName = &"walk"


func setup(p_tuning: CompanionTuning, model: Node) -> void:
	tuning = p_tuning
	for n: Node in model.find_children("*", "AnimationPlayer", true, false):
		player = n as AnimationPlayer
		break
	if player == null:
		push_error("CompanionAnimator : pas d'AnimationPlayer dans %s" % model.name)
		return
	_enter(IDLE, 0.0, 1.0)
	player.advance(0.0)  # Jamais une image dans la pose de repos du squelette.


func has_clip(id: StringName) -> bool:
	return player != null and player.has_animation(tuning.clip(id))


## Durée (s) du clip à vitesse normale (0 : inconnu).
func clip_length(id: StringName) -> float:
	return player.get_animation(tuning.clip(id)).length if has_clip(id) else 0.0


## Attitude tenue à l'arrêt (&"" : debout).
func pose(id: StringName) -> void:
	if id != &"" and not has_clip(id):
		push_warning("CompanionAnimator : attitude inconnue « %s »" % id)
		return
	_pose = id


func get_pose() -> StringName:
	return _pose


## Joue un geste une fois par-dessus l'attitude ; durée (s), étirée à duration si > 0. 0 : inconnu.
func gesture(id: StringName, duration: float = 0.0) -> float:
	var length: float = clip_length(id)
	if length <= 0.0:
		push_warning("CompanionAnimator : geste inconnu « %s »" % id)
		return 0.0
	var rate: float = length / duration if duration > 0.0 else 1.0
	if _gesture != &"":
		_end_gesture()
	_gesture = id
	_gesture_left = length / rate
	_enter(id, _fade_to(id), rate, true)
	gesture_started.emit(id)
	return _gesture_left


func stop_gesture() -> void:
	if _gesture != &"":
		_end_gesture()


## Geste en cours (&"" : aucun).
func get_gesture() -> StringName:
	return _gesture


## Animation en cours (identifiant du jeu).
func current() -> StringName:
	return _current


## Hauteur de ce que montre le corps : 0 debout, 1 assis, 2 couché, 3 étendu.
func level() -> int:
	return tuning.level(_current)


## Le corps ne doit pas avancer : geste sur place, ou en train de se relever.
func is_rooted() -> bool:
	return _rise > 0.0 or (_gesture != &"" and not tuning.mobile_gestures.has(_gesture))


## Vitesse au sol (m/s) et rotation (rad/s) réelles du corps.
func set_motion(speed: float, turn: float) -> void:
	_speed = speed
	_turn = absf(turn)


func update(delta: float) -> void:
	if player == null:
		return
	_rise = maxf(_rise - delta, 0.0)
	if _gesture != &"":
		_gesture_left -= delta
		if _gesture_left > GESTURE_TAIL:
			return
		_end_gesture()
	refresh()


## Choisit tout de suite l'animation à montrer (sans geste en cours).
func refresh() -> void:
	if _gesture != &"" or player == null:
		return
	_moving = _speed > (MOVE_STOP if _moving else MOVE_START) or _turn > (TURN_STOP if _moving else TURN_START)
	var grounded: bool = tuning.level(_pose) > 0
	# Assis ou couché, une petite poussée ne le met pas en marche ; un vrai déplacement, si.
	if _moving and not (grounded and _speed < MOVE_START):
		_gait = _pick_gait()
		var rate: float = _gait_rate(_gait)
		if _current != _gait:
			_enter(_gait, _fade_to(_gait), rate)
		else:
			player.speed_scale = rate
		return
	var id: StringName = _pose if _pose != &"" else IDLE
	if _current != id:
		_enter(id, _fade_to(id), 1.0)


func _pick_gait() -> StringName:
	if crawling:
		return &"crawl"
	if limping:
		return &"limp"
	var low: float = 1.0 - tuning.gait_hysteresis
	var running: bool = _speed > tuning.run_from * (low if _gait == &"run" else 1.0)
	if running:
		return &"run"
	var fast: bool = _gait == &"trot" or _gait == &"run"
	return &"trot" if _speed > tuning.trot_from * (low if fast else 1.0) else &"walk"


func _gait_rate(id: StringName) -> float:
	var ref: float = tuning.reference_speeds.get(id, 1.0)
	return clampf(maxf(_speed, _turn * TURN_RADIUS) / maxf(ref, 0.01), tuning.playback_min, tuning.playback_max)


func _fade_to(id: StringName) -> float:
	var up: int = level() - tuning.level(id)
	var time: float = tuning.fades.get(id, tuning.fade)
	return time + (up * tuning.fade_up if up > 0 else -up * tuning.fade_down)


func _enter(id: StringName, fade: float, rate: float, restart: bool = false) -> void:
	var old: StringName = _current
	if tuning.level(old) > 0 and tuning.level(id) == 0:
		_rise = fade
	var clip: StringName = tuning.clip(id)
	# D'une allure à l'autre, la foulée continue au même point.
	var phase: float = -1.0
	if tuning.reference_speeds.has(old) and tuning.reference_speeds.has(id) and player.current_animation_length > 0.0:
		phase = player.current_animation_position / player.current_animation_length
	_current = id
	player.speed_scale = 1.0
	if restart and player.current_animation == String(clip):
		player.seek(0.0)
	player.play(clip, fade)
	player.speed_scale = rate
	if phase >= 0.0:
		player.seek(phase * player.current_animation_length)


func _end_gesture() -> void:
	var id: StringName = _gesture
	_gesture = &""
	_gesture_left = 0.0
	gesture_ended.emit(id)
