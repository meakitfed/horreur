class_name EffectBehavior
extends RefCounted
## Comportement scripté d'un effet (StatusEffect.behavior) : une instance par EffectInstance,
## appelée chez l'hôte seulement. Exemple : perte de PV pendant une fièvre.


func on_apply(_stats: SurvivorStats, _instance: EffectInstance) -> void:
	pass


func tick(_stats: SurvivorStats, _instance: EffectInstance, _dt: float) -> void:
	pass


func on_remove(_stats: SurvivorStats, _instance: EffectInstance) -> void:
	pass
