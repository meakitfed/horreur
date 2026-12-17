class_name HandPoses
extends RefCounted
## Poses de doigts des actions (ActionKey.Fingers), calculées une fois par squelette.

## Plis [index, autres doigts, pouce (opposition, pli, pli)] en radians.
const CURLS: Dictionary[ActionKey.Fingers, Array] = {
	ActionKey.Fingers.OPEN: [Vector3(0.15, 0.25, 0.15), Vector3(0.2, 0.3, 0.2), Vector3(0.1, 0.1, 0.1)],
	ActionKey.Fingers.FLAT: [Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0)],
	ActionKey.Fingers.POINT: [Vector3(0.05, 0.05, 0.0), Vector3(1.3, 1.5, 0.9), Vector3(0.8, 0.5, 0.5)],
	ActionKey.Fingers.FIST: [Vector3(1.35, 1.55, 0.9), Vector3(1.35, 1.55, 0.9), Vector3(0.9, 0.5, 0.5)],
}
## Poignée de porte type (m).
const HANDLE_RADIUS := 0.011

var _sets: Array[Dictionary] = [{}, {}]
var _tips: Array[Transform3D] = []


func _init(left: HandFrame, right: HandFrame) -> void:
	for side: int in 2:
		var f: HandFrame = left if side == 0 else right
		for k: ActionKey.Fingers in CURLS:
			var c: Array = CURLS[k]
			_sets[side][k] = f.curled(c[0] as Vector3, c[1] as Vector3, c[2] as Vector3)
		var d := GripDef.new()
		_sets[side][ActionKey.Fingers.GRASP] = GripLibrary.resolve("poignee", d, GripShape.cylinder(HANDLE_RADIUS, 0.14), f).fingers
		_tips.append(f.index_tip(_sets[side][ActionKey.Fingers.POINT] as Array[Quaternion]))


## Pose (null : garder l'animation ou la prise en cours).
func get_pose(k: ActionKey.Fingers, is_left: bool) -> Variant:
	return _sets[0 if is_left else 1].get(k)


## Bout de l'index tendu (poignet -> bout).
func index_tip(is_left: bool) -> Transform3D:
	return _tips[0 if is_left else 1]
