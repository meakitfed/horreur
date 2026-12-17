extends RefCounted
## Mesures de la locomotion (test_locomotion) : un corps témoin déplacé à la main, dont on relève à
## chaque image, après le placement des jambes, le glissement des pieds posés, leur écart au sol, le
## décollement cheville / tibia et la plus grande rotation d'un os en une image.

## Un point de la semelle plus bas que ça touche le sol (m).
var contact: float = 0.006

var holder := CharacterBody3D.new()
var model: CharacterModel
var rig: FootRig


## Hauteur réelle du sol : (point du monde) -> y.
var ground: Callable = func(_p: Vector3) -> float: return 0.0
## Glissement (m) de chaque appui terminé.
var slips: Array[float] = []
var worst_gap: float = 0.0
var worst_sink: float = 0.0
var worst_float: float = 0.0
var worst_turn: float = 0.0
var worst_bone: String = ""
## Images relevées, et celle du pire saut de pose.
var frames: int = 0
var worst_at: int = 0
var float_info: String = ""
var sink_info: String = ""
## Appelé à chaque rotation de plus de 20° en une image (diagnostic).
var on_jump: Callable
var on_slip: Callable
var _slip: Array[float] = [0.0, 0.0]
var _down: Array[bool] = [false, false]
var _since: Array[int] = [0, 0]
var _last: Array = [[], []]
var _pose: Array[Quaternion] = []


func _init(index: int, at: Vector3) -> void:
	model = CharacterModel.create(index)
	holder.add_child(model)
	holder.position = at
	rig = FootRig.create(model.skeleton)


func clear() -> void:
	slips.clear()
	worst_gap = 0.0
	worst_sink = 0.0
	worst_float = 0.0
	float_info = ""
	sink_info = ""
	worst_turn = 0.0
	frames = 0
	_slip = [0.0, 0.0]
	_down = [false, false]
	_since = [0, 0]
	_last = [[], []]


func worst_slip() -> float:
	var m: float = 0.0
	for s: float in slips:
		m = maxf(m, s)
	return m


func mean_slip() -> float:
	var m: float = 0.0
	for s: float in slips:
		m += s / slips.size()
	return m


## Relève la pose affichée. planted : pied réputé posé (écart au sol mesuré), ou tableau vide.
func sample(planted: Array[bool] = []) -> void:
	var sk: Skeleton3D = model.skeleton
	var world: Transform3D = sk.global_transform
	for s: int in 2:
		var foot: Transform3D = sk.get_bone_global_pose(rig.foot[s])
		var shin: Transform3D = sk.get_bone_global_pose(rig.shin[s])
		worst_gap = maxf(worst_gap, (shin * Vector3(0.0, rig.shin_len[s], 0.0)).distance_to(foot.origin))
		var rel: Basis = foot.basis.orthonormalized() * rig.flat[s].inverse()
		var pts: Array[Vector3] = [world * (foot.origin + rel * rig.heel[s]), world * (foot.origin + rel * rig.ball[s])]
		var heights: Array[float] = []
		for p: Vector3 in pts:
			heights.append(p.y - float(ground.call(p)))
		_track_slip(s, pts, heights)
		if -minf(heights[0], heights[1]) > worst_sink:
			worst_sink = -minf(heights[0], heights[1])
			sink_info = "pied %d posé %s talon %.3f plante %.3f image %d" % [s, planted[s] if not planted.is_empty() else false, heights[0], heights[1], frames]
		if not planted.is_empty() and planted[s] and minf(heights[0], heights[1]) > worst_float:
			worst_float = minf(heights[0], heights[1])
			float_info = "pied %d talon %s %.3f plante %s %.3f image %d" % [s, pts[0], heights[0], pts[1], heights[1], frames]
	_track_turns(sk)
	frames += 1


## Déplacement horizontal des points de la semelle restés au sol d'une image à l'autre.
func _track_slip(s: int, pts: Array[Vector3], heights: Array[float]) -> void:
	var moved: float = INF
	var old: Array = _last[s]
	if not old.is_empty():
		for i: int in 2:
			if heights[i] < contact and float(old[1][i]) < contact:
				var d: Vector3 = pts[i] - (old[0][i] as Vector3)
				moved = minf(moved, Vector2(d.x, d.z).length())
	if is_finite(moved):
		_slip[s] += moved
		_since[s] += 1
		_down[s] = true
	elif _down[s]:
		if _since[s] > 8:
			slips.append(_slip[s])
			if _slip[s] > 0.02 and on_slip.is_valid():
				on_slip.call(s, _slip[s], _since[s])
		_slip[s] = 0.0
		_since[s] = 0
		_down[s] = false
	_last[s] = [pts, heights]


func _track_turns(sk: Skeleton3D) -> void:
	var now: Array[Quaternion] = []
	for b: int in sk.get_bone_count():
		now.append(sk.get_bone_pose_rotation(b))
	if _pose.size() == now.size():
		for b: int in now.size():
			var a: float = rad_to_deg(_pose[b].angle_to(now[b]))
			if a > worst_turn:
				worst_turn = a
				worst_bone = sk.get_bone_name(b)
				worst_at = frames
			if a > 20.0 and on_jump.is_valid():
				on_jump.call(sk.get_bone_name(b), a)
	_pose = now
