class_name PMGait
extends RefCounted
## Pas procéduraux : chaque membre porteur garde son appui planté dans le monde et le déplace
## quand il s'éloigne trop de sa position idéale ; les groupes de pas alternent.
## Démarches : sautille (tous ensemble), traîne (une jambe glisse au sol), titube (seuils
## irréguliers), galope (avant / arrière), saccades (pas brusques).

const GA := PMGeneTable.Gait

## Appui posé : (index de membre, position monde, poids 0..1).
signal footfall(limb: int, world_pos: Vector3, weight: float)

var spec: PMBodySpec
var p: PMPhenotype
var rng := RandomNumberGenerator.new()

var planted: PackedVector3Array = []
var from: PackedVector3Array = []
var to: PackedVector3Array = []
var t: PackedFloat32Array = []
var stepping: Array[bool] = []
var lift: PackedFloat32Array = []        ## hauteur de levée courante par membre
var groups: PackedInt32Array = []
var dragging: int = -1                   ## membre qui traîne (bancal)
var walking: PackedInt32Array = []       ## indices (dans spec.limbs) des membres porteurs
var stride: float = 0.5
var initialized: bool = false
var hop_air: float = 0.0                 ## sautille : levée moyenne (pour le bond du corps)
## Sol non plat (jeu) : hauteur du sol sous un point monde (Vector3 -> float). Vide : sol plat
## au niveau du corps (visionneuse).
var ground: Callable


func setup(body: PMBodySpec, phen: PMPhenotype) -> void:
	spec = body
	p = phen
	rng.seed = hash("pm_gait:%d" % p.genome.seed_id)
	for i: int in spec.limbs.size():
		if spec.limbs[i].walking:
			walking.append(i)
	var n: int = walking.size()
	planted.resize(n)
	from.resize(n)
	to.resize(n)
	t.resize(n)
	lift.resize(n)
	groups.resize(n)
	for k: int in n:
		stepping.append(false)
		var limb: PMBodySpec.Limb = spec.limbs[walking[k]]
		groups[k] = limb.group
		if p.gait == GA.HOP:
			groups[k] = 0
		elif p.gait == GA.GALLOP:
			groups[k] = 0 if limb.home.z > 0.0 else 1
	var reach: float = spec.limbs[walking[0]].lengths[0] + spec.limbs[walking[0]].lengths[1] if n > 0 else 0.5
	stride = clampf(reach * 0.55, 0.12, 1.4)
	if (p.has_fx(&"limp") or p.gait == GA.DRAG) and n > 0:
		dragging = n - 1


## Position locale (espace squelette) de l'appui k, levée comprise.
func foot_local(k: int, inv: Transform3D) -> Vector3:
	var pos: Vector3 = inv * _current(k)
	if ground.is_valid():
		pos.y += lift[k]  # appui à la hauteur du sol réel
	else:
		pos.y = lift[k]
	return pos


## Appui posé au sol réel (si le monde en a un).
func _on_ground(pos: Vector3) -> Vector3:
	if ground.is_valid():
		pos.y = float(ground.call(pos))
	return pos


func _current(k: int) -> Vector3:
	if not stepping[k]:
		return planted[k]
	var e: float = _ease(t[k])
	return from[k].lerp(to[k], e)


func _ease(x: float) -> float:
	if p.jerk > 0.5:
		return clampf(x * 1.6, 0.0, 1.0)  # pas brusques : le pied claque et attend
	return x * x * (3.0 - 2.0 * x)


## velocity : vitesse monde du corps ; speed_scale : multiplicateur d'animation.
func update(dt: float, pivot: Transform3D, velocity: Vector3, speed_scale: float) -> void:
	var n: int = walking.size()
	if n == 0:
		return
	var speed: float = velocity.length()
	var step_time: float = clampf(stride / maxf(speed, 0.35) * 0.55, 0.09, 0.65) / maxf(speed_scale, 0.2)
	if p.gait == GA.HOP:
		step_time = maxf(step_time, 0.28)
	var lead: Vector3 = velocity * step_time * 0.6
	if not initialized or _too_far(pivot):
		for k: int in n:
			planted[k] = _on_ground(pivot * spec.limbs[walking[k]].home)
			stepping[k] = false
			lift[k] = 0.0
		initialized = true
	var air: float = 0.0
	for k: int in n:
		var limb: PMBodySpec.Limb = spec.limbs[walking[k]]
		var desired: Vector3 = pivot * limb.home + lead
		if stepping[k]:
			var dur: float = step_time * (1.8 if k == dragging else 1.0)
			t[k] += dt / dur
			var keep_y: float = to[k].y
			to[k] = to[k].lerp(desired + lead * 0.5, minf(dt * 4.0, 1.0))
			if ground.is_valid():
				to[k].y = keep_y
			var height: float = stride * (0.35 if p.gait != GA.HOP else 0.6) * (0.0 if k == dragging else 1.0)
			if p.gait == GA.GALLOP:
				height *= 1.4
			lift[k] = sin(clampf(t[k], 0.0, 1.0) * PI) * height
			air += lift[k]
			if t[k] >= 1.0:
				stepping[k] = false
				planted[k] = _on_ground(to[k])
				lift[k] = 0.0
				var weight: float = clampf(p.body_size() / 2.0, 0.15, 1.0) / sqrt(float(n) * 0.5)
				footfall.emit(walking[k], planted[k], weight if k != dragging else weight * 0.4)
			continue
		var err: float = planted[k].distance_to(desired)
		if ground.is_valid():
			err = Vector2(planted[k].x - desired.x, planted[k].z - desired.z).length()
		var threshold: float = stride * (0.5 if speed > 0.1 else 0.18)
		if p.gait == GA.STAGGER:
			threshold *= rng.randf_range(0.5, 1.6)
		if err > threshold and (_can_step(k) or err > stride * 1.1):
			stepping[k] = true
			t[k] = 0.0
			from[k] = planted[k]
			to[k] = _on_ground(desired + lead * 0.5)
	hop_air = air / float(n)


func _can_step(k: int) -> bool:
	for j: int in walking.size():
		if j != k and stepping[j] and groups[j] != groups[k]:
			return false
		if p.gait == GA.HOP and j != k and stepping[j] and t[j] > 0.15:
			return false  # sautille : tous partent ensemble, pas en retard
	return true


func _too_far(pivot: Transform3D) -> bool:
	return planted[0].distance_to(pivot * spec.limbs[walking[0]].home) > stride * 6.0
