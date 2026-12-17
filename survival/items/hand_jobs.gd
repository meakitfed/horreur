class_name HandJobs
extends Node
## Travaux des mains vus de tous (nœud « Hands » de SurvivalGame) : manger, avaler, piquer, cuire,
## barricader. L'hôte lance et arrête (start / stop) ce qu'il arbitre déjà ; seuls partent le pair,
## l'id de l'action (HandActionLibrary) et le point visé. Chaque machine joue l'action chez elle.
## Un joueur qui arrive reçoit les travaux en cours.

const NODE_NAME := &"Hands"
const FX := &"hands"

var game: SurvivalGame
## Travaux en cours : pair -> [id de l'action, point].
var active: Dictionary[int, Array] = {}


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	game.sync.on_public(FX, _apply)
	game.sync.on_late_join(func(peer: int) -> void:
		for p: int in active:
			game.sync.send_public_to(peer, FX, [p] + active[p]))


## Hôte : le joueur du pair commence le travail action vers point (INF : sans cible).
func start(peer: int, action: StringName, point: Vector3 = Vector3.INF) -> void:
	active[peer] = [action, point]
	game.sync.broadcast(FX, [peer, action, point])


## Hôte : travail fini ou interrompu.
func stop(peer: int) -> void:
	if active.erase(peer):
		game.sync.broadcast(FX, [peer, &"", Vector3.INF])


## Action de consommation d'un objet (sa prise la choisit : manger, pilule, piqûre).
static func use_action(d: ItemDef) -> StringName:
	var g: GripDef = GripLibrary.of(d)
	return g.use_action if g != null else &"eat"


func _apply(args: Array) -> void:
	if args.size() < 3:
		return
	var player: Node3D = game.items._player(int(args[0]))
	if player == null or not player.has_method(&"play_action"):
		return
	var id := StringName(args[1])
	if id != &"":
		player.call(&"play_action", id, args[2] as Vector3)
		return
	var avatar: PlayerAvatar = player.call(&"avatar") as PlayerAvatar
	# Seulement le travail : une porte ouverte entre-temps garde son geste.
	if avatar != null and avatar.actions.action != null and avatar.actions.action.loop_to > 0.0:
		avatar.stop_action()
