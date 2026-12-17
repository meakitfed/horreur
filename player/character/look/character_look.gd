class_name CharacterLook
extends Node
## Regard d'un personnage : point d'entrée du module (enfant de CharacterModel).
##   update()  joueur : oriente le corps affiché, le buste, la tête et les yeux d'après son regard.
##   aim()     modèle posé (aperçu du menu) : seuls le buste, la tête et les yeux bougent.
## body_yaw_offset, body_yaw_speed et turning servent à la locomotion (pas sur place) et aux bras.

const PROFILE: LookProfile = preload("res://player/character/look/look_default.tres")
const EYES: LookEyeStyle = preload("res://player/character/look/look_eyes.tres")

## Angle (radians) du corps affiché au regard : positif, le regard est à gauche du corps.
var body_yaw_offset: float = 0.0
## Vitesse de rotation du corps affiché (rad/s, positive vers la gauche).
var body_yaw_speed: float = 0.0
## Le corps rejoint le regard (rotation sur place ou marche).
var turning: bool = false
var motor: LookMotor
var modifier: LookModifier
var eyes: LookEyes
var eye_motor: LookEyeMotor
## Direction des yeux par rapport à la tête (radians : x lacet, y tangage).
var eye_angles := Vector2.ZERO

var _model: CharacterModel
var _who: Node3D
var _attention: LookAttention
var _speech: float = 0.0
var _speech_phase: float = 0.0


## Regard du modèle. who : le joueur (null : aperçu) ; show_eyes : faux pour le joueur local, dont
## on ne voit que l'ombre ; rng_seed : rythme propre des clignements.
static func attach(model: CharacterModel, who: Node3D, show_eyes: bool, rng_seed: int = 0) -> CharacterLook:
	var l := CharacterLook.new()
	l.name = "Look"
	l._model = model
	l._who = who
	l.motor = LookMotor.new(PROFILE)
	l.eye_motor = LookEyeMotor.new(PROFILE, rng_seed)
	l.modifier = LookModifier.new()
	l.modifier.name = "LookModifier"
	l.modifier.motor = l.motor
	model.skeleton.add_child(l.modifier)
	l.modifier.modification_processed.connect(l._update_eyes)
	if show_eyes:
		l.eyes = LookEyes.create(model, EYES)
		if who != null:
			l._attention = LookAttention.new(PROFILE, l.eye_motor)
	model.add_child(l)
	return l


func _ready() -> void:
	modifier.place_in_order()
	_model.skeleton.child_order_changed.connect(_reorder, CONNECT_DEFERRED)


func _reorder() -> void:
	if is_instance_valid(modifier) and modifier.is_inside_tree():
		modifier.place_in_order()


## À chaque image, pour un joueur : yaw est le lacet de son nœud (le regard), state un
## CharacterAnimator.STATE_*, speed sa vitesse horizontale (m/s).
func update(delta: float, yaw: float, pitch: float, speed: float, state: int) -> void:
	motor.step(delta, yaw, pitch, speed, state)
	body_yaw_offset = motor.offset()
	body_yaw_speed = motor.body.y
	turning = motor.turning
	_model.rotation.y = wrapf(-body_yaw_offset, -PI, PI)
	_live(delta)


## À chaque image, pour un modèle posé : regard relatif au corps (radians).
func aim(delta: float, yaw: float, pitch: float) -> void:
	motor.body_locked = true
	motor.step(delta, yaw, pitch, 0.0, CharacterAnimator.STATE_MOVE)
	_live(delta)


## Position des yeux dans le monde (dernière pose).
func eye_position() -> Vector3:
	return _model.skeleton.global_transform * (modifier.head_origin + modifier.face * Vector3(0.0, 0.1, 0.1))


## Direction de la tête, puis des yeux, dans le monde (dernière pose).
func head_direction() -> Vector3:
	return (_model.skeleton.global_basis * modifier.face * Vector3.BACK).normalized()


func eye_direction() -> Vector3:
	return (_model.skeleton.global_basis * modifier.face * LookModifier.aim(eye_angles.x, eye_angles.y) * Vector3.BACK).normalized()


func _live(delta: float) -> void:
	_speak(delta)
	if _attention != null and _who.is_inside_tree():
		var gaze: Basis = _who.global_basis.orthonormalized() * Basis(Vector3.RIGHT, motor.gaze_pitch)
		_attention.step(delta, eye_position(), gaze, motor.gaze_speed, _who)
	if eyes != null:
		eye_motor.step(delta, motor.gaze_speed)


## Léger hochement de tête selon le volume de la voix (VoicePlayback sous la tête du joueur).
func _speak(delta: float) -> void:
	var voice: VoicePlayback = _who.get_node_or_null(^"Head/Voice") as VoicePlayback if _who != null else null
	var level: float = voice.level if voice != null else 0.0
	_speech = lerpf(level, _speech, exp(-delta / PROFILE.speech_smooth))
	_speech_phase = wrapf(_speech_phase + delta * 7.0, 0.0, TAU)
	modifier.nod = deg_to_rad(PROFILE.speech_nod) * _speech * (0.6 + 0.4 * sin(_speech_phase))


## Les yeux comblent l'écart entre la tête réellement posée et le regard, puis ajoutent leur vie.
func _update_eyes() -> void:
	var d: Vector3 = modifier.face.inverse() * (LookModifier.aim(motor.offset(), motor.gaze_pitch) * Vector3.BACK)
	var a := Vector2(atan2(d.x, d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	var done: float = 0.0
	for s: Vector2 in motor.yaw:
		done += s.x
	# Regard passé derrière la tête : les yeux restent du côté où l'on tourne.
	var rest: float = motor.offset() - done
	if absf(rest) > PI * 0.5:
		a.x = signf(rest) * PI
	a += eye_motor.shift
	var m: float = deg_to_rad(PROFILE.eye_yaw_max)
	eye_angles = Vector2(clampf(a.x, -m, m), clampf(a.y, -deg_to_rad(PROFILE.eye_down_max), deg_to_rad(PROFILE.eye_up_max)))
	if eyes != null:
		eyes.set_gaze(eye_angles.x, eye_angles.y, eye_motor.blink)
