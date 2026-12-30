class_name ToyBox
extends Node
## Jouets lancés (nœud « CompanionToys » de SurvivalGame, même chemin chez tous). Hôte = autorité.
## - Clic gauche avec un objet ToyComponent (SurvivalItems.item_used) : geste, puis la balle part.
## - Diffusions : toy_throw [id, objet, départ, vitesse, pair], toy_fix [id, position, vitesse, posée],
##   toy_held [id, chemin du compagnon], toy_gone [id]. Demandes : toy_pick [id], toy_hello [].

const NODE_NAME := &"CompanionToys"
const THROW := &"toy_throw"
const FIX := &"toy_fix"
const HELD := &"toy_held"
const GONE := &"toy_gone"
const PICK := &"toy_pick"
const HELLO := &"toy_hello"
const THROW_ACTION := &"throw"
## Corrections envoyées pendant que la balle bouge (s).
const FIX_INTERVAL := 0.25
## Départ devant les yeux (m) ; chute (m) après laquelle elle est perdue sous le décor.
const START_AHEAD := 0.45
const LOST_DEPTH := 60.0

var game: SurvivalGame
var balls: Dictionary[int, ToyBall] = {}
var _seq: int = 0
var _fix_in: float = 0.0
## Hôte : pairs dont le bras est en train de lancer ; départ de chaque balle.
var _throwing: Dictionary[int, bool] = {}
var _starts: Dictionary[int, Vector3] = {}


## Celui de cette partie, créé au besoin.
static func of(p_game: SurvivalGame) -> ToyBox:
	var found: ToyBox = p_game.get_node_or_null(NodePath(NODE_NAME)) as ToyBox
	if found == null:
		found = ToyBox.new()
		found.name = NODE_NAME
		found.game = p_game
		p_game.add_child(found)
	return found


func _ready() -> void:
	var sync: SurvivalSync = game.sync
	game.items.item_used.connect(_on_item_used)
	sync.on_request(PICK, _on_pick)
	sync.on_request(HELLO, func(peer: int, _args: Array) -> void: _send_state(peer))
	sync.on_public(THROW, _apply_throw)
	sync.on_public(FIX, _apply_fix)
	sync.on_public(HELD, _apply_held)
	sync.on_public(GONE, _apply_gone)
	sync.on_late_join(_send_state)
	if not sync.is_host():
		sync.request(HELLO)
	var world: Node = game.get_parent().get_node_or_null(^"World") if game.get_parent() != null else null
	if world != null and world.has_signal(&"generated"):
		world.connect(&"generated", func(_ctx: Variant) -> void: clear())


## Nouveau monde : plus aucune balle.
func clear() -> void:
	for id: int in balls.keys():
		_apply_gone([id])


func held_by(companion: Companion) -> ToyBall:
	for ball: ToyBall in balls.values():
		if ball.held() and ball.holder == companion:
			return ball
	return null


# --------------------------------------------------------------------------- hôte

func _on_item_used(peer: int, slot: int, stack: ItemStack) -> void:
	var toy: ToyComponent = ToyComponent.of(stack)
	if toy == null or _throwing.has(peer) or (game.run != null and game.run.is_dead(peer)):
		return
	_throwing[peer] = true
	game.hands.start(peer, THROW_ACTION)
	game.hands.stop(peer)  # Geste bref : rien à rejouer à qui arrive plus tard.
	await get_tree().create_timer(HandActionLibrary.of(THROW_ACTION).contact, false).timeout
	_throwing.erase(peer)
	var now: ItemStack = game.items.inventory_of(peer).get_slot(slot)
	if now != null and now.id == stack.id and game.items.inventory_of(peer).selected == slot:
		throw_from(peer, slot)


## Le joueur lance l'objet de cet emplacement, selon son regard. Null si c'est impossible.
func throw_from(peer: int, slot: int) -> ToyBall:
	var player: Node3D = game.items._player(peer)
	var toy: ToyComponent = ToyComponent.of(game.items.inventory_of(peer).get_slot(slot))
	if player == null or toy == null:
		return null
	var aim: Array = game.weapons.aim_of(player, [])
	var eye: Vector3 = aim[0]
	var dir: Vector3 = aim[1]
	var out: Vector3 = eye + dir * START_AHEAD
	var q := PhysicsRayQueryParameters3D.create(eye, out, 1, game.weapons._exclude(player))
	if not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		out = eye  # Nez contre un mur : elle part des yeux.
	var one: ItemStack = game.items.inventory_of(peer).remove(slot, 1)
	game.items.inventory_changed(peer)
	return spawn(one.id, out, dir * toy.throw_speed + Vector3.UP * toy.throw_lift, peer)


## Une balle part de start ; peer : son lanceur.
func spawn(item: StringName, start: Vector3, velocity: Vector3, peer: int) -> ToyBall:
	_seq += 1
	_starts[_seq] = start
	game.sync.broadcast(THROW, [_seq, item, start, velocity, peer])
	return balls[_seq]


func hold(ball: ToyBall, companion: Companion) -> void:
	game.sync.broadcast(HELD, [ball.id, _base().get_path_to(companion)])


func drop(ball: ToyBall, point: Vector3) -> void:
	ball.brought_by = ball.holder if ball.held() else null
	_starts[ball.id] = point
	game.sync.broadcast(FIX, [ball.id, point + Vector3.UP * 0.15, Vector3.ZERO, false])


## La balle passe dans l'inventaire du joueur ; faux s'il n'a pas la place.
func give(ball: ToyBall, peer: int) -> bool:
	var stack := ItemStack.new(ball.item)
	if not game.items.inventory_of(peer).can_add(stack):
		game.items.tell(peer, SurvivalItems.MSG_FULL)
		return false
	game.sync.broadcast(GONE, [ball.id])
	game.items.inventory_of(peer).add(stack)
	game.items.inventory_changed(peer)
	return true


func _on_pick(peer: int, args: Array) -> void:
	var ball: ToyBall = balls.get(int(args[0])) if not args.is_empty() else null
	var player: Node3D = game.items._player(peer)
	if ball == null or ball.held() or player == null or (game.run != null and game.run.is_dead(peer)):
		game.items.tell(peer, SurvivalItems.MSG_GONE)
	elif player.global_position.distance_to(ball.global_position) > game.tuning.pickup_range:
		game.items.tell(peer, SurvivalItems.MSG_FAR)
	else:
		var friend: Companion = ball.brought_by if is_instance_valid(ball.brought_by) else null
		if give(ball, peer) and friend != null and friend.mind.bonds.level(peer).allows_petting:
			friend.apply_care(peer, &"play")


func _physics_process(delta: float) -> void:
	if balls.is_empty() or not game.sync.is_host():
		return
	_fix_in -= delta
	var send: bool = _fix_in <= 0.0
	if send:
		_fix_in = FIX_INTERVAL
	for id: int in balls.keys():
		var ball: ToyBall = balls[id]
		if ball.held() or ball.resting:
			continue
		if ball.freeze:  # Tenue par un compagnon qui n'existe plus.
			drop(ball, ball.global_position)
		elif ball.global_position.y < _starts[id].y - LOST_DEPTH:
			game.sync.broadcast(FIX, [id, _starts[id], Vector3.ZERO, true])
		elif ball.settled(delta):
			game.sync.broadcast(FIX, [id, ball.global_position, Vector3.ZERO, true])
		elif send:
			NetPeers.send(game.sync, NetPeers.world_ready, &"_rpc_public", [FIX, [id, ball.global_position, ball.linear_velocity, false]])


## État complet pour un joueur qui arrive.
func _send_state(peer: int) -> void:
	for id: int in balls:
		var ball: ToyBall = balls[id]
		game.sync.send_public_to(peer, THROW, [id, ball.item, ball.global_position, ball.linear_velocity, ball.thrower])
		if ball.held():
			game.sync.send_public_to(peer, HELD, [id, _base().get_path_to(ball.holder)])
		elif ball.resting:
			game.sync.send_public_to(peer, FIX, [id, ball.global_position, Vector3.ZERO, true])


# --------------------------------------------------------------------------- chez tous

func _base() -> Node:
	return game.get_parent()


## Ramassage rejoué chez tous (NetInteract) : seule la machine du joueur demande.
func net_pick(id: int) -> void:
	if multiplayer.get_remote_sender_id() == 0:
		game.sync.request(PICK, [id])


func _apply_throw(args: Array) -> void:
	var id: int = int(args[0])
	if balls.has(id) or SurvivalRegistry.item(StringName(args[1])) == null:
		return
	var ball := ToyBall.new()
	ball.id = id
	ball.item = StringName(args[1])
	ball.box = self
	ball.thrower = int(args[4])
	add_child(ball)
	balls[id] = ball
	ball.launch(args[2] as Vector3, args[3] as Vector3)


func _apply_fix(args: Array) -> void:
	var ball: ToyBall = balls.get(int(args[0]))
	if ball == null:
		return
	if bool(args[3]):
		ball.rest(args[1] as Vector3)
	else:
		ball.correct(args[1] as Vector3, args[2] as Vector3)


func _apply_held(args: Array) -> void:
	var ball: ToyBall = balls.get(int(args[0]))
	var companion: Companion = _base().get_node_or_null(args[1] as NodePath) as Companion
	if ball != null and companion != null:
		ball.follow(companion)


func _apply_gone(args: Array) -> void:
	var ball: ToyBall = balls.get(int(args[0]))
	if ball != null:
		balls.erase(ball.id)
		_starts.erase(ball.id)
		ball.queue_free()
