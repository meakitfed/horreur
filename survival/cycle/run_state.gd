class_name RunState
extends Node
## Issue de la partie (nœud « Run » de SurvivalGame, chez tous ; hôte = autorité).
## - Mort : PV à 0 (hôte) -> diffusion dead [pair] : chez tous, le corps disparaît (caché, sans
##   collision, hors du groupe « player » : les monstres l'oublient) ; le joueur local mort devient
##   spectateur (Spectator) jusqu'à la fin. tuning.revive_enabled : pas encore de réanimation.
## - Défaite : tous les joueurs présents sont morts. Victoire : fin du dernier jour (DayCycle.finished).
##   Diffusion run_end [gagné, jour] -> écran de fin (EndScreen), horloge arrêtée.
## - Arrivée tardive : run_state [morts, fini, gagné, jour].

## Un joueur vient de mourir (chez tous).
signal player_died(peer: int)
## Fin de partie (chez tous).
signal ended(won: bool, day: int)

const NODE_NAME := &"Run"

var game: SurvivalGame
## Pairs morts (chez tous, état de l'hôte).
var dead: Dictionary[int, bool] = {}
var is_over: bool = false
var won: bool = false
var end_day: int = 0


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	var sync: SurvivalSync = game.sync
	sync.on_public(&"dead", func(args: Array) -> void: _apply_dead(int(args[0])))
	sync.on_public(&"run_end", func(args: Array) -> void: _apply_end(bool(args[0]), int(args[1])))
	sync.on_public(&"run_state", _apply_state)
	sync.on_late_join(func(peer: int) -> void:
		sync.send_public_to(peer, &"run_state", [dead.keys(), is_over, won, end_day]))
	if game.cycle != null:
		game.cycle.finished.connect(func() -> void: finish(true))


func is_dead(peer: int) -> bool:
	return dead.has(peer)


## Le joueur local est-il mort ?
func local_dead() -> bool:
	var p: Node = _local_player()
	return p != null and dead.has(_peer_of(p))


func is_host() -> bool:
	return NetPeers.is_host(self)


# --------------------------------------------------------------------------- hôte

## Hôte : tue le joueur d'un pair (PV à 0 ou par code).
func kill(peer: int) -> void:
	if not is_host() or is_over or dead.has(peer):
		return
	var s: SurvivorStats = game.stats_of_peer(peer)
	if s != null:
		s.health = 0.0
	game.sync.broadcast(&"dead", [peer])


## Hôte : fin de partie.
func finish(p_won: bool) -> void:
	if not is_host() or is_over:
		return
	var d: int = game.cycle.day if game.cycle != null else 0
	game.sync.broadcast(&"run_end", [p_won, d])


func _physics_process(_dt: float) -> void:
	if game == null or not is_host() or is_over or game.players == null:
		return
	var any: bool = false
	var alive: int = 0
	for p: Node in game.players.get_children():
		var s: SurvivorStats = SurvivorStats.of(p)
		if s == null or p.is_queued_for_deletion():
			continue
		any = true
		var peer: int = s.owner_peer()
		if not dead.has(peer) and s.health <= 0.0:
			kill(peer)
		if not dead.has(peer):
			alive += 1
	if any and alive == 0:
		finish(false)


# --------------------------------------------------------------------------- chez tous

func _apply_dead(peer: int) -> void:
	if dead.has(peer):
		return
	dead[peer] = true
	var p: Node3D = game.players.get_node_or_null(NodePath(str(peer))) as Node3D if game.players != null else null
	if p != null:
		hide_body(p)
		if p.has_method(&"is_local_player") and bool(p.call(&"is_local_player")):
			_become_spectator(p)
	player_died.emit(peer)


## Le corps d'un mort disparaît : invisible, sans collision, oublié des monstres.
static func hide_body(p: Node3D) -> void:
	p.visible = false
	p.remove_from_group(&"player")
	var body: CollisionObject3D = p as CollisionObject3D
	if body != null:
		body.collision_layer = 0
		body.collision_mask = 0


func _become_spectator(p: Node3D) -> void:
	p.set(&"input_enabled", false)
	p.process_mode = Node.PROCESS_MODE_DISABLED
	game.perception_fx.stats = null
	game.audio_fx.stats = null
	game.body_fx.stats = null
	if game.spectator != null:
		game.spectator.begin(p)


func _apply_end(p_won: bool, d: int) -> void:
	if is_over:
		return
	is_over = true
	won = p_won
	end_day = d
	if game.cycle != null:
		game.cycle.running = false
		game.cycle.over = true
	if game.end_screen != null:
		game.end_screen.show_result(p_won, d, game.tuning.days_to_survive)
	ended.emit(p_won, d)


func _apply_state(args: Array) -> void:
	if args.size() < 4:
		return
	for peer: Variant in args[0]:
		_apply_dead(int(peer))
	if bool(args[1]):
		_apply_end(bool(args[2]), int(args[3]))


func _local_player() -> Node:
	if game.players == null:
		return null
	for p: Node in game.players.get_children():
		if p.has_method(&"is_local_player") and bool(p.call(&"is_local_player")):
			return p
	return null


static func _peer_of(p: Node) -> int:
	return int(String(p.name)) if String(p.name).is_valid_int() else 1
