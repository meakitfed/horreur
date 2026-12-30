class_name SandboxCare
extends Node
## Confort du joueur dans le bac à sable : invincible, faim et fatigue gelées, soin, guérison. Passe après tout ce
## qui blesse et juste avant RunState, qui constaterait la mort.

const PRIORITY := 50

var game: SurvivalGame
var invincible: bool = true
## Gelées : elles ne se dégradent plus, mais manger et se reposer comptent encore.
var frozen: bool = true:
	set(value):
		frozen = value
		_forget_held()

var _satiety: float = 0.0
var _fatigue: float = INF


static func create(p_game: SurvivalGame) -> SandboxCare:
	var c := SandboxCare.new()
	c.name = &"Care"
	c.game = p_game
	c.process_physics_priority = PRIORITY
	p_game.run.process_physics_priority = PRIORITY + 1
	return c


func _physics_process(_delta: float) -> void:
	var s: SurvivorStats = game.local_stats()
	if s == null:
		return
	if invincible:
		s.health = game.tuning.max_health
	if frozen:
		_satiety = maxf(_satiety, s.satiety)
		_fatigue = minf(_fatigue, s.fatigue)
		s.satiety = _satiety
		s.fatigue = _fatigue


func heal() -> void:
	var s: SurvivorStats = game.local_stats()
	s.health = game.tuning.max_health
	s.stamina = s.stamina_cap()
	set_needs(game.tuning.max_satiety, 0.0)


func set_needs(satiety: float, fatigue: float) -> void:
	var s: SurvivorStats = game.local_stats()
	s.satiety = satiety
	s.fatigue = fatigue
	_satiety = satiety
	_fatigue = fatigue


## Plus aucune maladie ni aucun effet, tout de suite.
func cure_all() -> void:
	var s: SurvivorStats = game.local_stats()
	var sick: DiseaseCarrier = game.food.carrier_of(s.owner_peer())
	for id: StringName in sick.ids():
		sick.cure(s, id)
	for inst: EffectInstance in s.effects.instances.duplicate():
		s.remove_effect(inst.effect.id, true)


func _forget_held() -> void:
	_satiety = 0.0
	_fatigue = INF
