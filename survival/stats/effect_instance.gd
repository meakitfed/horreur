class_name EffectInstance
extends RefCounted
## Un effet actif sur un survivant : piles, temps écoulé, temps restant, rampe.

var effect: StatusEffect
var stacks: int = 1
var elapsed: float = 0.0
## Temps restant (s) ; INF si l'effet dure jusqu'au retrait.
var remaining: float = INF
## Retrait demandé : l'effet descend pendant ramp_out puis disparaît.
var removing: bool = false
var behavior: EffectBehavior


func _init(def: StatusEffect, count: int = 1) -> void:
	effect = def
	stacks = clampi(count, 1, maxi(def.max_stacks, 1))
	restart()
	if def.behavior != null:
		behavior = def.behavior.new() as EffectBehavior


## Relance la durée (application répétée).
func restart() -> void:
	removing = false
	remaining = effect.duration if effect.duration > 0.0 else INF


## Demande de retrait : descente progressive (ou immédiate sans ramp_out).
func begin_remove() -> void:
	if removing:
		return
	removing = true
	remaining = minf(remaining, effect.ramp_out)


func expired() -> bool:
	return remaining <= 0.0


## Intensité courante 0..1 (rampe de montée, puis de descente sur la fin).
func weight() -> float:
	var w: float = 1.0
	if effect.ramp_in > 0.0:
		w = minf(w, elapsed / effect.ramp_in)
	if effect.ramp_out > 0.0 and remaining < INF:
		w = minf(w, remaining / effect.ramp_out)
	return clampf(w, 0.0, 1.0)


func tick(dt: float) -> void:
	elapsed += dt
	if remaining < INF:
		remaining = maxf(remaining - dt, 0.0)
