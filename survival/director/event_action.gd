class_name EventAction
extends Resource
## Action d'un DirectorEvent (hôte ; script paramétré, souvent inline dans le .tres de l'événement).
## Nouvelle action : director/actions/<nom>.gd (`extends EventAction`, surcharge `run`) ; elle agit
## par les méthodes du directeur (ctx.director, DirectorBase : spawn_proc, spawn_def, set_weather, play_sound,
## apply_effect), qui s'occupent du réseau.


## À surcharger. who : joueur visé (événement PLAYER) ou joueur vivant tiré au hasard (GROUP).
func run(_ctx: DirectorContext, _who: Node3D) -> void:
	pass
