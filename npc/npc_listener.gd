class_name NpcListener
extends Node
## Oreilles d'un PNJ : nœud à mettre sous un Node3D. Chez l'hôte, SpeechBus lui passe chaque parole à
## portée ; il l'interprète avec le jeu d'ordres du PNJ et émet heard, même sans ordre reconnu
## (le PNJ peut regarder qui lui parle).

## orders : intentions, la plus sûre d'abord (OrderParser) ; vide si rien n'est compris.
signal heard(u: Utterance, orders: Array[Order])

const GROUP: StringName = &"npc_listener"

## Noms auxquels il répond (« Rex », et les mots d'appel : « le chien », « chien »).
@export var names: PackedStringArray = PackedStringArray()
@export var order_set: OrderSet
## Finesse d'ouïe : multiplie la portée de la parole.
@export var hearing: float = 1.0
@export var enabled: bool = true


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
		orders = OrderParser.parse(u, order_set, names)
	heard.emit(u, orders)
