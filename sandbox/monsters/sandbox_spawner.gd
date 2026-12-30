class_name SandboxSpawner
extends PMSpawner
## PMSpawner de la partie, qui sait retirer les monstres d'événements (en construction compris) sans toucher à
## celui de la cage.


func clear_events() -> void:
	var ids: Array[int] = monsters.keys()
	for t: Array in _tasks:
		ids.append(int(t[1]))
	for id: int in ids:
		if id >= 0 and id != SandboxProcCage.MONSTER_ID:
			despawn(id)
