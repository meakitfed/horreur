class_name LightingBudget
extends RefCounted
## Budget global des lumières de toutes les maisons chargées : seules les MAX_ACTIVE sources
## allumées les plus proches de la caméra (à moins de ACTIVE_DISTANCE) sont actives ; parmi elles,
## au plus MAX_SHADOWS portent une ombre (SHADOWS_PER_HOUSE par maison, à moins de
## SHADOW_DISTANCE), les plus proches d'abord (une source proche sans ombre traverse les murs
## sous les yeux du joueur), la priorité du luminaire départageant. Réévalué tous les INTERVAL s par le
## premier LightingRuntime qui tourne dans l'image, et tout de suite quand un circuit change.

const MAX_ACTIVE := 16
const MAX_SHADOWS := 6
const SHADOWS_PER_HOUSE := 4
const ACTIVE_DISTANCE := 40.0
const SHADOW_DISTANCE := 18.0
const INTERVAL := 0.2

static var _runtimes: Array[LightingRuntime] = []
static var _frame: int = -1
static var _timer: float = 0.0
## Dernier décompte (tests, mesures) : sources actives et ombrées.
static var active_count: int = 0
static var shadow_count: int = 0


static func register(rt: LightingRuntime) -> void:
	if not _runtimes.has(rt):
		_runtimes.append(rt)


static func unregister(rt: LightingRuntime) -> void:
	_runtimes.erase(rt)


## Appelé par chaque runtime à chaque image : une seule réévaluation par image et par intervalle.
static func tick(rt: LightingRuntime, delta: float) -> void:
	var f: int = Engine.get_process_frames()
	if f == _frame:
		return
	_frame = f
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = INTERVAL
	update(rt)


## Réévalue les sources autorisées et les ombres.
static func update(from: Node) -> void:
	var eye: Variant = null
	if from != null and from.is_inside_tree():
		var cam: Camera3D = from.get_viewport().get_camera_3d()
		if cam != null:
			eye = cam.global_position
	var cands: Array[Array] = [] ## [distance, priorité, runtime, rig, indice]
	for rt: LightingRuntime in _runtimes:
		if not is_instance_valid(rt) or not rt.is_inside_tree():
			continue
		for rig: LightingRuntime.Rig in rt.rigs:
			rig.reset_budget()
			if not rig.wants_light():
				continue
			for i: int in rig.lights.size():
				var l: OmniLight3D = rig.lights[i]
				var d: float = 0.0 if eye == null else l.global_position.distance_to(eye)
				cands.append([d, rig.priority[i], rt, rig, i])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]) if float(a[0]) != float(b[0]) else float(a[1]) > float(b[1]))
	var allowed: Array[Array] = []
	for c: Array in cands:
		if allowed.size() >= MAX_ACTIVE or float(c[0]) > ACTIVE_DISTANCE:
			break
		(c[3] as LightingRuntime.Rig).allowed[c[4]] = true
		allowed.append(c)
	# Ombres : distance d'abord (par tranches de 2 m), puis priorité.
	var by_prio: Array[Array] = allowed.duplicate()
	by_prio.sort_custom(func(a: Array, b: Array) -> bool:
		var ba: int = floori(float(a[0]) / 2.0)
		var bb: int = floori(float(b[0]) / 2.0)
		return ba < bb if ba != bb else float(a[1]) > float(b[1]))
	var per_house: Dictionary = {}
	var shadows: int = 0
	for c: Array in by_prio:
		if shadows >= MAX_SHADOWS:
			break
		var rt: LightingRuntime = c[2]
		if float(c[1]) <= 0.0 or float(c[0]) > SHADOW_DISTANCE or int(per_house.get(rt, 0)) >= SHADOWS_PER_HOUSE:
			continue
		(c[3] as LightingRuntime.Rig).shadow[c[4]] = true
		per_house[rt] = int(per_house.get(rt, 0)) + 1
		shadows += 1
	active_count = allowed.size()
	shadow_count = shadows
	for rt: LightingRuntime in _runtimes:
		if is_instance_valid(rt) and rt.is_inside_tree():
			rt.apply_budget()
