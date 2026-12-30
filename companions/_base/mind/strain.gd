class_name Strain
extends RefCounted
## Ce que l'instant lui coûte : galoper fatigue ; un monstre fait peur, jusqu'à un plafond qui suit la menace, moins
## s'il est courageux ou près de son maître. Le danger passé, cette peur-là retombe vite.

const NEAR := 6.0

var _mind: CompanionMind
## Peur due aux monstres, encore à apaiser.
var _dread: float = 0.0


func _init(mind: CompanionMind) -> void:
	_mind = mind


func tick(delta: float) -> void:
	var t: CompanionTuning = _mind.tuning
	if _mind.companion.body.speed() > t.run_from:
		_mind.needs.add(&"energy", -t.run_fatigue * delta)
	var near: bool = _mind.near_leader(NEAR)
	if _mind.threats.level() < 2:
		var calmed: float = minf((t.fear_relief.y if near else t.fear_relief.x) * delta / 60.0, _dread)
		_dread -= calmed
		_mind.needs.add(&"fear", -calmed)
		return
	var courage: float = _mind.personality.get_trait(&"courage")
	var pressure: float = _mind.threats.pressure()
	var rate: float = pressure * (1.2 - courage) * t.threat_fear * (0.6 if near else 1.0)
	var top: float = pressure * lerpf(t.fear_ceiling.x, t.fear_ceiling.y, courage)
	if _mind.silent > 0.0:
		rate += t.hush_fear
		top += t.hush_ceiling
	var gain: float = clampf(minf(top, 1.0) - _mind.needs.get_need(&"fear"), 0.0, rate * delta)
	_dread += gain
	_mind.needs.add(&"fear", gain)
