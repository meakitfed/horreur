class_name NpcListener
extends Node
## Oreilles d'un PNJ : nœud à mettre sous un Node3D. Chez l'hôte, SpeechBus lui passe chaque parole à
## portée ; il l'interprète avec le jeu d'ordres du PNJ et émet heard, même sans ordre reconnu
## (le PNJ peut regarder qui lui parle).

## orders : intentions, la plus sûre d'abord (OrderParser) ; vide si rien n'est compris.
signal heard(u: Utterance, orders: Array[Order])
## On lui parlait (u.addressed), mais rien n'a été compris : il peut pencher la tête. Émis après heard.
signal misunderstood(u: Utterance)

const GROUP: StringName = &"npc_listener"
const TUNING: SpeechTuning = preload("res://npc/speech/speech_tuning.tres")

## Noms auxquels il répond (« Rex », et les mots d'appel : « le chien », « chien »).
@export var names: PackedStringArray = PackedStringArray()
@export var order_set: OrderSet
## Noms des joueurs, facultatif : reconnaît mieux « Léo, viens » et « va voir Léo ».
@export var player_names: PackedStringArray = PackedStringArray()
## Finesse d'ouïe : multiplie la portée de la parole.
@export var hearing: float = 1.0
@export var enabled: bool = true

var _log: MisheardLog


func _enter_tree() -> void:
	add_to_group(GROUP)


func position_of() -> Vector3:
	var body: Node3D = get_parent() as Node3D
	return body.global_position if body != null else Vector3.INF


func can_hear(u: Utterance) -> bool:
	return enabled and position_of().distance_to(u.position) <= u.radius * hearing


func hear(u: Utterance) -> void:
	var orders: Array[Order] = []
	if order_set != null:
		orders = OrderParser.parse(u, order_set, names, player_names)
	var lost: bool = u.addressed and orders.is_empty()
	if lost and not u.with_player:
		_note(u)
	heard.emit(u, orders)
	if lost:
		misunderstood.emit(u)


## Seulement les phrases du joueur local : l'hôte entend aussi les autres, il ne les note pas.
func _note(u: Utterance) -> void:
	if not TUNING.log_misheard or DisplayServer.get_name() == "headless" or not is_inside_tree() \
			or u.peer != multiplayer.get_unique_id():
		return
	if _log == null:
		_log = MisheardLog.new(TUNING.misheard_path, TUNING.misheard_max_lines)
	_log.add(u)
