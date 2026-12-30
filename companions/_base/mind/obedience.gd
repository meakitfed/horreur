class_name Obedience
extends RefCounted
## Obéissance : probabilité de suivre un ordre, apprentissage par ordre, agacement.
## Déroulé : note_asked à chaque ordre entendu, decide, puis note_obeyed s'il a obéi ;
## praised / scolded quand on le félicite ou le gronde ensuite.

## Agacement 0..1.
var annoyance: float = 0.0

var _def: CompanionDef
var _tuning: ObedienceTuning
## Ordre -> acquis 0..1.
var _learned: Dictionary[StringName, float] = {}
var _asked: StringName = &""
var _since_asked: float = INF
var _obeyed: StringName = &""
var _since_obeyed: float = INF


func _init(def: CompanionDef) -> void:
	_def = def
	_tuning = def.obedience


## Probabilité (0..1) d'obéir ; ne change aucun état.
## level : rang du palier de celui qui parle ; trust : sa confiance 0..100 ; is_master : c'est le maître ;
## named : appelé par son nom ; confidence : sûreté de la compréhension 0..1 ; distance : m.
func decide(rule: OrderRule, level: int, trust: float, is_master: bool, named: bool, confidence: float,
		distance: float, needs: Needs, personality: Personality) -> float:
	if rule == null or level < _def.level_index(rule.min_level):
		return 0.0
	var t: ObedienceTuning = _tuning
	var p: float = _def.levels[level].obedience
	p += t.master_bonus if is_master else 0.0
	p += t.named_bonus if named else 0.0
	p += (trust / 100.0 - 0.5) * t.trust_weight
	p += (personality.get_trait(&"obedience") - 0.5) * t.trait_weight
	p += learned(rule.order) * t.learned_bonus
	p -= rule.difficulty * t.difficulty_penalty
	p -= _excess(needs.get_need(&"hunger"), t.hunger_threshold, 1.0) * t.hunger_penalty
	p -= _excess(needs.get_need(&"fear"), t.fear_threshold, 1.0) * t.fear_penalty
	p -= _excess(1.0 - needs.get_need(&"energy"), t.tired_threshold, 1.0) * t.tired_penalty
	p -= _excess(distance, t.near_distance, t.far_distance) * t.distance_penalty
	p -= annoyance * t.annoyance_penalty
	p *= lerpf(t.min_confidence_factor, 1.0, clampf(confidence, 0.0, 1.0))
	return clampf(p, 0.0, t.max_probability)


## Acquis de cet ordre, 0..1.
func learned(order: StringName) -> float:
	return _learned.get(order, 0.0)


## Un ordre vient d'être donné : le redire trop vite l'agace.
func note_asked(order: StringName) -> void:
	if order == _asked and _since_asked < _tuning.repeat_window:
		annoyance = minf(annoyance + _tuning.repeat_annoyance, 1.0)
	_asked = order
	_since_asked = 0.0


## L'ordre a été exécuté : un peu de pratique, et les félicitations porteront sur lui.
func note_obeyed(order: StringName) -> void:
	_learn(order, _tuning.practice_gain)
	_obeyed = order
	_since_obeyed = 0.0


## Rend l'ordre renforcé, &"" si les félicitations ne suivent aucun ordre réussi.
func praised() -> StringName:
	var order: StringName = _take_feedback()
	if not order.is_empty():
		_learn(order, _tuning.praise_gain)
	return order


## Rend l'ordre affaibli, &"" si la gronderie ne suit aucun ordre réussi.
func scolded() -> StringName:
	var order: StringName = _take_feedback()
	if not order.is_empty():
		_learned[order] = learned(order) * (1.0 - _tuning.scold_loss)
	return order


func tick(delta: float) -> void:
	_since_asked += delta
	_since_obeyed += delta
	annoyance = maxf(annoyance - _tuning.annoyance_recovery * delta, 0.0)


func _learn(order: StringName, gain: float) -> void:
	_learned[order] = lerpf(learned(order), 1.0, gain)


## Un ordre réussi ne se félicite qu'une fois.
func _take_feedback() -> StringName:
	var order: StringName = _obeyed if _since_obeyed <= _tuning.feedback_window else &""
	_obeyed = &""
	return order


func _excess(value: float, from: float, to: float) -> float:
	return clampf(inverse_lerp(from, to, value), 0.0, 1.0)
