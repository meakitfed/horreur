class_name CompanionMind
extends RefCounted
## Tout ce que le compagnon sait et ressent (hôte). Les comportements lisent ici et agissent par CompanionBody.

var companion: Companion
var def: CompanionDef
var tuning: CompanionTuning
var rng: RandomNumberGenerator
var bonds: BondBook
var masters: MasterTracker
var needs: Needs
var personality: Personality
var obedience: Obedience
var threats: ThreatSense
var people: PeopleSense
var strain: Strain

## Ordre en vigueur (null : aucun), sa règle, secondes restantes ; change de numéro à chaque ordre accepté.
var order: Order
var rule: OrderRule
var order_time: float = 0.0
var order_serial: int = 0
## Ordre donné alors qu'un monstre l'inquiétait déjà.
var order_in_danger: bool = false
## Ordre refusé à montrer (null : aucun).
var refusal: Order
var health: float
## Secondes avant de mourir, quand il gît (0 : debout).
var downed: float = 0.0
var dead: bool = false
var limp: float = 0.0
## Ce qu'il a dans la gueule (&"ball"), et l'objet.
var carrying: StringName = &""
var toy: Node3D
## Secondes de silence demandées par « chut ».
var silent: float = 0.0
## Secondes de contentement après un soin.
var pleased: float = 0.0
## Secondes pendant lesquelles il quitte même un danger des yeux pour qui lui parle (watched).
var glance: float = 0.0
## Secondes de tranquillité (ni menace, ni maître en marche, ni ordre).
var calm: float = 0.0
## Aliments au sol proposés : {key, point, peer}.
var ground_food: Array[Dictionary] = []
## Joueur qui l'a frappé, et temps (s) où il le fuit.
var hurt_by: Node3D
var hurt_time: float = 0.0
## Joueur aperçu à accueillir (null : personne).
var sighting: PeopleSense.Sighting
## Sursaut en attente : force 0..1 et origine.
var startled: float = 0.0
var startle_point := Vector3.ZERO
## Point de départ : il y revient s'il est seul. Dernière place du maître.
var home := Vector3.INF
var master_point := Vector3.INF
## Dernier joueur sauvé par sacrifice (0 : aucun).
var saved_peer: int = 0
## Noms des joueurs : pair -> nom ; à défaut Net.roster.
var names_of: Callable

## Ordre durable mis de côté par un ordre bref : [ordre, règle, secondes restantes] ; vide : aucun.
var _shelved: Array = []
var _watched: Node3D
var _watch_time: float = 0.0
var _protected_at: float = -INF
var _clock: float = 0.0


func _init(p_companion: Companion) -> void:
	companion = p_companion
	def = companion.def
	tuning = def.tuning
	rng = companion.rng
	bonds = BondBook.new(def)
	masters = MasterTracker.new(def)
	needs = Needs.new(def)
	personality = Personality.new()
	personality.roll(def, rng)
	obedience = Obedience.new(def)
	threats = ThreatSense.new(self)
	people = PeopleSense.new(self)
	strain = Strain.new(self)
	health = tuning.health


## Secondes depuis son arrivée.
func clock() -> float:
	return _clock


func position() -> Vector3:
	return companion.global_position


# --------------------------------------------------------------------------- joueurs

## Joueurs vivants (un mort quitte le groupe « player »).
func players() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var root: Node = companion.players_root
	var found: Array[Node] = root.get_children() if root != null else companion.get_tree().get_nodes_in_group(&"player")
	for n: Node in found:
		if n is Node3D and n.is_in_group(&"player") and n.is_inside_tree() and not n.is_queued_for_deletion():
			out.append(n as Node3D)
	return out


## Pair d'un joueur (son nom de nœud, Players/<pair>).
func peer_of(p: Node3D) -> int:
	if p == null:
		return 0
	var text: String = String(p.name)
	return int(text) if text.is_valid_int() else p.get_multiplayer_authority()


func player_of(peer: int) -> Node3D:
	if peer != 0:
		for p: Node3D in players():
			if peer_of(p) == peer:
				return p
	return null


func master_node() -> Node3D:
	return player_of(masters.master)


## Son maître ; sinon, dès qu'il a des amis, celui qu'il aime le plus ; null : personne.
func leader() -> Node3D:
	var m: Node3D = master_node()
	if m != null:
		return m
	var best: int = masters.favourite(bonds, available())
	return player_of(best) if best != 0 and bonds.level(best).protects else null


func available() -> PackedInt32Array:
	var out := PackedInt32Array()
	for p: Node3D in players():
		out.append(peer_of(p))
	return out


func level_of(p: Node3D) -> BondLevel:
	return bonds.level(peer_of(p))


func distance_to(p: Node3D) -> float:
	return position().distance_to(p.global_position) if is_instance_valid(p) else INF


## Pair -> nom affiché.
func player_names() -> Dictionary:
	if names_of.is_valid():
		return names_of.call() as Dictionary
	var net: Node = companion.get_node_or_null(^"/root/Net")
	return net.get(&"roster") as Dictionary if net != null else {}


## Le regarde un moment (il lui parle, le caresse…).
func watch(p: Node3D, seconds: float) -> void:
	if p != null:
		_watched = p
		_watch_time = seconds


func watched() -> Node3D:
	return _watched if _watch_time > 0.0 and is_instance_valid(_watched) and _watched.is_inside_tree() else null


# --------------------------------------------------------------------------- temps

## Chaque image physique : comptes à rebours.
func tick(delta: float) -> void:
	_clock += delta
	if not home.is_finite():
		home = position()
	silent = maxf(silent - delta, 0.0)
	pleased = maxf(pleased - delta, 0.0)
	glance = maxf(glance - delta, 0.0)
	hurt_time = maxf(hurt_time - delta, 0.0)
	_watch_time = maxf(_watch_time - delta, 0.0)
	if order != null:
		order_time -= delta
		if order_time <= 0.0:
			end_order()
	if downed > 0.0:
		downed -= delta
		if downed <= 0.0:
			companion.die()


## Quelques fois par seconde : sens, relation, besoins.
func sense(delta: float) -> void:
	if dead:
		return
	people.tick(delta)
	threats.tick(delta)
	obedience.tick(delta)
	bonds.tick(delta, people.near())
	masters.tick(delta, bonds, available())
	needs.tick(delta, companion.body.animator.level() >= 2)
	strain.tick(delta)
	startled = maxf(startled - delta, 0.0)
	if threats.level() > 1:
		refusal = null  # Plus le moment de bâiller.
	var m: Node3D = master_node()
	if m != null:
		master_point = m.global_position
	var lead: PeopleSense.Person = people.of(leader())
	var quiet: bool = threats.level() == 0 and order == null and (lead == null or lead.still > 0.0)
	calm = calm + delta if quiet else 0.0
	if limp > 0.0:
		limp -= delta
		companion.body.limping = limp > 0.0
	if downed <= 0.0:
		health = minf(health + tuning.heal_per_minute * delta / 60.0, tuning.health)


func near_leader(meters: float) -> bool:
	var l: Node3D = leader()
	return l != null and distance_to(l) < meters


# --------------------------------------------------------------------------- ordres

func accept(p_order: Order, p_rule: OrderRule) -> void:
	refusal = null
	var time: float = p_rule.hold * lerpf(0.75, 1.15, personality.get_trait(&"obedience"))
	if p_rule.behaviour == &"":
		silent = time
		companion.body.hush()
		_accomplish(p_order)
		return
	if not p_rule.brief:
		_shelved.clear()
	elif order != null and not rule.brief:
		_shelved = [order, rule, order_time]
	_take(p_order, p_rule, time)
	order_in_danger = threats.level() > 1


func _take(p_order: Order, p_rule: OrderRule, time: float) -> void:
	order = p_order
	rule = p_rule
	order_time = time
	order_serial += 1


## L'ordre est accompli (une seule fois par ordre) : il apprend, et la relation y gagne.
func fulfil() -> void:
	if order != null:
		_accomplish(order)


func _accomplish(o: Order) -> void:
	if o.has_meta(&"done"):
		return
	o.set_meta(&"done", true)
	obedience.note_obeyed(o.id)
	companion.apply_care(o.utterance.peer, &"order_done")


## L'ordre est fini : celui qu'un ordre bref avait mis de côté reprend.
func end_order() -> void:
	if _shelved.is_empty():
		clear_order()
		return
	var before: Array = _shelved
	_shelved = []
	_take(before[0] as Order, before[1] as OrderRule, float(before[2]))


## Plus aucun ordre (blessé, mort).
func clear_order() -> void:
	_shelved.clear()
	order = null
	rule = null
	order_time = 0.0
	order_in_danger = false


## Tenue sous la menace, 0..1 : courage, confiance en celui qui a donné l'ordre (à défaut, l'ordre en cours).
func nerve(of: Order = order) -> float:
	if of == null:
		return 0.0
	var trust: float = bonds.state(of.utterance.peer).trust / 100.0
	return clampf(personality.get_trait(&"courage") * 0.55 + trust * 0.6 - needs.get_need(&"fear") * 0.25, 0.0, 1.0)


## Vrai si l'ordre en cours tient malgré la menace actuelle.
func holds_order(of: Order = order) -> bool:
	return of != null and nerve(of) >= threats.pressure()


## Vrai si un ordre l'empêche de s'interposer ou de faire diversion.
func order_forbids_defence() -> bool:
	return holds_order() and (order_in_danger or not rule.defends)


## Hardiesse face à une menace, 0..1.
func boldness() -> float:
	var bold: float = personality.get_trait(&"courage") - needs.get_need(&"fear") * 0.2
	return clampf(bold + (0.15 if near_leader(10.0) else 0.0), 0.0, 1.0)


# --------------------------------------------------------------------------- événements

func set_limp(seconds: float) -> void:
	limp = seconds
	companion.body.limping = seconds > 0.0


func set_hurt_by(p: Node3D) -> void:
	hurt_by = p
	hurt_time = tuning.hurt_flee_time


func startle(point: Vector3, strength: float) -> void:
	startle_point = point
	startled = maxf(startled, clampf(strength, 0.0, 1.0))
	needs.add(&"fear", tuning.startle_fear * strength)


## Nouveau maître : il court vers lui.
func celebrate(peer: int) -> void:
	var p: Node3D = player_of(peer)
	if p != null:
		sighting = PeopleSense.Sighting.new(p, peer, def.levels[def.levels.size() - 1].greeting)


## Un joueur a frappé un monstre qui le menaçait.
func protected_by(p: Node3D) -> void:
	if _clock - _protected_at > tuning.protected_cooldown and players().has(p):
		_protected_at = _clock
		companion.apply_care(peer_of(p), &"protected")


func add_ground_food(key: String, point: Vector3, peer: int) -> void:
	for f: Dictionary in ground_food:
		if (f.key == key and not key.is_empty()) or (f.point as Vector3).distance_to(point) < 0.05:
			return
	ground_food.append({&"key": key, &"point": point, &"peer": peer})


## Repas : le bienfait suit la valeur nutritive ; une petite bouchée est une friandise.
func feed(peer: int, care: StringName, nutrition: float, raw: bool) -> void:
	if peer == 0:  # Nourriture de personne : elle nourrit, c'est tout.
		needs.apply_care(def.care(care))
		return
	if care == &"feed" and nutrition < tuning.treat_nutrition:
		companion.apply_care(peer, &"treat")
		return
	var scale: float = clampf(nutrition / tuning.meal_nutrition, 0.5, 1.4)
	companion.apply_care(peer, care, scale * (tuning.raw_bonus if raw else 1.0))


func drop_toy() -> void:
	if is_instance_valid(toy) and toy.has_method(&"release"):
		toy.call(&"release", companion.global_position - companion.global_basis.z * 0.5)
	toy = null
	carrying = &""


## Aliment en main de ce joueur.
func holds_food(peer: int) -> bool:
	var s: SurvivalGame = companion.survival
	if s == null or s.items == null:
		return false
	var item: ItemDef = SurvivalRegistry.item(s.items.held.get(peer, &""))
	return item != null and item.has_tag(&"food")


## À l'abri (dans une maison) ; vrai sans survie.
func sheltered() -> bool:
	var s: SurvivalGame = companion.survival
	return s == null or s.shelter == null or s.shelter.house_at(position()) != null
