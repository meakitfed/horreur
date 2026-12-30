class_name Order
extends RefCounted
## Une intention reconnue dans une parole.

var def: OrderDef
var id: StringName
var kind: OrderDef.Kind = OrderDef.Kind.ORDER
## 0..1 : nom entendu, place de l'ordre dans la phrase, fiabilité du motif.
var confidence: float = 0.0
## Le PNJ a été nommé dans la phrase.
var named: bool = false
## -1 dur .. 1 tendre : celui de l'intention, corrigé par les mots et la force de la voix.
var tone: float = 0.0
## Point visé (AIM) ou place de celui qui parle (SPEAKER) ; INF sinon, ou si rien n'est visé.
var target_point: Vector3 = Vector3.INF
## Mot cible normalisé ou identifiant de son groupe (« food ») ; nom choisi, tel que dit, pour NAMING.
var target_word: String = ""
var utterance: Utterance


static func create(p_def: OrderDef, u: Utterance) -> Order:
	var o := Order.new()
	o.def = p_def
	o.id = p_def.id
	o.kind = p_def.kind
	o.tone = p_def.tone
	o.utterance = u
	if p_def.target == OrderDef.Target.AIM:
		o.target_point = u.aim_point
	elif p_def.target == OrderDef.Target.SPEAKER:
		o.target_point = u.position
	return o


func is_order() -> bool:
	return kind == OrderDef.Kind.ORDER
