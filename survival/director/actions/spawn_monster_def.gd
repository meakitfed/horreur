class_name SpawnMonsterDefAction
extends EventAction
## Monstre de base (MonsterDef de MonsterRegistry, ex. grand_maigre) à `distance` m du joueur visé,
## créé chez tous par le directeur (diffusion, arrivées tardives).

@export var def: MonsterDef
@export var distance: float = 50.0


func run(ctx: DirectorContext, who: Node3D) -> void:
	if def != null:
		ctx.director.spawn_def(def, who, distance)
