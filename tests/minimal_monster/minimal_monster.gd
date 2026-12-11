extends Monster
## Monstre minimal (tests uniquement) : une capsule sans modèle. Navigation, perception, sons,
## attaque et lampe sont les nœuds de base, créés par Monster ; seul l'état WANDER est remplacé.


func _state_scripts() -> Dictionary[StringName, GDScript]:
	var states: Dictionary[StringName, GDScript] = super()
	states[Monster.WANDER] = preload("minimal_wander.gd")
	return states
