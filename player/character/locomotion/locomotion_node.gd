class_name LocomotionNode
extends AnimationRootNode
## Nœud d'arbre d'animation qui joue les clips choisis par GaitMotor, avec leurs parts et à leur
## instant exact : seuls les clips utiles sont échantillonnés.

var motor: GaitMotor


func _process(_time: float, _seek: bool, _is_external_seeking: bool, _test_only: bool) -> float:
	if motor != null:
		for i: int in motor.names.size():
			blend_animation(motor.names[i], motor.times[i], 0.0, true, false, motor.weights[i])
	return 1000.0  # Durée restante : la locomotion ne finit jamais.
