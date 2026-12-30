class_name CompanionPoseModifier
extends SkeletonModifier3D
## Ce que l'animation ne sait pas : regard vers un point (cou et tête, limité, à ressort), queue, oreilles,
## gueule de la voix, souffle, tension, petits gestes (bâiller, pencher la tête) et inclinaison sur la pente.
## Tout s'ajoute au clip en cours. Posé sous le squelette par CompanionBody, qui règle les cibles ci-dessous.

const YAWN := &"yawn"
const TILT := &"tilt_head"

var tuning: CompanionTuning

# --- Cibles réglées par CompanionBody
var look_point := Vector3.ZERO
var look_weight: float = 0.0
## La tête est libre (elle n'est pas occupée par le clip).
var look_free: bool = true
var tail: StringName = &"low"
var ears: float = 0.0
var tension: float = 0.0
## Le clip montre déjà l'humeur, ou ouvre déjà la gueule.
var expressive: bool = false
var own_mouth: bool = false
## Hauteur de l'attitude (0 debout … 3 étendu).
var level: int = 0
var mouth: float = 0.0
var exertion: float = 0.0
## Pente sous le corps (radians) : nez en l'air > 0, penché à gauche > 0.
var slope_pitch: float = 0.0
var slope_roll: float = 0.0

# --- Lus par le reste du corps et les tests
## Direction de la tête par rapport au corps (degrés) : vers la gauche > 0, vers le haut > 0.
var head_yaw: float = 0.0
var head_pitch: float = 0.0
## Tête, dans le repère du squelette.
var head_position := Vector3(0.0, 0.62, -0.5)
## Relevé et balancement actuels de la queue (degrés).
var tail_lift: float = 0.0
var tail_swing: float = 0.0

var _look: Array[int] = []
var _tail: Array[int] = []
var _ears: Array[int] = []
var _root: int = -1
var _chest: int = -1
var _jaw: int = -1
var _yaw := CompanionSpring.new()
var _pitch := CompanionSpring.new()
var _lift := CompanionSpring.new()
var _amplitude := CompanionSpring.new()
var _ear := CompanionSpring.new()
var _tense := CompanionSpring.new()
var _slope := CompanionSpring.new()
var _roll := CompanionSpring.new()
var _tail_phase: float = 0.0
var _breath_phase: float = 0.0
var _time: float = 0.0
var _side: float = 1.0
var _micro: StringName = &""
var _micro_time: float = 0.0
var _micro_length: float = 0.0
var _twitch_in: float = 2.0
var _twitch: float = 0.0
var _twitch_ear: int = 0
var _rng := RandomNumberGenerator.new()


func setup(p_tuning: CompanionTuning, skeleton: Skeleton3D) -> void:
	tuning = p_tuning
	_rng.randomize()
	_root = skeleton.find_bone(tuning.root_bone)
	_chest = skeleton.find_bone(tuning.chest_bone)
	_jaw = skeleton.find_bone(tuning.jaw_bone)
	_look = _find(skeleton, tuning.look_bones)
	_tail = _find(skeleton, tuning.tail_bones)
	_ears = _find(skeleton, tuning.ear_bones)


## Petit geste (voir CompanionTuning.micro_gestures) ; durée (s), 0 : inconnu.
func play_micro(id: StringName) -> float:
	_micro_length = tuning.micro_gestures.get(id, 0.0)
	_micro = id if _micro_length > 0.0 else &""
	_micro_time = 0.0
	_side = -_side
	return _micro_length


func get_micro() -> StringName:
	return _micro


func _process_modification_with_delta(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or tuning == null or _root < 0 or _look.is_empty():
		return
	_time += delta
	_apply_slope(sk, delta)
	var frame: Basis = _rotation_from_rest(sk, _root)
	var micro: float = _step_micro(delta)
	_apply_breath(sk, frame, delta)
	_apply_look(sk, frame, micro, delta)
	_apply_face(sk, micro, delta)
	_apply_tail(sk, frame, delta)


# --------------------------------------------------------------------------- interne

func _apply_slope(sk: Skeleton3D, delta: float) -> void:
	var top: float = deg_to_rad(tuning.slope_max)
	var pitch: float = _slope.step(clampf(slope_pitch, -top, top), 0.09, delta)
	var roll: float = _roll.step(clampf(slope_roll, -top, top) * 0.6, 0.12, delta)
	if absf(pitch) < 0.002 and absf(roll) < 0.002:
		return
	# Autour du point au sol sous le corps : les pattes suivent la pente.
	var b := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	sk.set_bone_global_pose(_root, Transform3D(b, Vector3.ZERO) * sk.get_bone_global_pose(_root))


func _apply_breath(sk: Skeleton3D, frame: Basis, delta: float) -> void:
	var t: float = _tense.step(clampf(tension, 0.0, 1.0), 0.2, delta)
	var rate: float = lerpf(tuning.breath_rate * (1.0 + t), tuning.pant_rate, smoothstep(0.15, 0.7, exertion))
	_breath_phase = fmod(_breath_phase + rate * delta, 1.0)
	if _chest < 0:
		return
	var angle: float = sin(_breath_phase * TAU) * tuning.breath_degrees * (1.0 + exertion)
	# Très tendu, il tremble ; et il se ramasse un peu.
	angle += sin(_time * 71.0) * 0.5 * smoothstep(0.55, 1.0, t) - 3.0 * t
	_turn(sk, _chest, Quaternion(frame.x, deg_to_rad(angle)))


func _apply_look(sk: Skeleton3D, frame: Basis, micro: float, delta: float) -> void:
	var head: int = _look[_look.size() - 1]
	var pose: Transform3D = sk.get_bone_global_pose(head)
	var now: Vector2 = _angles(frame, _rotation_from_rest(sk, head) * Vector3.FORWARD)
	var goal := Vector2.ZERO
	if look_free and look_weight > 0.001 and level < 3:
		var to: Vector3 = sk.global_transform.affine_inverse() * look_point - pose.origin
		if to.length() > 0.15:
			var want: Vector2 = _angles(frame, to.normalized())
			# Derrière lui : il garde le côté où il regarde déjà.
			if absf(want.x) > deg_to_rad(150.0) and absf(_yaw.value) > 0.1:
				want.x = absf(want.x) * signf(_yaw.value)
			var top: float = deg_to_rad(tuning.look_yaw_max)
			want.x = clampf(want.x, -top, top)
			want.y = clampf(want.y, deg_to_rad(tuning.look_pitch_min), deg_to_rad(tuning.look_pitch_max))
			goal = (want - now) * clampf(look_weight, 0.0, 1.0)
	var yaw: float = _yaw.step(goal.x, tuning.look_halflife, delta)
	var pitch: float = _pitch.step(goal.y, tuning.look_halflife, delta)
	var roll: float = 0.0
	if _micro == TILT:
		roll = deg_to_rad(24.0) * micro * _side
	elif _micro == YAWN:
		pitch += deg_to_rad(14.0) * micro
	# Un aboiement hors du clip relève la tête.
	if not own_mouth and _micro == &"":
		pitch += deg_to_rad(6.0) * smoothstep(0.6, 1.0, mouth)
	for i: int in _look.size():
		var share: float = tuning.look_shares[i]
		var facing := Basis(frame.y, now.x + yaw)
		var q := Quaternion(frame.y, yaw * share) * Quaternion(facing * frame.x, pitch * share)
		if roll != 0.0 and i > 0:
			q = Quaternion(facing * frame.z, roll * 0.5) * q
		_turn(sk, _look[i], q)
	var final: Vector2 = _angles(frame, _rotation_from_rest(sk, head) * Vector3.FORWARD)
	head_yaw = rad_to_deg(final.x)
	head_pitch = rad_to_deg(final.y)
	head_position = sk.get_bone_global_pose(head).origin


## Oreilles et gueule.
func _apply_face(sk: Skeleton3D, micro: float, delta: float) -> void:
	var frame: Basis = _rotation_from_rest(sk, _look[_look.size() - 1])
	var want: float = -clampf(ears, -1.0, 1.0)
	want *= tuning.ear_back if want > 0.0 else tuning.ear_forward
	if expressive:
		want *= 0.35
	var back: float = _ear.step(want, 0.08, delta)
	_twitch_in -= delta
	if _twitch_in < 0.0:
		_twitch_in = _rng.randf_range(1.5, 7.0)
		_twitch = 1.0 if level < 3 else 0.4
		_twitch_ear = _rng.randi() % maxi(_ears.size(), 1)
	_twitch = maxf(_twitch - delta * 5.0, 0.0)
	for i: int in _ears.size():
		var extra: float = 12.0 * sin(_twitch * PI) if i == _twitch_ear else 0.0
		_turn(sk, _ears[i], Quaternion(frame.x, deg_to_rad(back + extra)))
	if _jaw < 0:
		return
	var open: float = 0.0 if own_mouth else mouth
	if mouth > 0.2 and exertion > tuning.pant_threshold and not own_mouth:
		open += 0.12 * sin(_breath_phase * TAU)
	if _micro == YAWN:
		open = maxf(open, micro * 1.25)
	if open > 0.005:
		_turn(sk, _jaw, Quaternion(frame.x, -deg_to_rad(tuning.jaw_open * open)))


func _apply_tail(sk: Skeleton3D, frame: Basis, delta: float) -> void:
	var mood: Vector3 = tuning.tail_moods.get(tail, Vector3.ZERO)
	var reduce: float = 0.3 if expressive else 1.0
	# Assis ou couché, la queue traîne au sol : elle balaie mais ne se relève guère.
	tail_lift = _lift.step(mood.x * reduce * (0.25 if level > 0 else 1.0), tuning.tail_halflife, delta)
	var amplitude: float = _amplitude.step(mood.y * reduce * (0.4 if level > 2 else 1.0), tuning.tail_halflife, delta)
	_tail_phase = fmod(_tail_phase + mood.z * delta, 1.0)
	tail_swing = amplitude * sin(_tail_phase * TAU)
	for i: int in _tail.size():
		var share: float = tuning.tail_shares[i]
		var swing: float = amplitude * sin(_tail_phase * TAU - 0.55 * i) * (0.6 if i == 0 else 0.45)
		_turn(sk, _tail[i], Quaternion(frame.y, deg_to_rad(swing)) * Quaternion(frame.x, deg_to_rad(-tail_lift * share)))


## Avance le petit geste ; enveloppe 0..1.
func _step_micro(delta: float) -> float:
	if _micro == &"":
		return 0.0
	_micro_time += delta
	if _micro_time >= _micro_length:
		_micro = &""
		return 0.0
	var k: float = _micro_time / _micro_length
	return smoothstep(0.0, 0.25, k) * smoothstep(1.0, 0.7, k)


## Lacet (vers la gauche > 0) et tangage (vers le haut > 0) d'une direction dans le repère du corps.
static func _angles(frame: Basis, dir: Vector3) -> Vector2:
	var l: Vector3 = frame.transposed() * dir
	return Vector2(atan2(-l.x, -l.z), asin(clampf(l.y, -1.0, 1.0)))


## Rotation d'un os depuis sa pose de repos (repère du squelette).
static func _rotation_from_rest(sk: Skeleton3D, bone: int) -> Basis:
	return (sk.get_bone_global_pose(bone).basis * sk.get_bone_global_rest(bone).basis.inverse()).orthonormalized()


static func _turn(sk: Skeleton3D, bone: int, q: Quaternion) -> void:
	var g: Transform3D = sk.get_bone_global_pose(bone)
	g.basis = Basis(q) * g.basis
	sk.set_bone_global_pose(bone, g)


static func _find(sk: Skeleton3D, names: Array[StringName]) -> Array[int]:
	var out: Array[int] = []
	for n: StringName in names:
		var i: int = sk.find_bone(n)
		if i < 0:
			push_warning("CompanionPoseModifier : os absent « %s »" % n)
			continue
		out.append(i)
	return out
