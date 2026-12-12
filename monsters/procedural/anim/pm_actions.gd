class_name PMActions
extends RefCounted
## Couche de gestes par-dessus la locomotion : attaque, cri, idles étranges, tics.
## Chaque image, update() remet les canaux à zéro puis les remplit ; les modules de pose les lisent.

const ID := PMGeneTable.Idle

const DURATIONS: Dictionary = {
	&"attack": 1.1, &"scream": 1.4, &"scratch": 2.6, &"sway": 3.5, &"ceiling": 3.2, &"tilt": 2.2,
	&"chew": 2.4, &"count": 3.0, &"sniff": 3.0, &"flinch": 0.5, &"cower": 2.0, &"dispute": 1.8,
}
const IDLES: Array[StringName] = [&"scratch", &"sway", &"ceiling", &"tilt", &"chew", &"count", &"sniff"]

var p: PMPhenotype
var rng := RandomNumberGenerator.new()
var current: StringName = &""
var time: float = 0.0
var duration: float = 0.0

# Canaux (0..1 sauf mention).
var lunge: float = 0.0          ## projection du corps vers l'avant
var rear: float = 0.0           ## se cabre / se redresse
var crouch: float = 0.0         ## se tasse
var jaw: float = 0.0            ## ouverture de mâchoire ajoutée
var reach: float = 0.0          ## bras tendus vers la cible
var scratch: float = 0.0        ## une main vers la tête
var count: float = 0.0          ## une main devant le visage
var look_up: float = 0.0
var sniff: float = 0.0
var head_roll: float = 0.0      ## radians
var sway: float = 0.0           ## radians de roulis
var dispute: float = 0.0        ## têtes qui se tournent l'une vers l'autre
var mouths: float = 0.0         ## ouverture des bouches du corps
# Tics : décalage de tête (lacet, tangage) qui retombe vite.
var tic_yaw: float = 0.0
var tic_pitch: float = 0.0
var tic_body: float = 0.0

var _tic_timer: float = 1.0
var _idle_timer: float = 3.0


func setup(phen: PMPhenotype) -> void:
	p = phen
	rng.seed = hash("pm_actions:%d" % p.genome.seed_id)
	_tic_timer = _next_tic()
	_idle_timer = rng.randf_range(2.0, 5.0)


func play(action: StringName) -> void:
	current = action
	time = 0.0
	duration = float(DURATIONS.get(action, 1.0))


func is_busy() -> bool:
	return current != &""


## Idle favori (gène), parfois un autre.
func pick_idle() -> StringName:
	if rng.randf() < 0.65:
		return IDLES[p.idle_style]
	return IDLES[rng.randi_range(0, IDLES.size() - 1)]


func update(dt: float, idle: bool) -> void:
	lunge = 0.0
	rear = 0.0
	crouch = 0.0
	jaw = 0.0
	reach = 0.0
	scratch = 0.0
	count = 0.0
	look_up = 0.0
	sniff = 0.0
	head_roll = 0.0
	sway = 0.0
	dispute = 0.0
	mouths = 0.0
	_update_tics(dt)
	if current == &"" and idle:
		_idle_timer -= dt
		if _idle_timer <= 0.0:
			play(pick_idle())
			_idle_timer = rng.randf_range(3.0, 8.0)
	if current == &"" and p.has_fx(&"heads_dispute") and rng.randf() < dt * 0.12:
		play(&"dispute")
	if current == &"":
		return
	time += dt
	var u: float = clampf(time / duration, 0.0, 1.0)
	var env: float = sin(u * PI)  # entrée / sortie douce
	match current:
		&"attack":
			# Armer (0..0.35), frapper (0.35..0.6), revenir.
			rear = smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.3, 0.45, u))
			lunge = smoothstep(0.32, 0.45, u) * (1.0 - smoothstep(0.65, 1.0, u))
			reach = smoothstep(0.25, 0.42, u) * (1.0 - smoothstep(0.7, 1.0, u))
			jaw = smoothstep(0.15, 0.4, u) * (1.0 - smoothstep(0.75, 1.0, u))
			mouths = jaw
		&"scream":
			rear = env * 0.8
			jaw = smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.85, 1.0, u))
			mouths = jaw
			head_roll = sin(time * 30.0) * 0.08 * env
		&"scratch":
			scratch = env
			head_roll = 0.25 * env
		&"sway":
			sway = sin(time * 2.2) * 0.22 * env
		&"ceiling":
			look_up = env
			jaw = 0.35 * env
		&"tilt":
			var dir: float = 1.0 if int(time * 1.5) % 2 == 0 else -1.0
			head_roll = 0.75 * env * dir
		&"chew":
			jaw = (sin(time * 11.0) * 0.5 + 0.5) * 0.45 * env
		&"count":
			count = env
			tic_pitch += sin(time * 9.0) * 0.004
		&"sniff":
			sniff = env
			crouch = 0.4 * env
		&"flinch":
			crouch = env
			tic_body = env * 0.5
		&"cower":
			crouch = env
			count = env  # bras devant le visage
		&"dispute":
			dispute = env
			jaw = (sin(time * 14.0) * 0.5 + 0.5) * env
	if time >= duration:
		current = &""


func _next_tic() -> float:
	if p.tic_rate < 0.02:
		return 1e9
	return rng.randf_range(0.4, 2.0) / p.tic_rate


func _update_tics(dt: float) -> void:
	var decay: float = exp(-dt * 9.0)
	tic_yaw *= decay
	tic_pitch *= decay
	tic_body *= decay
	_tic_timer -= dt
	if _tic_timer <= 0.0:
		_tic_timer = _next_tic()
		tic_yaw += rng.randf_range(-0.9, 0.9)
		tic_pitch += rng.randf_range(-0.5, 0.5)
		tic_body += rng.randf_range(0.2, 0.6)
