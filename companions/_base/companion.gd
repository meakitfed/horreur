class_name Companion
extends CharacterBody3D
## Un compagnon (racine de sa scène ; enfants attendus : NavAgent, Model, Body). Hôte = autorité : relation,
## besoins, sens et cerveau ne tournent que chez lui ; ailleurs, le corps est posé par le réseau (body.remote).
## Création : Companion.create(def, joueurs, survie) puis add_child. Tout est facultatif sauf la définition.
## Ce que le reste du jeu lui dit passe par les méthodes publiques ; ce qu'il a à dire, par les signaux.

## Hôte : un soin (ou une brutalité) vient d'être appliqué.
signal cared(peer: int, event: CareEvent)
signal level_changed(peer: int, old: BondLevel, new: BondLevel)
signal master_changed(old: int, new: int)
signal name_changed(new_name: String)
## Réponse à un ordre : accepté, ou refusé (il le montre).
signal order_answered(peer: int, order_id: StringName, obeyed: bool)
## Il s'est jeté sur monster pour sauver ce joueur.
signal sacrificed(peer: int, monster: Node3D)
signal downed_changed(is_down: bool)
signal revived(by_peer: int)
signal died

const GROUP: StringName = &"companion"

var def: CompanionDef
var mind: CompanionMind
var brain: CompanionBrain
var body: CompanionBody
var listener: NpcListener
var dog_name: String = ""
## Facultatifs (tests sans partie) : parent des joueurs, à défaut le groupe « player » ; survie.
var players_root: Node
var survival: SurvivalGame
## Hôte : hasard de ce compagnon ; à fixer avant add_child pour un test reproductible.
var rng := RandomNumberGenerator.new()
## Coût (µs) du dernier passage du cerveau, pour les mesures.
var brain_usec: int = 0

var _desk: OrderDesk
var _expression: CompanionExpression
var _rescue: CompanionRescue
var _slow: float = 0.0
## Instant à partir duquel un coup le fait de nouveau sursauter.
var _blow_at: float = 0.0


static func create(p_def: CompanionDef, p_players: Node = null, p_survival: SurvivalGame = null) -> Companion:
	var c: Companion = p_def.scene.instantiate() as Companion
	c.def = p_def
	c.players_root = p_players
	c.survival = p_survival
	c.rng.randomize()
	return c


func _ready() -> void:
	add_to_group(GROUP)
	body = get_node(^"Body") as CompanionBody
	mind = CompanionMind.new(self)
	if dog_name.is_empty() and not def.names.is_empty():
		dog_name = def.names[rng.randi() % def.names.size()]
	listener = NpcListener.new()
	listener.name = &"Listener"
	listener.order_set = def.order_set
	add_child(listener)
	_update_names()
	if not NetPeers.is_host(self):
		body.remote = true
		listener.enabled = false
		set_physics_process(false)
		return
	brain = CompanionBrain.new(mind)
	_desk = OrderDesk.new(mind)
	_expression = CompanionExpression.new(mind)
	_rescue = CompanionRescue.new(mind)
	listener.heard.connect(_desk.hear)
	listener.misunderstood.connect(_on_misunderstood)
	mind.bonds.level_changed.connect(func(peer: int, old: BondLevel, new: BondLevel) -> void: level_changed.emit(peer, old, new))
	mind.masters.changed.connect(_on_master_changed)


func _physics_process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	mind.tick(delta)
	_slow += delta
	var step: float = 1.0 / def.tuning.think_rate
	if _slow >= step:
		var dt: float = _slow
		_slow = 0.0
		mind.sense(dt)
		listener.player_names = PackedStringArray(mind.player_names().values())
		_desk.tick(dt)
		_rescue.tick(dt)
		brain.think()
		_expression.tick(brain.current)
	brain.tick(delta)
	brain_usec = Time.get_ticks_usec() - t0


# --------------------------------------------------------------------------- état

func is_downed() -> bool:
	return mind.downed > 0.0


func is_dead() -> bool:
	return mind.dead


## Il choisit quoi faire (utile à l'affichage et aux tests) ; &"" : rien.
func activity() -> StringName:
	return brain.current.def.id if brain != null and brain.current != null else &""


# --------------------------------------------------------------------------- soins (hôte)

## Seule porte d'entrée des soins : relation, besoins, humeur. null si le soin est inconnu, ou s'il est mort.
func apply_care(peer: int, care: StringName, scale: float = 1.0) -> CareEvent:
	if is_dead():
		return null
	var event: CareEvent = mind.bonds.apply(peer, care, scale)
	if event == null:
		return null
	mind.needs.apply_care(event, scale)
	if event.affection > 0.0:
		mind.pleased = def.tuning.pleased_time
		mind.watch(mind.player_of(peer), 2.0)
	elif event.affection < 0.0:
		mind.pleased = 0.0
	cared.emit(peer, event)
	return event


## Soigné à temps : il se relève et boite. Le soin (« heal ») reste à appliquer par l'appelant.
func revive(peer: int) -> void:
	if is_dead() or not is_downed():
		return
	mind.downed = 0.0
	mind.health = def.tuning.revive_health
	mind.set_limp(def.tuning.limp_time)
	mind.watch(mind.player_of(peer), 6.0)
	brain.interrupt()
	downed_changed.emit(false)
	revived.emit(peer)


## Coup reçu (arme d'un joueur, griffes d'un monstre). À terre, un coup rapproche la mort.
func hurt(amount: float, by: Node3D) -> void:
	if is_dead() or amount <= 0.0:
		return
	if is_downed():
		mind.downed -= amount * def.tuning.downed_hit_seconds
		if mind.downed <= 0.0:
			die()
		return
	mind.health -= amount
	mind.clear_order()
	if by != null and mind.players().has(by):
		apply_care(mind.peer_of(by), &"hit")
		mind.set_hurt_by(by)
	if mind.health <= 0.0:
		go_down()
		return
	if mind.health < def.tuning.limp_health:
		mind.set_limp(def.tuning.limp_time)
	body.play(&"hit")
	body.speak(&"yelp")


## Blessé grave : il gît jusqu'à revive(), ou meurt.
func go_down() -> void:
	if is_dead() or is_downed():
		return
	mind.health = 0.0
	mind.downed = def.tuning.downed_time
	mind.clear_order()
	mind.drop_toy()
	brain.interrupt()
	downed_changed.emit(true)


func die() -> void:
	if is_dead():
		return
	mind.dead = true
	mind.downed = 0.0
	mind.clear_order()
	mind.drop_toy()
	brain.interrupt()
	died.emit()


## Aliment donné à la main : il le mange tout de suite. raw : il aime autant.
func offer_food(peer: int, nutrition: float, raw: bool) -> void:
	if is_dead() or is_downed():
		return
	mind.feed(peer, &"feed", nutrition, raw)
	body.halt()
	body.play(&"eat")


## Aliment posé au sol (key : adresse SurvivalItems, ou vide) : il viendra le manger s'il le veut bien.
func offer_ground_food(key: String, point: Vector3, peer: int) -> void:
	mind.add_ground_food(key, point, peer)


# --------------------------------------------------------------------------- monde (hôte)

## Bruit violent ou geste brusque : il sursaute. strength 0..1.
func startle(point: Vector3, strength: float) -> void:
	if not is_dead() and not is_downed():
		mind.startle(point, strength)


## Coup d'arme ou objet qui tombe tout près. Face à un monstre, il a mieux à faire que sursauter.
func hear_blow(at: Vector3) -> void:
	var near: float = 1.0 - at.distance_to(global_position) / def.tuning.blow_range
	if near <= 0.0 or mind.threats.level() > 1 or mind.clock() < _blow_at:
		return
	_blow_at = mind.clock() + def.tuning.blow_cooldown
	startle(at, lerpf(0.35, 0.8, near))


## Branche le tonnerre (WeatherController), facultatif.
func bind_weather(weather: WeatherController) -> void:
	weather.lightning_struck.connect(_on_lightning)


func rename(new_name: String) -> void:
	if new_name.is_empty():
		return
	dog_name = new_name
	_update_names()
	name_changed.emit(new_name)


func _update_names() -> void:
	var names: PackedStringArray = def.call_words.duplicate()
	if not dog_name.is_empty():
		names.insert(0, dog_name)
	listener.names = names


func _on_master_changed(old: int, new: int) -> void:
	if new != 0:
		mind.celebrate(new)
	master_changed.emit(old, new)


## On lui parle, il ne comprend pas : il le montre.
func _on_misunderstood(u: Utterance) -> void:
	if is_dead() or is_downed() or mind.threats.level() > 1:
		return
	mind.watch(u.speaker, 3.0)
	if body.animator.get_gesture() == &"":
		body.play(&"tilt_head")


## Les parties du cerveau se tiennent l'une l'autre (RefCounted) : sans ça, aucune ne serait libérée.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	if brain != null:
		brain.behaviours.clear()
		brain.current = null
	if mind != null:
		mind.threats = null
		mind.people = null
		mind.strain = null


func _on_lightning(distance: float, direction: Vector3) -> void:
	var t: CompanionTuning = def.tuning
	if distance < t.thunder_range:
		startle(global_position + direction * 20.0, 1.0 - distance / t.thunder_range)
