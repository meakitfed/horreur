class_name DayCycle
extends Node
## Cycle jour/nuit (nœud « Cycle » de SurvivalGame, chez tous ; hôte = autorité).
## Une journée de jeu = la nuit (tuning.night_seconds, dont les dawn_warning_seconds dernières sont
## l'AUBE : alerte) puis le jour (tuning.day_seconds, dont les dawn_warning_seconds dernières sont le
## CRÉPUSCULE : alerte). Le jour N commence à la tombée de la nuit N ; victoire (signal finished, hôte)
## à la fin du jour tuning.days_to_survive.
## Départ : start() (hôte), appelé à la sortie de la camionnette (watch_van : l'hôte surveille in_van()
## de la scène de partie). Avant, c'est la nuit et l'horloge ne tourne pas.
## Réseau : l'hôte diffuse clock [jour, temps écoulé, en cours, fini] à chaque changement de phase et
## toutes les tuning.clock_sync_seconds ; les clients avancent leur horloge entre deux.

## Changement de phase (chez tous, calculé localement).
signal phase_changed(phase: Phase, day: int)
## Hôte : fin du dernier jour (victoire).
signal finished

enum Phase { NUIT, AUBE, JOUR, CREPUSCULE }
const PHASE_NAMES: PackedStringArray = ["Nuit", "Aube", "Jour", "Crépuscule"]
const NODE_NAME := &"Cycle"

var game: SurvivalGame
var tuning: SurvivalTuning
## Jour courant (1 = première nuit).
var day: int = 1
## Temps écoulé dans la journée de jeu (s, 0 = tombée de la nuit).
var elapsed: float = 0.0
var running: bool = false
## Dernier jour terminé (horloge arrêtée).
var over: bool = false
var phase: Phase = Phase.NUIT
## Hôte : démarre seul quand la scène de partie (parent de SurvivalGame) n'est plus in_van().
var watch_van: bool = false

var _sync_left: float = 0.0


func _init(t: SurvivalTuning = null) -> void:
	name = NODE_NAME
	tuning = t if t != null else SurvivalRegistry.tuning()


func _ready() -> void:
	if game == null:
		return
	game.sync.on_public(&"clock", func(args: Array) -> void:
		if not is_host():
			apply_state(args))
	game.sync.on_late_join(func(peer: int) -> void: game.sync.send_public_to(peer, &"clock", state()))


func is_host() -> bool:
	return NetPeers.is_host(self)


# --------------------------------------------------------------------------- horloge

## Hôte : la première nuit commence.
func start() -> void:
	if not is_host():
		return
	day = 1
	elapsed = 0.0
	running = true
	over = false
	_update_phase(true)
	_broadcast()


## Hôte (et tests) : place l'horloge (jour, temps écoulé dans la journée).
func set_clock(p_day: int, p_elapsed: float) -> void:
	day = maxi(p_day, 1)
	elapsed = clampf(p_elapsed, 0.0, cycle_length())
	running = true
	over = false
	_update_phase(true)
	_broadcast()


## Fait avancer l'horloge (hôte : fait foi ; client : extrapole jusqu'au prochain clock).
func advance(dt: float) -> void:
	if not running:
		return
	elapsed += dt
	while elapsed >= cycle_length():
		if day >= tuning.days_to_survive:
			elapsed = cycle_length()
			running = false
			over = true
			_update_phase()
			if is_host():
				_broadcast()
				finished.emit()
			return
		elapsed -= cycle_length()
		day += 1
		_update_phase()
	_update_phase()


func _physics_process(dt: float) -> void:
	if is_host():
		if watch_van and not running and not over and _van_left():
			start()
		advance(dt)
		if running:
			_sync_left -= dt
			if _sync_left <= 0.0:
				_broadcast()
	else:
		advance(dt)


func _van_left() -> bool:
	var scene: Node = game.get_parent() if game != null else null
	return scene != null and scene.has_method(&"in_van") and not bool(scene.call(&"in_van"))


func _update_phase(force: bool = false) -> void:
	var p: Phase = phase_at(elapsed)
	if p == phase and not force:
		return
	phase = p
	phase_changed.emit(phase, day)
	if is_host() and not force:
		_broadcast()


# --------------------------------------------------------------------------- réseau

## État diffusé : [jour, temps écoulé, en cours, fini].
func state() -> Array:
	return [day, elapsed, running, over]


func _broadcast() -> void:
	_sync_left = tuning.clock_sync_seconds
	if game != null and is_host() and is_inside_tree():
		game.sync.broadcast(&"clock", state())


## Client : horloge reçue de l'hôte (ne rediffuse rien).
func apply_state(args: Array) -> void:
	if args.size() < 4:
		return
	day = int(args[0])
	elapsed = float(args[1])
	running = bool(args[2])
	over = bool(args[3])
	var p: Phase = phase_at(elapsed)
	if p != phase:
		phase = p
		phase_changed.emit(phase, day)


# --------------------------------------------------------------------------- lecture

func cycle_length() -> float:
	return tuning.night_seconds + tuning.day_seconds


func _warn(span: float) -> float:
	return clampf(tuning.dawn_warning_seconds, 0.0, span)


## Phase à un instant de la journée de jeu.
func phase_at(t: float) -> Phase:
	var night: float = tuning.night_seconds
	if t < night - _warn(night):
		return Phase.NUIT
	if t < night:
		return Phase.AUBE
	if t < cycle_length() - _warn(tuning.day_seconds):
		return Phase.JOUR
	if t < cycle_length() or over:
		return Phase.CREPUSCULE
	return Phase.NUIT


## Secondes avant la phase suivante.
func phase_left() -> float:
	var night: float = tuning.night_seconds
	match phase:
		Phase.NUIT:
			return maxf(night - _warn(night) - elapsed, 0.0)
		Phase.AUBE:
			return maxf(night - elapsed, 0.0)
		Phase.JOUR:
			return maxf(cycle_length() - _warn(tuning.day_seconds) - elapsed, 0.0)
	return maxf(cycle_length() - elapsed, 0.0)


## Le soleil tue dehors (jour et crépuscule, horloge en cours).
func is_sun_up() -> bool:
	return running and (phase == Phase.JOUR or phase == Phase.CREPUSCULE)


## Nuit (ou aube) d'une partie en cours : les sorties, la fatigue de nuit.
func is_night() -> bool:
	return running and (phase == Phase.NUIT or phase == Phase.AUBE)


## Lumière du jour pour le rendu (0 = nuit, 1 = plein soleil) : le ciel blanchit pendant l'alerte de
## l'aube (jusqu'à dawn_glow), monte au plein soleil au lever, redescend pendant le crépuscule puis
## s'éteint au début de la nuit.
func daylight() -> float:
	if not running and not over:
		return 0.0
	var night: float = tuning.night_seconds
	var glow: float = tuning.dawn_glow
	var ramp: float = maxf(tuning.daylight_ramp_seconds, 0.001)
	match phase_at(elapsed):
		Phase.NUIT:
			return lerpf(glow, 0.0, smoothstep(0.0, 1.0, elapsed / ramp)) if day > 1 else 0.0
		Phase.AUBE:
			var w: float = _warn(night)
			return glow * smoothstep(0.0, 1.0, (elapsed - (night - w)) / maxf(w, 0.001))
		Phase.JOUR:
			return lerpf(glow, 1.0, smoothstep(0.0, 1.0, (elapsed - night) / ramp))
	var wd: float = _warn(tuning.day_seconds)
	return lerpf(1.0, glow, smoothstep(0.0, 1.0, (elapsed - (cycle_length() - wd)) / maxf(wd, 0.001)))


## « Jour 2/7 · Nuit · 8:41 » (vide avant le départ).
func clock_text() -> String:
	if not running and not over:
		return ""
	var left: int = ceili(phase_left())
	return "Jour %d/%d  ·  %s  ·  %d:%02d" % [day, tuning.days_to_survive, PHASE_NAMES[phase], left / 60, left % 60]
