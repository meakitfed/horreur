class_name FingerFit
extends RefCounted
## Referme les doigts sur un objet : chaque phalange plie jusqu'à ce que le doigt (elle et ce qui la
## suit) touche la forme ou la paume, au millimètre près ; le pouce cherche la face opposée. Calculé une seule fois par prise (GripLibrary garde le résultat).

## Pli maximal de chaque phalange (radians), et extension maximale (contre une surface plate).
const LIMITS: Array[float] = [1.45, 1.7, 1.1]
const EXTEND := -0.45
## Pulpe du doigt : part de la dernière phalange.
const PAD := 0.6
const STEP := 0.05
const OPPOSE: Array[float] = [-0.4, -0.15, 0.1, 0.35, 0.6, 0.9, 1.2]
const SPREAD: Array[float] = [-0.5, -0.25, 0.0, 0.25, 0.5]
const BENDS: Array[float] = [-0.3, 0.0, 0.35, 0.7, 1.05]


## Pose des doigts autour de shape ; to_item : repère du poignet -> repère de l'objet.
static func palm(frame: HandFrame, shape: GripShape, to_item: Transform3D) -> Array[Quaternion]:
	var pose: Array[Quaternion] = frame.rest_pose()
	for f: int in 4:
		curl(frame, pose, f, shape, to_item)
	_fit_thumb(frame, pose, shape, to_item)
	return pose


## Plie le doigt f (0..3) phalange par phalange jusqu'au contact.
static func curl(frame: HandFrame, pose: Array[Quaternion], f: int, shape: GripShape, to_item: Transform3D) -> void:
	for j: int in 3:
		var i: int = f * 4 + 1 + j
		var a: float = EXTEND
		while a < LIMITS[j]:
			pose[i] = frame.bend(i, a + STEP)
			if _touches(frame, pose, f, j, shape, to_item):
				# Affine entre a (libre) et a + STEP (contact).
				var hi: float = a + STEP
				for k: int in 5:
					var mid: float = (a + hi) * 0.5
					pose[i] = frame.bend(i, mid)
					if _touches(frame, pose, f, j, shape, to_item):
						hi = mid
					else:
						a = mid
				break
			a += STEP
		pose[i] = frame.bend(i, a)


static func _touches(frame: HandFrame, pose: Array[Quaternion], finger: int, phalanx: int, shape: GripShape, to_item: Transform3D) -> bool:
	var pts: Array[Vector3] = frame.joints(pose, finger)
	for s: int in range(phalanx, pts.size() - 1):
		for k: int in [1, 2, 3]:
			var p: Vector3 = pts[s].lerp(pts[s + 1], k / 3.0)
			if shape.distance(to_item * p) < HandFrame.FINGER_RADIUS:
				return true
			# Ne rentre pas dans la paume.
			if p.y < frame.contact.origin.y + 0.01 and p.z > frame.contact.origin.z - HandFrame.FINGER_RADIUS * 0.8:
				return true
	return false


static func _fit_thumb(frame: HandFrame, pose: Array[Quaternion], shape: GripShape, to_item: Transform3D) -> void:
	# But : sur l'objet, en face de la base de l'index.
	var goal: Vector3 = frame.contact * (frame.palm * 0.03 + Vector3(0.0, 0.03, 0.0))
	var best: float = INF
	var choice: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for o: float in OPPOSE:
		for s: float in SPREAD:
			for b2: float in BENDS:
				for b3: float in BENDS:
					frame.set_thumb(pose, o, s, b2, b3)
					var cost: float = _thumb_cost(frame, pose, shape, to_item, goal) + 0.002 * (absf(s) + b2 + b3)
					if cost < best:
						best = cost
						choice = [o, s, b2, b3]
	frame.set_thumb(pose, choice[0], choice[1], choice[2], choice[3])


static func _thumb_cost(frame: HandFrame, pose: Array[Quaternion], shape: GripShape, to_item: Transform3D, goal: Vector3) -> float:
	var pts: Array[Vector3] = frame.joints(pose, 4)
	var d: float = shape.distance(to_item * pts[3]) - HandFrame.FINGER_RADIUS
	var cost: float = absf(d) + 0.1 * pts[3].distance_to(goal)
	for i: int in pts.size() - 1:
		for k: int in [1, 2, 3]:
			var p: Vector3 = pts[i].lerp(pts[i + 1], k / 3.0)
			cost += 20.0 * maxf(HandFrame.FINGER_RADIUS * 0.8 - shape.distance(to_item * p), 0.0)
	return cost


## Pulpe d'un doigt (repère du poignet) : avant le bout, côté paume.
static func _pad(frame: HandFrame, pose: Array[Quaternion], finger: int) -> Vector3:
	var pts: Array[Vector3] = frame.joints(pose, finger)
	return pts[pts.size() - 2].lerp(pts[pts.size() - 1], PAD)


## Pince pouce-index sur un objet d'épaisseur thickness : renvoie [pose, point de la pince (poignet)].
static func pinch(frame: HandFrame, thickness: float) -> Array:
	var pose: Array[Quaternion] = frame.curled(Vector3(0.75, 0.75, 0.35), Vector3(1.0, 1.1, 0.6), Vector3.ZERO)
	var gap: float = thickness + 2.0 * HandFrame.FINGER_RADIUS
	var best: float = INF
	var choice: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	for k: int in 7:
		var idx: float = 0.4 + 0.15 * k
		pose[1] = frame.bend(1, idx)
		var tip: Vector3 = _pad(frame, pose, 0)
		for o: float in [0.2, 0.4, 0.6, 0.8, 1.0, 1.2]:
			for s: float in SPREAD:
				for b2: float in BENDS:
					for b3: float in [0.0, 0.3, 0.6]:
						frame.set_thumb(pose, o, s, b2, b3)
						var cost: float = absf(_pad(frame, pose, 4).distance_to(tip) - gap)
						if cost < best:
							best = cost
							choice = [idx, o, s, b2, b3]
	pose[1] = frame.bend(1, choice[0])
	frame.set_thumb(pose, choice[1], choice[2], choice[3], choice[4])
	return [pose, (_pad(frame, pose, 0) + _pad(frame, pose, 4)) * 0.5]
