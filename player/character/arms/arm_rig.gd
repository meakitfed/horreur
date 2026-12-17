class_name ArmRig
extends SkeletonModifier3D
## Bras et mains d'un personnage, appliqué après tout le reste (animation, pieds, regard) :
##   pose animée -> port de l'objet (CarryPose, GripDef) -> action en cours (HandAction) -> IK
##   (ArmSolver) -> doigts. Chaque changement de but est fondu (ArmChannel) : jamais de saut.
## Le même modificateur sert au corps vu par les autres et aux bras en vue subjective (view) : seuls
## changent le décalage de port et le repère du regard. Repère de travail : celui du squelette
## (avant +z, droite -x) ; « look » y convertit le repère du regard (avant -z, droite +x).

const TUNING: ArmTuning = preload("res://player/character/arms/tuning.tres")
const FORWARD := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0))
## Avant du poing fermé, au-delà de la paume (m) : une main occupée touche avec le poing.
const FIST_FRONT := 0.06

var view: bool = false
## Repère du regard (monde) ; ignoré en vue subjective (le modèle est sous la caméra).
var aim := Basis.IDENTITY
var actions: HandActionPlayer
var sway := HandSway.new()
var left: ArmChannel
var right: ArmChannel
var _poses: HandPoses
var _serial: int = 0
var _look := FORWARD
var _lean: float = 0.0
## Bassin à abaisser (m) pour atteindre un point bas (corps seulement) : appliqué par PlayerAvatar.
var drop: float = 0.0
## Vue subjective : les épaules du modèle sont derrière la caméra ; pour qu'une main atteigne un point
## visé, le modèle avance de reach_shift (repère du squelette, appliqué par FirstPersonArms).
var reach_shift := Vector3.ZERO
## Avancée déjà appliquée au modèle (la mesure se fait depuis l'épaule d'origine).
var view_shift := Vector3.ZERO
var _lean_bones: Array[int] = []
var _head: int = -1
## Dernier but de la main agissante (repère du squelette) et point de la main qui doit l'atteindre
## (repère du poignet) : sert aux mesures.
var last_goal := Transform3D.IDENTITY
var last_pivot := Vector3.ZERO


static func create(sk: Skeleton3D, p_view: bool, p_actions: HandActionPlayer) -> ArmRig:
	var r := ArmRig.new()
	r.name = "ArmRig"
	r.view = p_view
	r.actions = p_actions
	r._serial = p_actions.serial
	r.left = ArmChannel.create(sk, "L")
	r.right = ArmChannel.create(sk, "R")
	r._poses = HandPoses.new(r.left.frame, r.right.frame)
	for b: String in ["Abdomen", "Torso"]:
		r._lean_bones.append(sk.find_bone(b))
	r._head = sk.find_bone("Head")
	sk.add_child(r)
	return r


func channel(is_left: bool) -> ArmChannel:
	return left if is_left else right


## Main qui mène l'action a.
func acting(a: HandAction) -> ArmChannel:
	if a.hand == HandAction.Hand.ITEM and left.role == ArmChannel.Role.SUPPORT:
		return right
	return left


func _process_modification_with_delta(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or left == null:
		return
	delta = clampf(delta, 0.0, 0.1)
	_look = FORWARD if view else (sk.global_basis.inverse() * aim).orthonormalized()
	if actions.serial != _serial:
		_serial = actions.serial
		var a: HandAction = actions.action
		var fade: float = minf(TUNING.blend_time, a.contact * 0.6) if a != null and a.contact > 0.0 else TUNING.blend_time
		left.start_blend(fade)
		if right.act > 0.0 or (a != null and (acting(a) == right or not a.other_keys.is_empty())):
			right.start_blend(fade)
	_apply_lean(sk, delta)
	_update_reach_shift(sk)
	# La main qui soutient vise l'objet tenu par l'autre : elle passe après.
	var first: ArmChannel = right if left.role == ArmChannel.Role.SUPPORT else left
	_drive(sk, first, right if first == left else left, delta)
	_drive(sk, right if first == left else left, first, delta)


func _rate(speed: float, delta: float) -> float:
	return 1.0 - exp(-speed * delta)


func _drive(sk: Skeleton3D, ch: ArmChannel, other: ArmChannel, delta: float) -> void:
	var anim: Transform3D = sk.get_bone_global_pose(ch.frame.wrist)
	var goal: Transform3D = anim
	var pivot: Vector3 = ch.frame.contact.origin
	var pose: Array[Quaternion] = []
	if ch.role == ArmChannel.Role.MAIN:
		goal = _carry_goal(sk, ch)
	elif ch.role == ArmChannel.Role.SUPPORT and other.grip != null:
		goal = sk.get_bone_global_pose(other.frame.wrist) * other.grip.item * ch.grip.palm_on_item * ch.frame.contact.affine_inverse()
	if ch.role != ArmChannel.Role.NONE:
		pose = ch.grip.fingers
	var a: HandAction = actions.action
	var keys: Array[ActionKey] = []
	if a != null:
		keys = a.keys if acting(a) == ch else a.other_keys
		if a.body_clip_only and not view:
			# Le clip anime ce bras : le port de l'objet s'efface.
			if acting(a) == ch:
				goal = anim
			keys = []
	if not keys.is_empty():
		var r: Array = _action_goal(sk, ch, other, keys, goal, pivot)
		goal = r[0]
		pivot = r[1]
		if r[2] != null:
			pose = r[2]
		if acting(a) == ch:
			last_goal = goal * Transform3D(Basis.IDENTITY, pivot)
			last_pivot = pivot
	var active: bool = ch.role != ArmChannel.Role.NONE or not keys.is_empty()
	ch.k = lerpf(ch.k, 1.0 if active else 0.0, _rate(TUNING.settle_rate, delta))
	ch.act = lerpf(ch.act, 1.0 if not keys.is_empty() else 0.0, _rate(TUNING.settle_rate, delta))
	if not active and ch.k < 0.002 and ch.blend_t >= ch.blend_len:
		ch.k = 0.0
		ch.act = 0.0
		ch.out = anim
	else:
		ch.solver.solve(sk, ch.blended(goal, delta), pivot, ch.k, TUNING)
		ch.out = sk.get_bone_global_pose(ch.frame.wrist)

	ch.has_out = true
	ch.arm = sk.get_bone_global_pose(ch.solver.shoulder).basis.inverse() * (ch.out.origin - sk.get_bone_global_pose(ch.solver.upper).origin)
	_drive_fingers(sk, ch, pose, delta)


## Poignet qui porte l'objet (prise principale).
func _carry_goal(sk: Skeleton3D, ch: ArmChannel) -> Transform3D:
	var c: CarryPose = ch.carry
	var mirror: bool = ch.is_left()
	var share: float = 1.0 if view else TUNING.body_share
	var origin: Vector3 = sk.get_bone_global_pose(ch.solver.upper).origin
	if c.centered:
		origin = (sk.get_bone_global_pose(left.solver.upper).origin + sk.get_bone_global_pose(right.solver.upper).origin) * 0.5
	var basis: Basis = _look if view else _flat_look().slerp(_look, c.pitch_follow).orthonormalized()
	var off: Vector3 = c.view_offset if view else c.body_offset
	if not c.centered:
		off.x *= ch.outward()
	var turn: Vector3 = sway.turn * share
	var rot: Basis = Basis.from_euler(turn) * CarryPose.euler(c.rotation_degrees, mirror)
	var place := Transform3D((_look if c.aim_item else basis) * rot, origin + basis * (off + sway.offset * share))
	if c.aim_item:
		return place * ch.grip.item.affine_inverse()
	return place * ch.frame.contact.affine_inverse()


## Regard ramené à l'horizontale.
func _flat_look() -> Basis:
	var f: Vector3 = -_look.z
	f.y = 0.0
	return Basis.looking_at(f.normalized(), Vector3.UP) if f.length() > 0.01 else FORWARD


## [poignet, point à respecter, doigts ou null] à l'instant présent de l'action.
func _action_goal(sk: Skeleton3D, ch: ArmChannel, other: ArmChannel, keys: Array[ActionKey], base: Transform3D, base_pivot: Vector3) -> Array:
	var s: Array = HandActionPlayer.span(keys, actions.time, actions.action.duration)
	var before: Array = _key_goal(sk, ch, other, s[0] as ActionKey, base, base_pivot)
	var after: Array = _key_goal(sk, ch, other, s[1] as ActionKey, base, base_pivot)
	var u: float = s[2]
	return [ArmChannel.mix(before[0] as Transform3D, after[0] as Transform3D, u),
		(before[1] as Vector3).lerp(after[1] as Vector3, u), after[2]]


func _key_goal(sk: Skeleton3D, ch: ArmChannel, other: ArmChannel, key: ActionKey, base: Transform3D, base_pivot: Vector3) -> Array:
	if key == null:
		return [base, base_pivot, null]
	var held: bool = ch.role == ArmChannel.Role.MAIN
	var fingers: Variant = null if held else _poses.get_pose(key.fingers, ch.is_left())
	var at: Transform3D = _anchor(sk, ch, other, key.anchor)
	var off: Vector3 = key.offset
	if key.anchor != ActionKey.Anchor.TARGET:
		off.x *= ch.outward()
	if key.anchor == ActionKey.Anchor.BASE:
		return [Transform3D(base.basis, base.origin + _look * off), base_pivot, fingers]
	at = at * Transform3D(CarryPose.euler(key.rotation_degrees, ch.is_left()), off)
	if key.part == ActionKey.Part.ITEM and held:
		var use := Transform3D(Basis.IDENTITY, ch.grip.def.use_point * ch.grip.def.scale)
		return [at * use.affine_inverse() * ch.grip.item.affine_inverse(), ch.grip.item * use.origin, fingers]
	if held and key.anchor == ActionKey.Anchor.TARGET:
		# Main occupée : elle touche avec le devant du poing.
		var fist: Transform3D = ch.frame.contact * Transform3D(Basis.IDENTITY, Vector3(-ch.frame.sign_x * 0.02, 0.0, -FIST_FRONT))
		return [at * fist.affine_inverse(), fist.origin, null]
	var style: ActionKey.Style = key.style
	if key.anchor == ActionKey.Anchor.TARGET and actions.target != null and style == ActionKey.Style.PUSH \
			and actions.target.style != ActionKey.Style.NEUTRAL:
		style = actions.target.style
		if style == ActionKey.Style.GRASP and key.fingers == ActionKey.Fingers.FLAT:
			fingers = _poses.get_pose(ActionKey.Fingers.GRASP, ch.is_left())
	var part: Transform3D = _poses.index_tip(ch.is_left()) if key.part == ActionKey.Part.INDEX else ch.frame.contact
	at.basis = at.basis * ActionKey.style_basis(style, ch.frame.sign_x)
	return [at * part.affine_inverse(), part.origin, fingers]


## Repère d'une étape (squelette).
func _anchor(sk: Skeleton3D, ch: ArmChannel, other: ArmChannel, anchor: ActionKey.Anchor) -> Transform3D:
	var shoulder: Vector3 = sk.get_bone_global_pose(ch.solver.upper).origin
	match anchor:
		ActionKey.Anchor.TARGET:
			if actions.target != null:
				return (sk.global_transform.affine_inverse() * actions.target.xf()).orthonormalized()
			return Transform3D(_look, shoulder + _look * Vector3(0.0, 0.0, -ch.solver.length()))
		ActionKey.Anchor.MOUTH:
			if view:
				var cam: Transform3D = (get_parent_node_3d().global_transform.affine_inverse() * _camera().global_transform)
				return Transform3D(_look, cam * TUNING.mouth_view)
			return Transform3D(_look, sk.get_bone_global_pose(_head) * TUNING.mouth_body)
		ActionKey.Anchor.FOREARM:
			var mid: Vector3 = (sk.get_bone_global_pose(other.solver.lower).origin + sk.get_bone_global_pose(other.frame.wrist).origin) * 0.5
			return Transform3D(_look, mid)
	return Transform3D(_look, shoulder)


## Caméra du joueur (vue subjective) : premier ancêtre Camera3D, sinon le squelette.
func _camera() -> Node3D:
	var n: Node = get_parent()
	while n != null:
		if n is Camera3D:
			return n as Camera3D
		n = n.get_parent()
	return get_parent_node_3d()


func _update_reach_shift(sk: Skeleton3D) -> void:
	reach_shift = Vector3.ZERO
	var a: HandAction = actions.action
	if not view or a == null or actions.target == null or not a.uses_target():
		return
	var ch: ArmChannel = acting(a)
	var shoulder: Vector3 = sk.get_bone_global_pose(ch.solver.upper).origin - view_shift
	var d: Vector3 = sk.global_transform.affine_inverse() * actions.target.xf().origin - shoulder
	var reach: float = (ch.solver.length() + ch.frame.contact.origin.y) * TUNING.view_reach
	if d.length() > reach:
		reach_shift = d - d.normalized() * reach


## Buste penché vers une cible hors de portée (corps seulement) ; la tête garde son regard.
func _apply_lean(sk: Skeleton3D, delta: float) -> void:
	if view:
		return
	var want: float = 0.0
	var want_drop: float = 0.0
	var dir: Vector3 = _flat_look() * Vector3.FORWARD
	var a: HandAction = actions.action
	if a != null and actions.target != null and a.uses_target():
		var ch: ArmChannel = acting(a)
		var d: Vector3 = sk.global_transform.affine_inverse() * actions.target.xf().origin - sk.get_bone_global_pose(ch.solver.upper).origin
		d.y -= drop  # Manque mesuré debout : le buste et les genoux ne se poursuivent pas.
		var reach: float = ch.solver.length() + ch.frame.contact.origin.y
		var missing: float = maxf(d.length() - reach * 0.95, 0.0)
		var fade: float = smoothstep(a.duration, a.contact, actions.time) if a.loop_to <= 0.0 else 1.0
		want = clampf(missing / (reach * 0.6), 0.0, 1.0) * deg_to_rad(a.max_lean) * fade
		want_drop = clampf(missing * maxf(-d.normalized().y, 0.0), 0.0, a.max_drop) * fade
	_lean = lerpf(_lean, want, _rate(TUNING.settle_rate, delta))
	drop = lerpf(drop, want_drop, _rate(TUNING.settle_rate, delta))
	if _lean < 0.0005:
		_lean = 0.0
		return
	var axis: Vector3 = Vector3.UP.cross(dir).normalized()
	var head: Transform3D = sk.get_bone_global_pose(_head)
	for b: int in _lean_bones:
		var g: Transform3D = sk.get_bone_global_pose(b)
		sk.set_bone_global_pose(b, Transform3D(Basis(axis, _lean / _lean_bones.size()) * g.basis, g.origin))
	sk.set_bone_global_pose(_head, Transform3D(head.basis, sk.get_bone_global_pose(_head).origin))


func _drive_fingers(sk: Skeleton3D, ch: ArmChannel, pose: Array[Quaternion], delta: float) -> void:
	var f: HandFrame = ch.frame
	if pose.is_empty() and ch.fingers.is_empty():
		return
	var start: bool = ch.fingers.is_empty()
	if start:
		ch.fingers.resize(HandFrame.COUNT)
	var w: float = _rate(TUNING.finger_rate, delta)
	var far: float = 0.0
	for i: int in HandFrame.COUNT:
		var anim: Quaternion = sk.get_bone_pose_rotation(f.bones[i])
		if start:
			ch.fingers[i] = anim
		var goal: Quaternion = anim if pose.is_empty() else pose[i]
		ch.fingers[i] = ch.fingers[i].slerp(goal, w)
		far = maxf(far, ch.fingers[i].angle_to(goal))
		sk.set_bone_pose_rotation(f.bones[i], ch.fingers[i])
	if pose.is_empty() and far < 0.01:
		ch.fingers.clear()
