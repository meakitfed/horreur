class_name SandboxDogBoard
extends Node3D
## Tableau mural du chien : dernière phrase entendue, ordre reconnu, confiance, réponse, et son état.

const REFRESH := 0.25
const NOTHING := "—"

## Lignes affichées, lisibles par un test.
var phrase: String = NOTHING
var order: String = NOTHING
var confidence: String = NOTHING
var answer: String = NOTHING

var _sandbox: Sandbox
var _dog: Companion
var _heard: Label3D
var _state: Label3D
var _wait: float = 0.0
var _answered_at: int = -1


static func create(sandbox: Sandbox) -> SandboxDogBoard:
	var b := SandboxDogBoard.new()
	b._sandbox = sandbox
	b.add_child(sandbox.kit.slab(Vector3(4.4, 2.3, 0.04), Vector3(0.0, 1.75, -0.02), Color(0.05, 0.07, 0.06)))
	b._heard = _column(sandbox, b, -2.1)
	b._state = _column(sandbox, b, 0.2)
	return b


static func _column(sandbox: Sandbox, parent: Node, x: float) -> Label3D:
	var l: Label3D = sandbox.kit.label(parent, "", Vector3(x, 2.8, 0.01), 0.1, 2.1)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return l


func follow(dog: Companion) -> void:
	_dog = dog
	phrase = NOTHING
	order = NOTHING
	confidence = NOTHING
	answer = NOTHING
	dog.listener.heard.connect(_on_heard)
	dog.order_answered.connect(_on_answered)
	_wait = 0.0


func _on_heard(u: Utterance, orders: Array[Order]) -> void:
	phrase = "(sifflet)" if u.kind == Utterance.WHISTLE else "« %s »" % u.text
	order = "rien compris" if orders.is_empty() else orders[0].def.name
	confidence = NOTHING if orders.is_empty() else "%d %%" % roundi(orders[0].confidence * 100.0)
	# Le chien a pu répondre pendant l'écoute, juste avant ce passage.
	if _answered_at != Engine.get_physics_frames():
		answer = NOTHING
	_wait = 0.0


func _on_answered(_peer: int, _order_id: StringName, obeyed: bool) -> void:
	_answered_at = Engine.get_physics_frames()
	answer = "il obéit" if obeyed else "il refuse"
	_wait = 0.0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH
	_heard.text = "ENTENDU\n%s\n\nORDRE : %s\nCONFIANCE : %s\nRÉPONSE : %s" % [phrase, order, confidence, answer]
	_state.text = _describe()


func _describe() -> String:
	if not is_instance_valid(_dog) or _dog.is_queued_for_deletion():
		return "Pas de chien"
	var me: int = _sandbox.peer_of(_sandbox.player)
	var lines := PackedStringArray([_dog.dog_name.to_upper(), "Relation : %s" % _dog.mind.bonds.level(me).name])
	lines.append("Maître : %s" % ("toi" if _dog.mind.masters.master == me else "personne"))
	if _dog.is_dead():
		lines.append("MORT")
	elif _dog.is_downed():
		lines.append("À terre, %d s à vivre" % ceili(_dog.mind.downed))
	else:
		lines.append("Santé : %d / %d" % [roundi(_dog.mind.health), roundi(_dog.def.tuning.health)])
	for n: NeedDef in _dog.def.needs:
		lines.append("%s : %d %%" % [_sandbox.tuning.need_names.get(n.id, n.id), roundi(_dog.mind.needs.get_need(n.id) * 100.0)])
	lines.append("Il fait : %s" % _activity())
	return "\n".join(lines)


func _activity() -> String:
	return _dog.brain.current.def.name if _dog.brain != null and _dog.brain.current != null else NOTHING
