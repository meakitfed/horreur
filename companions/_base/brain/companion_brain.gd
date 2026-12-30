class_name CompanionBrain
extends RefCounted
## Choisit le comportement : étage d'abord (BehaviourDef.tier), puis score × poids × hasard.
## Un étage supérieur interrompt ; au même étage, il faut dépasser nettement le comportement en cours, passé son
## temps minimal. Les envies (étage 0) sont tirées au sort selon leur score et vont à leur terme.

signal changed(id: StringName)

var current: Behaviour
var behaviours: Array[Behaviour] = []

var _mind: CompanionMind
var _time: float = 0.0
var _clock: float = 0.0
## Comportement -> instant où il est de nouveau possible.
var _ready_at: Dictionary[StringName, float] = {}
var _serial: int = 0


func _init(mind: CompanionMind) -> void:
	_mind = mind
	for d: BehaviourDef in mind.def.behaviours:
		var b: Behaviour = d.logic.new() as Behaviour
		b.setup(d, mind)
		behaviours.append(b)


## Chaque image physique.
func tick(delta: float) -> void:
	_clock += delta
	if current == null:
		return
	_time += delta
	var over: bool = current.def.max_time > 0.0 and _time >= current.def.max_time
	if over or not current.tick(delta):
		if current.def.tier == BehaviourDef.Tier.ORDER and current is OrderBehaviour and _serial == _mind.order_serial:
			_mind.end_order()
		_stop()
		think()


## Quelques fois par seconde.
func think() -> void:
	var now: float = 0.0
	if current != null:
		var new_order: bool = current is OrderBehaviour and _serial != _mind.order_serial
		now = 0.0 if new_order else current.score() * current.def.weight
		if now <= 0.0:
			_stop()
	var best: Behaviour = null
	var best_value: float = 0.0
	for b: Behaviour in behaviours:
		var tier: int = b.def.tier
		if b == current or (best != null and tier < best.def.tier) or (current != null and tier < current.def.tier):
			continue
		if _ready_at.get(b.def.id, 0.0) > _clock or (current != null and tier == current.def.tier and not _may_switch()):
			continue
		var value: float = b.score() * b.def.weight
		if value <= 0.0:
			continue
		value *= _luck(tier)
		if current != null and tier == current.def.tier and value <= now * (1.0 + _mind.tuning.switch_margin):
			continue
		if best == null or tier > best.def.tier or value > best_value:
			best = b
			best_value = value
	if best != null:
		_start(best)


## Oublie ce qu'il faisait (blessure, mort, soin) et décide tout de suite.
func interrupt() -> void:
	_stop()
	think()


## Un danger ou une blessure décide pour lui en ce moment.
func in_danger() -> bool:
	return current != null and current.def.tier >= BehaviourDef.Tier.DANGER


func find(id: StringName) -> Behaviour:
	for b: Behaviour in behaviours:
		if b.def.id == id:
			return b
	return null


func _may_switch() -> bool:
	return current.def.tier != BehaviourDef.Tier.WHIM and _time >= current.def.min_time


## Les envies sont un tirage au sort pondéré ; ailleurs le hasard ne départage que des scores proches.
func _luck(tier: int) -> float:
	if tier == BehaviourDef.Tier.WHIM:
		return _mind.rng.randf_range(0.02, 1.0)
	return 1.0 + _mind.rng.randf_range(-1.0, 1.0) * _mind.tuning.score_noise


func _start(b: Behaviour) -> void:
	_stop()
	current = b
	_time = 0.0
	_serial = _mind.order_serial
	b.active = true
	b.reset()
	b.enter()
	changed.emit(b.def.id)


func _stop() -> void:
	if current == null:
		return
	var b: Behaviour = current
	current = null
	b.exit()
	b.active = false
	_mind.companion.body.halt()
	_ready_at[b.def.id] = _clock + b.def.cooldown
