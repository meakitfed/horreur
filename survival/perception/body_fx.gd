class_name BodyFX
extends Node
## Applique au joueur local son profil de corps : move_mul, sprint_mul, can_sprint
## (champs lus par player.gd dans _physics_process). Les autres joueurs sont pilotés par leur machine.

## Joueur local et ses stats (posés par SurvivalGame).
var player: CharacterBody3D
var stats: SurvivorStats


func _init() -> void:
	name = &"BodyFX"


func _physics_process(_dt: float) -> void:
	apply()


func apply() -> void:
	if player == null or not is_instance_valid(player) or stats == null or not is_instance_valid(stats):
		return
	var p: PerceptionProfile = stats.profile
	player.set(&"move_mul", p.get_value(Stat.MOVE_MUL))
	player.set(&"sprint_mul", p.get_value(Stat.SPRINT_MUL))
	player.set(&"can_sprint", p.can_sprint())
