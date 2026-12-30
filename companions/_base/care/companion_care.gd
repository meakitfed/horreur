class_name CompanionCare
extends Node
## Interactions des joueurs avec un compagnon (nœud « Care » sous le Companion, chez tous). Hôte = autorité.
## - Chez tous : CareTouch (zone visée, invite, geste) ; l'invite vient de situation(), donc de l'état
##   diffusé « companion_care_state » [nom, drapeaux, gueule, pair -> rang du palier].
## - Demande « companion_care [action] » : l'hôte vérifie distance, cadence, objet en main et état
##   (même choix que l'invite, CareRules), consomme l'objet, puis passe par le Companion.
## - Hôte : CareWatch (accroupi près de lui, nourriture lâchée au sol) ; coups d'armes (struck).
## Créer : CompanionCare.attach(companion) une fois le compagnon dans l'arbre (companion.survival requis).

const NODE_NAME := &"Care"
const REQUEST := &"companion_care"
const HELLO := &"companion_care_hello"
const STATE := &"companion_care_state"
const STATE_CHECK := 0.25

const MSG_FULL_BELLY := "%s n'a plus faim."
const MSG_GROWL := "%s grogne : il ne veut pas qu'on le touche."
const MSG_SNAP := "%s claque des dents !"
const MSG_SAVED := "%s respire mieux. Il boitera un moment."
const MSG_FAREWELL := "Adieu, %s. Tu as été un bon chien."

var companion: Companion
var game: SurvivalGame
var tuning: CompanionCareTuning
var touch: CareTouch
var toys: ToyBox

## État diffusé, tel que reçu ([] : rien encore) ; chez l'hôte, le dernier envoyé.
var _state: Array = []
var _check_in: float = 0.0
var _clock: float = 0.0
## Hôte : instant à partir duquel chaque pair peut refaire un geste ; dernier grognement d'avertissement.
var _ready_at: Dictionary[int, float] = {}
var _warned_at: Dictionary[int, float] = {}
var _watch: CareWatch


static func attach(p_companion: Companion) -> CompanionCare:
	var c := CompanionCare.new()
	c.name = NODE_NAME
	c.companion = p_companion
	c.game = p_companion.survival
	c.tuning = p_companion.def.interactions
	p_companion.add_child(c)
	return c


func _ready() -> void:
	toys = ToyBox.of(game)
	touch = CareTouch.new()
	touch.care = self
	companion.add_child(touch)
	game.sync.on_public(STATE, _apply_state)
	if is_host():
		_watch = CareWatch.new(self)
		game.sync.on_request(REQUEST, _on_request)
		game.sync.on_request(HELLO, func(peer: int, _args: Array) -> void: _send_state(peer))
		game.sync.on_late_join(_send_state)
	else:
		game.sync.request(HELLO)


func is_host() -> bool:
	return game.sync.is_host()


# --------------------------------------------------------------------------- chez tous

## Ce qu'un joueur doit savoir de lui (invite, choix de l'action).
func situation(peer: int) -> CareSituation:
	var s := CareSituation.new()
	var data: Array = _read_state() if is_host() else _state
	if data.is_empty():
		s.name = companion.dog_name
		return s
	s.name = data[0]
	s.flags = data[1]
	s.carrying = data[2]
	s.on_back = companion.body.animator.get_pose() == &"belly"
	var rank: int = (data[3] as Dictionary).get(peer, -1)
	if rank >= 0 and rank < companion.def.levels.size():
		s.level = companion.def.levels[rank]
	return s


## Objet en main du joueur local.
func local_held() -> ItemStack:
	return game.items.local_inventory().selected_stack()


## Interaction rejouée chez tous (NetInteract) : seule la machine du joueur qui l'a faite demande.
func net_care(action: StringName) -> void:
	if multiplayer.get_remote_sender_id() == 0:
		game.sync.request(REQUEST, [action])


func _apply_state(args: Array) -> void:
	if args.size() >= 4:
		_state = args


# --------------------------------------------------------------------------- hôte : état diffusé

func _physics_process(delta: float) -> void:
	_clock += delta
	if not is_host():
		return
	_watch.tick(delta)
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in = STATE_CHECK
	var now: Array = _read_state()
	if now != _state:
		game.sync.broadcast(STATE, now)


func _send_state(peer: int) -> void:
	game.sync.send_public_to(peer, STATE, _read_state())


func _read_state() -> Array:
	var mind: CompanionMind = companion.mind
	var flags: int = 0
	if companion.is_dead():
		flags = CareSituation.Flag.DEAD
	elif companion.is_downed():
		flags = CareSituation.Flag.DOWNED
	else:
		if mind.limp > 0.0:
			flags |= CareSituation.Flag.HURT
		if mind.needs.get_need(&"fear") > tuning.afraid_above:
			flags |= CareSituation.Flag.AFRAID
		if mind.needs.get_need(&"hunger") > tuning.hungry_above:
			flags |= CareSituation.Flag.HUNGRY
		if mind.needs.get_need(&"energy") < tuning.tired_below:
			flags |= CareSituation.Flag.TIRED
	var ranks: Dictionary = {}
	for p: Node in game.players.get_children():
		if String(p.name).is_valid_int():
			ranks[int(String(p.name))] = mind.bonds.level_index(int(String(p.name)))
	return [companion.dog_name, flags, mind.carrying, ranks]


# --------------------------------------------------------------------------- hôte : gestes

func _on_request(peer: int, args: Array) -> void:
	if not args.is_empty():
		perform(peer, StringName(str(args[0])))


## Fait le geste demandé s'il est encore possible ; faux s'il est refusé.
func perform(peer: int, action: StringName) -> bool:
	var player: Node3D = game.items._player(peer)
	if player == null or (game.run != null and game.run.is_dead(peer)) or _clock < _ready_at.get(peer, 0.0):
		return false
	if player.global_position.distance_to(companion.global_position) > tuning.reach:
		game.items.tell(peer, SurvivalItems.MSG_FAR)
		return false
	var held: ItemStack = game.items.inventory_of(peer).selected_stack()
	var s: CareSituation = situation(peer)
	if CareRules.choose(s, held) != action:
		return false
	_ready_at[peer] = _clock + tuning.cooldown
	match action:
		CareRules.PET:
			_pet(peer, s)
		CareRules.BELLY:
			companion.apply_care(peer, &"belly_rub")
		CareRules.CALM:
			companion.apply_care(peer, &"calm")
		CareRules.FEED:
			return _feed(peer, held, s)
		CareRules.PLACE:
			game.items.drop(peer, game.items.inventory_of(peer).selected, 1)
		CareRules.HEAL:
			_heal(peer, s)
		CareRules.BALL:
			return _take_ball(peer)
		CareRules.FAREWELL:
			game.items.tell(peer, MSG_FAREWELL % s.name)
	return true


## Caresse ; non voulue, il grogne d'abord, puis claque des dents.
func _pet(peer: int, s: CareSituation) -> void:
	if s.trusts():
		companion.apply_care(peer, &"pet")
		return
	var player: Node3D = game.items._player(peer)
	companion.body.face(player.global_position)
	if _clock - _warned_at.get(peer, -INF) > tuning.warning_time:
		_warned_at[peer] = _clock
		companion.body.speak(&"growl")
		companion.apply_care(peer, &"forced_pet", tuning.warning_scale)
		game.items.tell(peer, MSG_GROWL % s.name)
		return
	companion.body.play(&"attack")
	companion.body.speak(&"snarl")
	companion.apply_care(peer, &"forced_pet")
	game.items.tell(peer, MSG_SNAP % s.name)
	var stats: SurvivorStats = game.stats_of_peer(peer)
	if stats != null:
		stats.add_health(-clampf(stats.health - tuning.snap_min_health, 0.0, tuning.snap_damage))


func _feed(peer: int, held: ItemStack, s: CareSituation) -> bool:
	if companion.mind.needs.get_need(&"hunger") < tuning.full_below:
		game.items.tell(peer, MSG_FULL_BELLY % s.name)
		return false
	var value: float = CompanionFoodComponent.value_of(held)
	var raw: bool = CompanionFoodComponent.is_raw(held)
	_use_one(peer)
	companion.offer_food(peer, value, raw)
	return true


func _heal(peer: int, s: CareSituation) -> void:
	_use_one(peer)
	if s.has(CareSituation.Flag.DOWNED):
		companion.revive(peer)
		game.items.tell(peer, MSG_SAVED % s.name)
	else:
		var mind: CompanionMind = companion.mind
		mind.health = minf(mind.health + tuning.bandage_health, companion.def.tuning.health)
		mind.set_limp(0.0)
	companion.apply_care(peer, &"heal")


## Retire un exemplaire de l'objet en main.
func _use_one(peer: int) -> void:
	var inv: Inventory = game.items.inventory_of(peer)
	inv.remove(inv.selected, 1)
	game.items.inventory_changed(peer)


func _take_ball(peer: int) -> bool:
	var ball: ToyBall = toys.held_by(companion)
	if ball == null or not toys.give(ball, peer):
		return false
	companion.mind.toy = null
	companion.mind.carrying = &""
	companion.apply_care(peer, &"play")
	return true


# --------------------------------------------------------------------------- hôte : coups

## Coup d'arme reçu (CareTouch.apply_hit). Companion.hurt applique lui-même le soin « hit ».
func struck(hit: MonsterHit) -> bool:
	if not is_host() or companion.is_dead():
		return false
	companion.hurt(hit.damage * tuning.weapon_damage, hit.attacker)
	return true
