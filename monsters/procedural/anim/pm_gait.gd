class_name PMGait
extends RefCounted
## Pas procéduraux pilotés par phase : un cycle global avance à cadence = vitesse / foulée ; chaque
## membre porteur a sa phase dans le cycle selon le motif (alterné / trot en paires diagonales,
## onde, galop, saut). Quand sa phase repasse par zéro, le membre lève le pied et le repose devant
## (cible recalée pendant le pas). Un appui planté ne bouge jamais. Secours : un appui trop loin de
## sa place part en pas rapide planifié (jamais de téléportation, sauf corps lui-même téléporté).
## Démarches : traîne (une jambe glisse au sol), titube (durées et placements irréguliers),
## pantin (pas brusques, réservé au combo qui porte stop_motion). Réglages : PMGaitTuning.

const GA := PMGeneTable.Gait
const P := PMGeneTable.Plan

enum Pattern { ALTERNATE, WAVE, GALLOP, HOP }

## Appui posé : (index de membre, position monde, poids 0..1).
signal footfall(limb: int, world_pos: Vector3, weight: float)

var spec: PMBodySpec
var p: PMPhenotype
var tuning: PMGaitTuning
var rng := RandomNumberGenerator.new()

var planted: PackedVector3Array = []
var from: PackedVector3Array = []
var to: PackedVector3Array = []
var t: PackedFloat32Array = []             ## progression du pas en cours (0..1)
var dur: PackedFloat32Array = []           ## durée du pas en cours (s)
var stepping: Array[bool] = []
var lift: PackedFloat32Array = []          ## hauteur de levée courante par membre
var normals: PackedVector3Array = []       ## normale du sol sous chaque appui (monde)
var offsets: PackedFloat32Array = []       ## phase de chaque membre dans le cycle (0..1)
var homes: PackedVector3Array = []         ## point de contact au repos (bout du pied, au sol)
var groups: PackedInt32Array = []
var dragging: int = -1                     ## membre qui traîne (bancal)
var walking: PackedInt32Array = []         ## indices (dans spec.limbs) des membres porteurs
var pattern: int = Pattern.ALTERNATE
var base_stride: float = 0.5
var stride: float = 0.5                    ## foulée courante (m parcourus par cycle)
var duty: float = 0.6
var cycle: float = 0.0                     ## phase globale cumulée (partie fractionnaire = cycle)
var cadence: float = 0.0                   ## cycles par seconde courants
var initialized: bool = false
var puppet: bool = false                   ## pantin : pas brusques autorisés
var hop_air: float = 0.0                   ## levée moyenne (bond du corps)
var pitch_hint: float = 0.0                ## (avant levé − arrière levé) / foulée
var roll_hint: float = 0.0                 ## (droite levée − gauche levée) / foulée
## Sol non plat (jeu) : hauteur du sol sous un point monde (Vector3 -> float). Vide : sol plat
## au niveau du corps (visionneuse).
var ground: Callable

var _count: PackedInt32Array = []          ## nombre de cycles entamés par membre
var _desired: PackedVector3Array = []      ## place idéale (monde) avec avance
var _home_prev: PackedVector3Array = []
var _home_vel: PackedVector3Array = []     ## vitesse (monde, horizontale) de la place au repos
var _jitter: PackedVector3Array = []       ## titube : décalage du pas en cours
var _to_y: PackedFloat32Array = []         ## hauteur du sol visée par le pas en cours
var _probed: Array[bool] = []              ## sol re-sondé à mi-pas
var _stride_scale: float = 1.0
var _snap: float = 0.0                     ## 0 pas lissés .. 1 pas brusques
var _min_step: float = 0.1                 ## durée mini d'un pas (archétype « scuttle » compris)


func setup(body: PMBodySpec, phen: PMPhenotype, tun: PMGaitTuning = null) -> void:
	spec = body
	p = phen
	tuning = tun if tun != null else PMGaitTuning.shared()
	rng.seed = hash("pm_gait:%d" % p.genome.seed_id)
	puppet = p.has_fx(&"stop_motion") or PMGaitTuning.arch_value(p, &"stop_motion") > 0.0
	_snap = 1.0 if puppet else clampf(PMGaitTuning.arch_value(p, &"jerk_bias"), 0.0, 1.0)
	_min_step = tuning.min_step_time * (1.0 - tuning.arch_scuttle * clampf(PMGaitTuning.arch_value(p, &"scuttle"), 0.0, 1.0))
	var arch_stride: float = PMGaitTuning.arch_value(p, &"stride")
	for i: int in spec.limbs.size():
		if spec.limbs[i].walking:
			walking.append(i)
	var n: int = walking.size()
	# Tableaux compactés = valeurs (copie à l'écriture) : redimensionnés un par un.
	planted.resize(n)
	from.resize(n)
	to.resize(n)
	normals.resize(n)
	homes.resize(n)
	_desired.resize(n)
	_home_prev.resize(n)
	_home_vel.resize(n)
	_jitter.resize(n)
	t.resize(n)
	dur.resize(n)
	lift.resize(n)
	offsets.resize(n)
	_to_y.resize(n)
	groups.resize(n)
	_count.resize(n)
	for k: int in n:
		stepping.append(false)
		_probed.append(false)
		var limb: PMBodySpec.Limb = spec.limbs[walking[k]]
		groups[k] = limb.group
		normals[k] = Vector3.UP
		var tip: Vector3 = spec.tails_pos[limb.bones[2]]
		homes[k] = Vector3(tip.x, limb.home.y, tip.z)
	pattern = _pick_pattern()
	_assign_offsets()
	var reach: float = spec.limbs[walking[0]].lengths[0] + spec.limbs[walking[0]].lengths[1] if n > 0 else 0.5
	base_stride = clampf(reach * tuning.stride_reach * (arch_stride if arch_stride > 0.0 else 1.0), tuning.stride_min, tuning.stride_max)
	stride = base_stride
	duty = _duty_for(0.0)
	if (p.has_fx(&"limp") or p.gait == GA.DRAG) and n > 0:
		dragging = n - 1


func _pick_pattern() -> int:
	match p.gait:
		GA.HOP:
			return Pattern.HOP
		GA.GALLOP:
			return Pattern.GALLOP
		GA.CRAWL, GA.WRITHE, GA.GLIDE:
			return Pattern.WAVE
	if p.plan == P.CENTIPEDE:
		return Pattern.WAVE
	return Pattern.ALTERNATE


## Phase de chaque membre. Alterné : groupes du planificateur (paires diagonales = trot,
## trépied = trois temps) ; onde : de l'arrière vers l'avant, côtés opposés en contretemps ;
## galop : avant puis arrière, droite un peu en avance ; saut : tous ensemble.
func _assign_offsets() -> void:
	var n: int = walking.size()
	var group_count: int = 1
	for k: int in n:
		group_count = maxi(group_count, groups[k] + 1)
	for k: int in n:
		var limb: PMBodySpec.Limb = spec.limbs[walking[k]]
		match pattern:
			Pattern.HOP:
				offsets[k] = 0.0
			Pattern.GALLOP:
				offsets[k] = (0.0 if limb.home.z > 0.0 else 0.5) + (tuning.gallop_lead if limb.side > 0.0 else 0.0)
			Pattern.WAVE:
				var rank: int = 0
				var same_side: int = 0
				for j: int in n:
					var other: PMBodySpec.Limb = spec.limbs[walking[j]]
					if signf(other.side) != signf(limb.side):
						continue
					same_side += 1
					if other.home.z < limb.home.z:
						rank += 1  # plus en arrière : part avant moi
				var u: float = float(rank) / float(maxi(same_side, 1)) * tuning.wave_span
				offsets[k] = fposmod(-u + (0.5 if limb.side > 0.0 else 0.0), 1.0)
			_:
				offsets[k] = float(groups[k]) / float(group_count)


func _duty_for(run: float) -> float:
	match pattern:
		Pattern.HOP:
			return tuning.duty_hop
		Pattern.GALLOP:
			return tuning.duty_gallop
		Pattern.WAVE:
			return tuning.duty_wave
	return lerpf(tuning.duty_walk, tuning.duty_run, run)


## Vitesse maximale que la démarche peut suivre (m/s) ; INF sans membre porteur.
func max_speed() -> float:
	if walking.is_empty():
		return INF
	var long_stride: float = base_stride * tuning.stride_run_mult * minf(_stride_scale, 1.0)
	return long_stride * (1.0 - _duty_for(1.0)) / _min_step * tuning.speed_margin


## Point de contact au repos du membre k (espace squelette).
func home_of(k: int) -> Vector3:
	return homes[k]


## Position locale (espace squelette) de l'appui k, levée comprise.
func foot_local(k: int, inv: Transform3D) -> Vector3:
	var pos: Vector3 = support_local(k, inv)
	pos.y += lift[k]
	return pos


## Position locale de l'appui k au niveau du sol (sans la levée).
func support_local(k: int, inv: Transform3D) -> Vector3:
	var pos: Vector3 = inv * _current(k)
	if not ground.is_valid():
		pos.y = 0.0  # sol plat au niveau du corps
	return pos


## Normale du sol sous l'appui k (espace squelette), atténuée vers le haut pendant la levée.
func normal_local(k: int, inv: Transform3D) -> Vector3:
	if not ground.is_valid():
		return Vector3.UP
	var n: Vector3 = (inv.basis * normals[k]).normalized()
	if n.y < 0.5:
		return Vector3.UP  # corps retourné (plafond) : pas d'inclinaison du pied
	var w: float = 1.0 - clampf(lift[k] / maxf(stride * 0.2, 1e-3), 0.0, 1.0)
	return Vector3.UP.slerp(n, w)


func _on_ground(pos: Vector3) -> Vector3:
	if ground.is_valid():
		pos.y = float(ground.call(pos))
	return pos


func _normal_at(pos: Vector3) -> Vector3:
	if not ground.is_valid():
		return Vector3.UP
	var e: float = tuning.normal_probe
	var h0: float = float(ground.call(pos))
	var hx: float = float(ground.call(pos + Vector3.RIGHT * e))
	var hz: float = float(ground.call(pos + Vector3.BACK * e))
	return Vector3(-(hx - h0) / e, 1.0, -(hz - h0) / e).normalized()


func _current(k: int) -> Vector3:
	if not stepping[k]:
		return planted[k]
	return from[k].lerp(to[k], _ease(t[k]))


func _ease(x: float) -> float:
	var smooth: float = x * x * (3.0 - 2.0 * x)
	if _snap <= 0.0:
		return smooth
	# Pas brusques (pantin, ou penchant « jerk_bias » de l'archétype) : le pied claque et attend.
	return lerpf(smooth, clampf(x * tuning.puppet_snap, 0.0, 1.0), _snap)


func _reset(pivot: Transform3D) -> void:
	for k: int in walking.size():
		var home: Vector3 = pivot * homes[k]
		planted[k] = _on_ground(home)
		normals[k] = _normal_at(planted[k])
		stepping[k] = false
		lift[k] = 0.0
		_home_prev[k] = home
		_home_vel[k] = Vector3.ZERO
		_desired[k] = home
		_count[k] = int(floor(cycle + offsets[k]))
	initialized = true


## velocity : vitesse monde du corps (informative ; la vitesse réelle de chaque appui est mesurée) ;
## speed_scale : multiplicateur d'animation (raccourcit / allonge la foulée, borné).
func update(dt: float, pivot: Transform3D, _velocity: Vector3, speed_scale: float) -> void:
	var n: int = walking.size()
	if n == 0:
		return
	if not initialized or _too_far(pivot):
		_reset(pivot)
	_stride_scale = clampf(1.0 / maxf(speed_scale, 0.2), tuning.stride_scale_min, tuning.stride_scale_max)
	# Vitesse de chaque place idéale (marche + rotation sur place).
	var v_eff: float = 0.0
	for k: int in n:
		var home: Vector3 = pivot * homes[k]
		if dt > 0.0:
			var hv: Vector3 = (home - _home_prev[k]) / dt
			_home_vel[k] = Vector3(hv.x, 0.0, hv.z)
		_home_prev[k] = home
		v_eff = maxf(v_eff, _home_vel[k].length())
	var run: float = clampf(v_eff / (base_stride * tuning.run_cadence), 0.0, 1.0)
	duty = _duty_for(run)
	stride = base_stride * lerpf(1.0, tuning.stride_run_mult, run) * _stride_scale
	cadence = minf(v_eff / stride, (1.0 - duty) / _min_step)
	var lead_time: float = duty * 0.5 / cadence if cadence > 1e-3 else 0.0
	var settling: bool = false
	for k: int in n:
		_desired[k] = pivot * homes[k] + (_home_vel[k] * lead_time).limit_length(stride * 0.5)
		if stepping[k] or _error(k) > stride * tuning.settle_frac:
			settling = true
	if settling:
		cadence = maxf(cadence, tuning.settle_cadence)
	if cadence < 1e-3:
		cadence = 0.0
	cycle += cadence * dt
	var air: float = 0.0
	var front := Vector2.ZERO  # (somme des levées, nombre)
	var back := Vector2.ZERO
	var right := Vector2.ZERO
	var left := Vector2.ZERO
	for k: int in n:
		var c: int = int(floor(cycle + offsets[k]))
		if c != _count[k]:
			_count[k] = c
			if not stepping[k]:
				_lift_off(k, false)
		elif not stepping[k] and _error(k) > stride * tuning.emergency_frac:
			_lift_off(k, true)  # pas rapide planifié, hors cycle
		if stepping[k]:
			_advance(k, dt)
		air += lift[k]
		var limb: PMBodySpec.Limb = spec.limbs[walking[k]]
		var lk := Vector2(lift[k], 1.0)
		if limb.home.z > 0.0:
			front += lk
		else:
			back += lk
		if limb.side > 0.0:
			right += lk
		elif limb.side < 0.0:
			left += lk
	hop_air = air / float(n)
	var s: float = maxf(stride, 1e-3)
	pitch_hint = (_avg(front) - _avg(back)) / s
	roll_hint = (_avg(right) - _avg(left)) / s


func _avg(acc: Vector2) -> float:
	return acc.x / acc.y if acc.y > 0.0 else 0.0


## Distance horizontale entre l'appui planté et sa place idéale.
func _error(k: int) -> float:
	return Vector2(planted[k].x - _desired[k].x, planted[k].z - _desired[k].z).length()


func _lift_off(k: int, urgent: bool) -> void:
	if not urgent and _error(k) < stride * tuning.min_step_frac:
		return  # déjà à sa place : pas de pas inutile
	stepping[k] = true
	t[k] = 0.0
	_probed[k] = false
	from[k] = planted[k]
	var swing: float = (1.0 - duty) / maxf(cadence, 1e-3)
	dur[k] = _min_step if urgent else clampf(swing, _min_step, tuning.max_step_time)
	if k == dragging:
		dur[k] *= tuning.drag_slow
	_jitter[k] = Vector3.ZERO
	if p.gait == GA.STAGGER:
		var j: float = tuning.stagger_time_jitter
		dur[k] = maxf(dur[k] * rng.randf_range(1.0 - j, 1.0 + j), _min_step)
		var side: Vector3 = Vector3(_home_vel[k].z, 0.0, -_home_vel[k].x).normalized()
		_jitter[k] = side * rng.randf_range(-1.0, 1.0) * tuning.stagger_side_jitter * stride
	to[k] = _on_ground(_goal(k))
	_to_y[k] = to[k].y


## Cible du pas en cours : place idéale + avance pendant le reste du pas.
func _goal(k: int) -> Vector3:
	var remaining: float = dur[k] * maxf(1.0 - t[k], 0.0)
	return _desired[k] + _home_vel[k] * remaining + _jitter[k]


func _advance(k: int, dt: float) -> void:
	t[k] += dt / dur[k]
	var goal: Vector3 = _goal(k)
	var keep_y: float = to[k].y
	to[k] = to[k].lerp(goal, 1.0 - exp(-dt * tuning.retarget_rate))
	to[k].y = keep_y
	if ground.is_valid():
		if not _probed[k] and t[k] >= 0.5:
			_probed[k] = true
			_to_y[k] = float(ground.call(to[k]))
		# La hauteur visée est rejointe exactement à la fin du pas (pas de saut au posé).
		var remaining: float = maxf(dur[k] * (1.0 - t[k]), dt)
		to[k].y = move_toward(to[k].y, _to_y[k], absf(_to_y[k] - to[k].y) * minf(dt / remaining, 1.0))
	var height: float = stride * (tuning.hop_height if pattern == Pattern.HOP else tuning.step_height)
	if pattern == Pattern.GALLOP:
		height *= tuning.gallop_height_mult
	if k == dragging:
		height = 0.0
	lift[k] = sin(clampf(t[k], 0.0, 1.0) * PI) * height
	if t[k] >= 1.0:
		stepping[k] = false
		planted[k] = to[k]
		if ground.is_valid():
			planted[k].y = _to_y[k]
		normals[k] = _normal_at(planted[k])
		lift[k] = 0.0
		var weight: float = clampf(p.body_size() / 2.0, 0.15, 1.0) / sqrt(float(walking.size()) * 0.5)
		footfall.emit(walking[k], planted[k], weight if k != dragging else weight * 0.4)


## Corps téléporté (apparition, synchronisation réseau) : seul cas où les appuis sont replacés.
func _too_far(pivot: Transform3D) -> bool:
	var home: Vector3 = pivot * homes[0]
	return Vector2(planted[0].x - home.x, planted[0].z - home.z).length() > base_stride * tuning.reset_strides
