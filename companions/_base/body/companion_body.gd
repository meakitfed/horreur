class_name CompanionBody
extends Node
## Façade du corps d'un compagnon : seule façon pour un comportement d'agir. Enfant du CharacterBody3D ;
## frères attendus : « NavAgent » (NavigationAgent3D) et « Model » (scène du modèle).
## Assemble CompanionMover (déplacement), CompanionAnimator, CompanionPoseModifier et CompanionVoice.
## Réseau : chez les autres joueurs, mettre remote à vrai et poser le corps (position, lacet) ; la marche,
## la pente et le souffle s'en déduisent. État à recopier : snapshot() / apply_snapshot() ; à envoyer en
## fiable : les signaux gestured et spoke (à rejouer par play() et speak()).

## Un geste demandé par play() commence (identifiant du jeu) ; ceux de la voix sont refaits par speak().
signal gestured(id: StringName)
## Un son demandé par speak() part ; noise : rayon (m) entendu par les monstres.
signal spoke(sound: StringName, noise: float)
## On vient de le faire taire (hush).
signal hushed

const SLOPE_CHECK := 0.05
const LOD_CHECK := 0.25
## Au-delà (m), un corps distant a été téléporté : pas de vitesse à en tirer.
const JUMP := 3.0
## Hauteur (m) gagnée d'un coup que le modèle rattrape en douceur (marche, perron) ; au-delà, il saute.
const CLIMB := 1.3

@export var tuning: CompanionTuning

## Corps posé par le réseau : aucun déplacement ici.
var remote: bool = false
## Boite (blessé) : allure et vitesse.
var limping: bool = false

var root: CharacterBody3D
var mover: CompanionMover
var animator: CompanionAnimator
var voice: CompanionVoice
var modifier: CompanionPoseModifier
var skeleton: Skeleton3D
## Essoufflement 0..1 : monte au galop, retombe lentement.
var exertion: float = 0.0
## Coût (µs) de la dernière image physique, pour les mesures.
var usec: int = 0

var _model: Node3D
var _crawling: bool = false
var _speed: float = 0.0
var _turn: float = 0.0
var _last_position := Vector3.ZERO
var _last_yaw: float = 0.0
var _shown_y: float = 0.0
var _slope_in: float = 0.0
var _lod_in: float = 0.0
var _voice_gesture: bool = false
var _noise_at: Dictionary[StringName, float] = {}
var _clock: float = 0.0


func _ready() -> void:
	root = get_parent() as CharacterBody3D
	_model = root.get_node(^"Model") as Node3D
	mover = CompanionMover.new(root, root.get_node(^"NavAgent") as NavigationAgent3D, tuning)
	animator = CompanionAnimator.new()
	animator.name = &"Animator"
	add_child(animator)
	animator.setup(tuning, _model)
	animator.gesture_started.connect(_on_gesture)
	voice = CompanionVoice.new()
	voice.name = &"Voice"
	add_child(voice)
	voice.setup(tuning)
	for n: Node in _model.find_children("*", "Skeleton3D", true, false):
		skeleton = n as Skeleton3D
		break
	modifier = CompanionPoseModifier.new()
	modifier.name = &"PoseModifier"
	skeleton.add_child(modifier)
	modifier.setup(tuning, skeleton)
	snap()


# --------------------------------------------------------------------------- façade (comportements)

## Va vers point et s'arrête à stop mètres. pace : &"walk", &"trot", &"run", &"crawl". Peut être rappelé à
## chaque image. Assis ou couché, il se relève d'abord (l'attitude au sol est abandonnée).
func go_to(point: Vector3, pace: StringName, stop: float) -> void:
	_crawling = pace == &"crawl"
	if not mover.go_to(point, pace, stop):
		return
	if tuning.level(animator.get_pose()) > 0:
		animator.pose(&"")
		animator.refresh()
	if _voice_gesture and animator.get_gesture() != &"":
		animator.stop_gesture()  # Un aboiement ne le retient pas.


func halt() -> void:
	mover.halt()


## Vrai s'il ne va nulle part : arrivé, arrêté, ou chemin fini avant la cible (voir target_reachable).
func arrived() -> bool:
	return not mover.moving


## Une porte fermée (ou une barricade) l'empêche d'avancer.
func blocked_by_door() -> bool:
	return mover.door != null and is_instance_valid(mover.door)


## Se tourne vers point une fois à l'arrêt (sans effet assis ou couché) ; oublié au prochain go_to.
func face(point: Vector3) -> void:
	mover.face(point)


## Attitude tenue à l'arrêt ; &"" : selon la vitesse.
func pose(clip: StringName) -> void:
	animator.pose(clip)


## Geste joué une fois, puis retour à l'attitude ; durée (s). Clip, ou petit geste (&"yawn", &"tilt_head").
func play(clip: StringName) -> float:
	_voice_gesture = false
	if tuning.micro_gestures.has(clip):
		gestured.emit(clip)
		return modifier.play_micro(clip)
	return animator.gesture(clip)


func look_at_point(point: Vector3, weight: float) -> void:
	modifier.look_point = point
	modifier.look_weight = clampf(weight, 0.0, 1.0)


func look_clear() -> void:
	modifier.look_weight = 0.0


## Voix : &"bark", &"growl", &"snarl", &"whine", &"howl", &"yelp", &"pant". noise : rayon (m) où les monstres
## l'entendent (-1 : celui du son, 0 : aucun). Grognement et halètement durent tant qu'on les redemande.
func speak(sound: StringName, noise: float = -1.0) -> void:
	var s: CompanionSound = tuning.sounds.get(sound)
	if s == null:
		push_warning("CompanionBody : son inconnu « %s »" % sound)
		return
	var gesture: StringName = _gesture_for(s)
	if gesture == &"":
		voice.speak(sound)
	else:
		var took: float = voice.speak(sound, s.clip_times)
		_voice_gesture = true
		# La gueule suit le son : le geste part avec lui, chacun le rejoue de son côté avec speak().
		animator.gesture(gesture, took if s.clip_fits_sound else 0.0)
	var last: float = _noise_at.get(sound, -INF)
	if _clock - last < tuning.noise_interval:
		return
	_noise_at[sound] = _clock
	var radius: float = noise if noise >= 0.0 else s.noise
	spoke.emit(sound, radius)
	if radius > 0.0 and not remote and multiplayer.is_server():
		MonsterTargets.noise(get_tree(), root.global_position, radius)


## tail : &"wag", &"wag_fast", &"low", &"tucked", &"high", &"still" ; ears : -1 couchées … 1 pointées ;
## tension 0..1 : ramassé, souffle court, puis tremblements.
func set_mood(tail: StringName, ears: float, tension: float) -> void:
	modifier.tail = tail
	modifier.ears = clampf(ears, -1.0, 1.0)
	modifier.tension = clampf(tension, 0.0, 1.0)


# --------------------------------------------------------------------------- compléments

## Fait taire la voix (« chut »).
func hush() -> void:
	voice.hush()
	hushed.emit()


## Bloqué depuis un moment alors qu'il essaie d'avancer (décor, porte fermée).
func is_stuck() -> bool:
	return mover.is_stuck()


## À l'arrêt parce que son chemin finissait loin de la cible (morceau de navmesh isolé).
func cut_off() -> bool:
	return mover.cut_off and not mover.moving


## Faux sans navmesh, ou si le chemin s'arrête loin de la cible.
func target_reachable() -> bool:
	return mover.target_reachable()


## Vitesse réelle au sol (m/s).
func speed() -> float:
	return _speed


## Point du navmesh le plus proche.
func closest_point(point: Vector3) -> Vector3:
	return mover.closest_point(point)


func path_between(from: Vector3, to: Vector3) -> PackedVector3Array:
	return mover.path_between(from, to)


func teleport(point: Vector3, yaw: float) -> void:
	mover.teleport(point, yaw)
	snap()


## À appeler après avoir déplacé le corps d'un coup : oublie vitesse et lissage.
func snap() -> void:
	_last_position = root.global_position if root.is_inside_tree() else root.position
	_last_yaw = root.rotation.y
	_shown_y = _last_position.y
	_speed = 0.0
	_turn = 0.0


## Position monde de la tête.
func head_position() -> Vector3:
	return skeleton.global_transform * modifier.head_position


## État visible à recopier (non fiable, avec position et lacet du corps).
func snapshot() -> Array:
	return [animator.get_pose(), _crawling, limping, modifier.look_point, modifier.look_weight,
			modifier.tail, modifier.ears, modifier.tension]


func apply_snapshot(s: Array) -> void:
	if s.size() < 8:
		return
	pose(s[0] as StringName)
	_crawling = bool(s[1])
	limping = bool(s[2])
	look_at_point(s[3] as Vector3, float(s[4]))
	set_mood(s[5] as StringName, float(s[6]), float(s[7]))


# --------------------------------------------------------------------------- interne

func _on_gesture(id: StringName) -> void:
	if not _voice_gesture:
		gestured.emit(id)


func _physics_process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	mover.watch_others(delta)
	if remote:
		_measure(delta)
	else:
		mover.speed_cap = tuning.limp_speed if limping else INF
		mover.step(delta, animator.is_rooted(), animator.level() > 0)
		_speed = mover.speed
		_turn = mover.turn_rate
	_slope_in -= delta
	if _slope_in <= 0.0:
		_slope_in = SLOPE_CHECK
		_probe_slope()
	usec = Time.get_ticks_usec() - t0


func _process(delta: float) -> void:
	_clock += delta
	animator.limping = limping
	animator.crawling = _crawling
	animator.set_motion(_speed, _turn)
	animator.update(delta)
	if animator.get_gesture() == &"":
		_voice_gesture = false
	_breathe(delta)
	voice.global_position = head_position()
	voice.update(delta)
	_smooth_height(delta)
	_lod_in -= delta
	if _lod_in <= 0.0:
		_lod_in = LOD_CHECK
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		modifier.active = cam == null or cam.global_position.distance_to(root.global_position) < tuning.pose_distance
	var shown: StringName = animator.current()
	modifier.level = animator.level()
	modifier.look_free = not tuning.no_look.has(shown)
	modifier.expressive = tuning.expressive.has(shown)
	modifier.own_mouth = tuning.own_mouth.has(shown)
	modifier.mouth = voice.mouth()
	modifier.exertion = exertion


## Corps distant : vitesse et rotation tirées de ses déplacements.
func _measure(delta: float) -> void:
	var step: Vector3 = root.global_position - _last_position
	var turned: float = wrapf(root.rotation.y - _last_yaw, -PI, PI)
	_last_position = root.global_position
	_last_yaw = root.rotation.y
	if step.length() > JUMP:
		_shown_y = _last_position.y
		return
	var k: float = 1.0 - exp(-12.0 * delta)
	_speed = lerpf(_speed, Vector2(step.x, step.z).length() / delta, k)
	_turn = lerpf(_turn, turned / delta, k)


## Geste qui va avec un son, s'il ne dérange ni la marche, ni un geste, ni l'attitude.
func _gesture_for(s: CompanionSound) -> StringName:
	if _speed > CompanionAnimator.MOVE_START or not arrived() or (animator.get_gesture() != &"" and not _voice_gesture):
		return &""
	match animator.level():
		0:
			return s.clip
		1:
			return s.clip_seated
	return &""


## Essoufflement : galoper fatigue, trotter à peine ; il halète une fois ralenti.
func _breathe(delta: float) -> void:
	var effort: float = smoothstep(tuning.run_from * 0.8, tuning.paces.get(&"run", 6.0), _speed)
	exertion = clampf(exertion + (effort * tuning.exertion_gain - (1.0 - effort) * tuning.exertion_loss) * delta, 0.0, 1.0)
	var said: StringName = voice.speaking()
	if exertion > tuning.pant_threshold and (said == &"" or said == tuning.pant_sound) and animator.level() < 3:
		voice.speak(tuning.pant_sound)
	elif said == tuning.pant_sound and exertion > 0.0 and exertion < tuning.pant_threshold * 0.5:
		voice.hush()


## Marches et bosses : le modèle rattrape la hauteur du corps au lieu de sauter.
func _smooth_height(delta: float) -> void:
	var y: float = root.global_position.y
	if absf(_shown_y - y) > CLIMB:
		_shown_y = y
	_shown_y = lerpf(y, _shown_y, exp(-14.0 * delta))
	_model.position.y = _shown_y - y


## Hauteur du sol sous les pattes avant et arrière, et dévers.
func _probe_slope() -> void:
	if not modifier.active:
		return
	var ahead: Vector3 = -root.global_basis.z * tuning.stance
	var front: float = _ground(ahead)
	var back: float = _ground(-ahead)
	if is_nan(front) or is_nan(back):
		modifier.slope_pitch = 0.0
	else:
		modifier.slope_pitch = atan2(front - back, tuning.stance * 2.0)
	modifier.slope_roll = 0.0
	if not remote and root.is_on_floor():
		var n: Vector3 = root.global_basis.transposed() * root.get_floor_normal()
		modifier.slope_roll = atan2(-n.x, n.y)


func _ground(offset: Vector3) -> float:
	var at: Vector3 = root.global_position + offset
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.45, at + Vector3.DOWN * 0.45, root.collision_mask)
	q.exclude = mover.ignored
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else NAN
